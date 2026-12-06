function Open-TfiPersistence {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name,[switch]$Create,[switch]$ReadOnly,
        [ValidateSet('WindowsNative','Embedded')][string]$Provider='WindowsNative',
        [ValidateSet('WAL','DELETE')][string]$Journal='WAL',
        [string]$VerifiedBackup,[ValidateRange(50,2000)][int]$BusyMs=250,[ValidateRange(7,10000)][int]$MaxBacklog=500,
        [ValidateRange(32,1024)][int]$MaxDiskMiB=512,[ValidateRange(1,100)][int]$MaxBatch=7,[switch]$Multichannel,[switch]$OutlookSemantic,[switch]$Calendar,[switch]$Ai,
        [switch]$RequireNew,[ValidatePattern('\A[a-f0-9]{32}\z')][string]$ExpectedDatabaseId,
        [ValidatePattern('\A[a-f0-9]{64}\z')][string]$ExpectedOperationalFingerprint)
    $ErrorActionPreference='Stop'
    if (($Ai -and (-not $Calendar -or $Name -cnotmatch '\Awave05-ai-[A-Za-z0-9][A-Za-z0-9_-]{0,53}\z')) -or
        (-not $Ai -and $Name -like 'wave05-ai-*')) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($Multichannel -and (($Name -cnotmatch '\Awave04-[A-Za-z0-9][A-Za-z0-9_-]{0,55}\z' -and -not $Ai) -or $Provider -cne 'WindowsNative' -or $VerifiedBackup)) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($Calendar -and (-not $OutlookSemantic -or -not $Multichannel -or ($Name -cnotmatch '\Awave04-cal-[A-Za-z0-9][A-Za-z0-9_-]{0,51}\z' -and -not $Ai))) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($OutlookSemantic -and -not $Calendar -and (-not $Multichannel -or $Name -cnotmatch '\Awave04-sem-[A-Za-z0-9][A-Za-z0-9_-]{0,51}\z')) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($ReadOnly -and ($Create -or $VerifiedBackup)) { throw 'TFI_DB_READONLY_OPTIONS' }
    if (($RequireNew -and (-not $Ai -or -not $Create)) -or ($ExpectedDatabaseId -and (-not $Ai -or $Create))) { throw 'TFI_DB_IDENTITY_OPTIONS' }
    if ($ExpectedOperationalFingerprint -and (-not $ExpectedDatabaseId -or $ReadOnly)) { throw 'TFI_DB_IDENTITY_OPTIONS' }
    $db=$null; $leased=$false; $previousProvider=$null
    try {
        Initialize-TfiProvider $Provider
        $directory=Get-TfiDbRoot $Name $Create.IsPresent
        if ($Ai -and $script:leases.ContainsKey($directory)) { throw 'TFI_DB_IN_USE' }
        Enter-TfiDbLease $directory
        $leased=$true
        $path=Join-Path $directory 'tfi.db'
        Assert-TfiDbFiles $path
        if ($Ai -and -not $ReadOnly) {
            $bindingFile=Join-Path $directory 'operational-binding.json'
            Assert-TfiDbFiles $bindingFile
            if ([IO.File]::Exists($bindingFile)) {
                if (-not $ExpectedOperationalFingerprint) { throw 'TFI_DB_OPERATIONAL_PIN_REQUIRED' }
                $bindingInfo=[IO.FileInfo]::new($bindingFile)
                if ($bindingInfo.Length -lt 2 -or $bindingInfo.Length -gt 4096) { throw 'TFI_DB_OPERATIONAL_BINDING' }
                $binding=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($bindingFile,$script:utf8))
                if ($binding.Schema -isnot [string] -or $binding.Schema -cne 'TFI.Operational.Binding/1.0' -or
                    $binding.Name -isnot [string] -or $binding.Name -cne $Name -or
                    $binding.DatabaseId -isnot [string] -or $binding.DatabaseId -cne $ExpectedDatabaseId -or
                    $binding.Fingerprint -isnot [string] -or $binding.Fingerprint -cne $ExpectedOperationalFingerprint) { throw 'TFI_DB_OPERATIONAL_BINDING' }
            } elseif ($ExpectedOperationalFingerprint) { throw 'TFI_DB_OPERATIONAL_BINDING' }
        }
        $exists=Test-Path -LiteralPath $path -PathType Leaf
        if (-not $exists -and -not $Create) { throw 'TFI_DB_MISSING' }
        if ($exists -and $RequireNew) { throw 'TFI_DB_ALREADY_EXISTS' }
        if (-not $exists) {
            $reservation=[IO.File]::Open($path,'CreateNew','Write','None')
            $reservation.Dispose()
        }
        $migrations=@(Get-TfiMigrations -Multichannel:$Multichannel -OutlookSemantic:$OutlookSemantic -Calendar:$Calendar -Ai:$Ai)
        $version=0
        if ($exists) {
            $probe=[Tfi.Persistence.Runtime.NativeConnection]::new($path,$false,$true)
            try {
                $null=Invoke-TfiSql $probe "PRAGMA busy_timeout=$BusyMs" @{} Scalar
                $version=Get-TfiSchema $probe $migrations
                if ($Multichannel -and $version -ne $migrations.Count) { throw 'TFI_DB_MULTI_NEW_LAB_REQUIRED' }
                if ($version -eq $migrations.Count) {
                    if ($ExpectedDatabaseId -and (Invoke-TfiSql $probe 'SELECT database_id FROM database_identity WHERE singleton=1' @{} Scalar) -cne $ExpectedDatabaseId) { throw 'TFI_DB_IDENTITY' }
                    $previousProvider=Invoke-TfiSql $probe 'SELECT provider FROM database_identity WHERE singleton=1' @{} Scalar
                    if ($previousProvider -cnotin @('WindowsNative','Embedded')) { throw 'TFI_DB_SCHEMA_INCOMPATIBLE' }
                    if ($previousProvider -cne $Provider) {
                        if ($Multichannel) { throw 'TFI_DB_MULTI_PROVIDER' }
                        if ($ReadOnly) { throw 'TFI_DB_READONLY_PROVIDER' }
                        Assert-TfiProviderSwitch $probe $VerifiedBackup $directory $migrations
                    }
                }
                if ($ReadOnly) {
                    if ($version -ne $migrations.Count) { throw 'TFI_DB_READONLY_SCHEMA' }
                    Invoke-TfiSql $probe 'PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON;'
                    if ((Invoke-TfiSql $probe 'PRAGMA query_only' @{} Scalar) -ne 1) { throw 'TFI_DB_PRAGMA' }
                    $store=[pscustomobject]@{Connection=$probe;Path=$path;Directory=$directory;ReadOnly=$true;Closed=$false
                        Journal=(Invoke-TfiSql $probe 'PRAGMA journal_mode' @{} Scalar);BusyMs=$BusyMs
                        MaxBacklog=$MaxBacklog;MaxBytes=[long]$MaxDiskMiB*1MB;MaxBatch=$MaxBatch
                        PageSize=(Invoke-TfiSql $probe 'PRAGMA page_size' @{} Scalar)}
                    $probe=$null
                    $leased=$false
                    return $store
                }
            } finally { if ($null -ne $probe) { $probe.Dispose() } }
        }
        $db=[Tfi.Persistence.Runtime.NativeConnection]::new($path,$false,$false)
        $null=Invoke-TfiSql $db "PRAGMA busy_timeout=$BusyMs" @{} Scalar
        if ((Invoke-TfiSql $db "PRAGMA journal_mode=$Journal" @{} Scalar) -ine $Journal) { throw 'TFI_DB_JOURNAL' }
        Invoke-TfiSql $db 'PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON; PRAGMA trusted_schema=OFF; PRAGMA temp_store=MEMORY; PRAGMA cache_size=-4096; PRAGMA cache_spill=OFF; PRAGMA wal_autocheckpoint=256;'
        if ((Invoke-TfiSql $db 'PRAGMA synchronous' @{} Scalar) -ne 2 -or
            (Invoke-TfiSql $db 'PRAGMA foreign_keys' @{} Scalar) -ne 1 -or
            (Invoke-TfiSql $db 'PRAGMA busy_timeout' @{} Scalar) -ne $BusyMs -or
            (Invoke-TfiSql $db 'PRAGMA trusted_schema' @{} Scalar) -ne 0 -or
            (Invoke-TfiSql $db 'PRAGMA cache_spill' @{} Scalar) -ne 0) { throw 'TFI_DB_PRAGMA' }
        $maxBytes=[long]$MaxDiskMiB*1MB
        $pageSize=Invoke-TfiSql $db 'PRAGMA page_size' @{} Scalar
        $pages=[long][Math]::Floor($maxBytes/(3*$pageSize))
        $store=[pscustomobject]@{Connection=$db;Path=$path;Directory=$directory;ReadOnly=$false;Journal=$Journal;BusyMs=$BusyMs
            MaxBacklog=$MaxBacklog;MaxBytes=$maxBytes;MaxBatch=$MaxBatch;PageSize=$pageSize;Closed=$false}
        if ((Invoke-TfiSql $db "PRAGMA max_page_count=$pages" @{} Scalar) -ne $pages) { throw 'TFI_DB_DISK_LIMIT' }
        if ($version -lt $migrations.Count -or ($previousProvider -and $previousProvider -cne $Provider)) {
            Assert-TfiCapacity $store
        }
        if ($version -lt $migrations.Count) {
            if ($version -gt 0) {
                $location=Get-TfiDbRoot ('pre-migration-'+[guid]::NewGuid().ToString('N')) $true
                Copy-TfiSnapshot $db (Join-Path $location 'tfi.db')
            }
            $tx=Begin-TfiDbTransaction $db $true
            try {
                if ($version -gt 0 -and (Get-TfiSchema $db $migrations) -ne $version) { throw 'TFI_DB_SCHEMA_CHANGED' }
                foreach ($entry in $migrations) {
                    if ($entry.Version -le $version) { continue }
                    Invoke-TfiSql $db $entry.Sql @{} Exec $tx
                    Invoke-TfiSql $db 'INSERT INTO schema_migration VALUES(@version,@hash,@at)' @{version=$entry.Version;hash=$entry.Hash;at=(Get-TfiNow)} Exec $tx
                    Invoke-TfiSql $db ('PRAGMA user_version='+$entry.Version) @{} Exec $tx
                }
                Invoke-TfiSql $db 'INSERT INTO database_identity VALUES(1,@identity,@provider)' @{
                    identity=[guid]::NewGuid().ToString('N');provider=$Provider} Exec $tx
                Assert-TfiIntegrity $db
                $tx.Commit()
            } finally { $tx.Dispose() }
        }
        if ($previousProvider -and $previousProvider -cne $Provider) {
            Invoke-TfiSql $db 'UPDATE database_identity SET provider=@provider WHERE singleton=1' @{provider=$Provider}
        }
        if ($Ai) { Invoke-TfiSql $db 'DELETE FROM ai_route' }
        Assert-TfiDbFiles $path
        $db=$null; $leased=$false
        return $store
    } catch {
        $code=$_.Exception.GetBaseException().Message
        if ($code -cmatch '\ATFI_(DB|SQLITE)_[A-Z0-9_]+\z') { throw $code }
        throw 'TFI_DB_OPEN'
    } finally {
        try { if ($null -ne $db) { $db.Dispose() } }
        finally { if ($leased) { Exit-TfiDbLease $directory } }
    }
}
function Close-TfiPersistence($Store) {
    if (-not $Store.Closed) {
        $Store.Connection.Dispose()
        $Store.Closed=$true
        Exit-TfiDbLease $Store.Directory
    }
}
function Get-TfiCapacity($Store,[long]$Pending=0) {
    $files=@{}
    foreach ($suffix in @('','-wal','-shm','-journal')) {
        $file=[IO.FileInfo]::new($Store.Path+$suffix)
        $files[$suffix]=if ($file.Exists) { $file.Length } else { 0L }
    }
    $used=$files['']+$files['-wal']+$files['-shm']+$files['-journal']
    $free=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($Store.Path)).AvailableFreeSpace
    $pageCount=Invoke-TfiSql $Store.Connection 'PRAGMA page_count' @{} Scalar
    $pageLimit=if ($Store.ReadOnly) {
        [long][Math]::Floor($Store.MaxBytes/(3*$Store.PageSize))
    } else {
        Invoke-TfiSql $Store.Connection 'PRAGMA max_page_count' @{} Scalar
    }
    $databaseLimit=$pageLimit*$Store.PageSize
    $logicalBytes=$pageCount*$Store.PageSize
    # Sem cache spill, cada página suja entra uma vez no commit WAL. Reservar
    # todas as páginas possíveis também cobre o journal de rollback e o checkpoint.
    $journalGrowth=$pageLimit*($Store.PageSize+24)+1MB
    $sharedGrowth=[long][Math]::Ceiling(($files['-wal']+$journalGrowth)/$Store.PageSize)*8+64KB
    $writeBudget=[Math]::Max(0L,$databaseLimit-$files[''])+$journalGrowth+$sharedGrowth
    $admissionLimit=$Store.MaxBytes -shr 2
    $pendingReserve=$Pending*256KB
    $recoveryBlocked=$used+$writeBudget -gt $Store.MaxBytes -or $free -lt $writeBudget
    $admissionBlocked=$recoveryBlocked -or $used -ge $admissionLimit -or
        $logicalBytes -ge $admissionLimit -or $logicalBytes+$pendingReserve -gt $databaseLimit -or
        $free -lt $writeBudget+$pendingReserve+16MB
    [pscustomobject]@{ConfiguredBytes=$Store.MaxBytes;DatabaseLimitBytes=$databaseLimit;AdmissionLimitBytes=$admissionLimit
        DatabaseBytes=$files[''];LogicalDatabaseBytes=$logicalBytes;WalBytes=$files['-wal'];ShmBytes=$files['-shm']
        RollbackJournalBytes=$files['-journal'];TotalBytes=$used;FreeVolumeBytes=$free
        PendingObservations=$Pending;ProjectionReserveBytes=$pendingReserve;WriteBudgetBytes=$writeBudget
        AdmissionBlocked=$admissionBlocked;RecoveryBlocked=$recoveryBlocked}
}
function Assert-TfiCapacity($Store,[switch]$Admission,[long]$Pending=0) {
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    $capacity=Get-TfiCapacity $Store $Pending
    if ($capacity.RecoveryBlocked) { throw 'TFI_DB_DISK_RECOVERY_BLOCKED' }
    if ($Admission -and $capacity.AdmissionBlocked) { throw 'TFI_DB_DISK_PRESSURE' }
}

function Backup-TfiPersistence($Store,[string]$Name) {
    $ErrorActionPreference='Stop'
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    $location=Get-TfiDbRoot $Name $true
    Enter-TfiDbLease $location
    try { Copy-TfiSnapshot $Store.Connection (Join-Path $location 'tfi.db') }
    finally { Exit-TfiDbLease $location }
    return [pscustomobject]@{Name=$Name;Integrity='Verified';Kind='FullSnapshot'}
}

function Restore-TfiPersistence([string]$BackupName,[string]$Name,[ValidateSet('WindowsNative','Embedded')][string]$Provider='WindowsNative',[switch]$Multichannel,[switch]$OutlookSemantic,[switch]$Calendar,[switch]$Ai) {
    $ErrorActionPreference='Stop'
    if (($Ai -and (-not $Calendar -or $Name -cnotmatch '\Awave05-ai-[A-Za-z0-9][A-Za-z0-9_-]{0,53}\z')) -or
        (-not $Ai -and $Name -like 'wave05-ai-*')) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($Multichannel -and (($Name -cnotmatch '\Awave04-[A-Za-z0-9][A-Za-z0-9_-]{0,55}\z' -and -not $Ai) -or $Provider -cne 'WindowsNative')) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($Calendar -and (-not $OutlookSemantic -or -not $Multichannel -or ($Name -cnotmatch '\Awave04-cal-[A-Za-z0-9][A-Za-z0-9_-]{0,51}\z' -and -not $Ai))) { throw 'TFI_DB_MULTI_SCOPE' }
    if ($OutlookSemantic -and -not $Calendar -and (-not $Multichannel -or $Name -cnotmatch '\Awave04-sem-[A-Za-z0-9][A-Za-z0-9_-]{0,51}\z')) { throw 'TFI_DB_MULTI_SCOPE' }
    Initialize-TfiProvider $Provider
    $backup=Get-TfiDbRoot $BackupName $false
    $location=Get-TfiDbRoot $Name $true
    if ($backup -ieq $location -or $script:leases.ContainsKey($backup)) { throw 'TFI_DB_RESTORE_SOURCE_OPEN' }
    if ($Ai -and $script:leases.ContainsKey($location)) { throw 'TFI_DB_IN_USE' }
    Enter-TfiDbLease $backup
    try {
        Enter-TfiDbLease $location
        try {
            $source=Join-Path $backup 'tfi.db'
            $destination=Join-Path $location 'tfi.db'
            Assert-TfiDbFiles $source
            $db=[Tfi.Persistence.Runtime.NativeConnection]::new($source,$false,$true)
            try {
                $version=Get-TfiSchema $db @(Get-TfiMigrations -Multichannel:$Multichannel -OutlookSemantic:$OutlookSemantic -Calendar:$Calendar -Ai:$Ai)
                if ($Multichannel -and $version -ne @(Get-TfiMigrations -Multichannel:$Multichannel -OutlookSemantic:$OutlookSemantic -Calendar:$Calendar -Ai:$Ai).Count) { throw 'TFI_DB_MULTI_NEW_LAB_REQUIRED' }
                Assert-TfiIntegrity $db
                Copy-TfiSnapshot $db $destination
            } finally { $db.Dispose() }
            if ($version -eq @(Get-TfiMigrations -Multichannel:$Multichannel -OutlookSemantic:$OutlookSemantic -Calendar:$Calendar -Ai:$Ai).Count) {
                $restored=[Tfi.Persistence.Runtime.NativeConnection]::new($destination,$false,$false)
                try {
                    Invoke-TfiSql $restored 'UPDATE database_identity SET database_id=@identity,provider=@provider WHERE singleton=1' @{
                        identity=[guid]::NewGuid().ToString('N');provider=$Provider}
                    Assert-TfiIntegrity $restored
                } finally { $restored.Dispose() }
            }
        } finally { Exit-TfiDbLease $location }
    } finally { Exit-TfiDbLease $backup }
    return [pscustomobject]@{Name=$Name;Integrity='Verified';Kind='RestoredSnapshot'}
}

function Get-TfiPersistenceDiagnostics($Store,[switch]$Checkpoint) {
    $ErrorActionPreference='Stop'
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    $db=$Store.Connection
    $checkpointResult=$null
    if ($Checkpoint -and $Store.Journal -ceq 'WAL') { $checkpointResult=Invoke-TfiSql $db 'PRAGMA wal_checkpoint(PASSIVE)' @{} Row }
    $pending=Invoke-TfiSql $db 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar
    $capacity=Get-TfiCapacity $Store $pending
    [pscustomobject]@{Provider=$script:provider.Name;Version=$script:provider.Version;ProviderSha256=$script:provider.Sha256
        Journal=(Invoke-TfiSql $db 'PRAGMA journal_mode' @{} Scalar);Schema=(Invoke-TfiSql $db 'PRAGMA user_version' @{} Scalar)
        Synchronous=(Invoke-TfiSql $db 'PRAGMA synchronous' @{} Scalar);ForeignKeys=(Invoke-TfiSql $db 'PRAGMA foreign_keys' @{} Scalar)
        BusyMs=$Store.BusyMs;DatabaseBytes=$capacity.DatabaseBytes
        WalBytes=$capacity.WalBytes;Capacity=$capacity
        Checkpoint=$checkpointResult}
}
function Clear-TfiPersistenceTelemetry($Store,[Parameter(Mandatory)][datetimeoffset]$BeforeUtc,[ValidateRange(1,1000)][int]$Limit=100) {
    $ErrorActionPreference='Stop'
    Assert-TfiCapacity $Store
    $tx=Begin-TfiDbTransaction $Store.Connection $true
    try {
        Invoke-TfiSql $Store.Connection 'DELETE FROM telemetry WHERE id IN (SELECT id FROM telemetry WHERE at_utc < @before ORDER BY at_utc,id LIMIT @limit)' @{
            before=(Get-TfiUtc $BeforeUtc);limit=$Limit} Exec $tx
        $deleted=Invoke-TfiSql $Store.Connection 'SELECT changes()' @{} Scalar $tx
        $tx.Commit()
        return $deleted
    } finally { $tx.Dispose() }
}
