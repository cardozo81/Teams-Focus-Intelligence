# O laboratório aceita somente a raiz própria em LocalApplicationData.
function Assert-TfiLocalPath([string]$Path) {
    if ($Path -cnotmatch '\A[A-Za-z]:\\' -or $Path.Substring(2).Contains(':') -or
        [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Path)).DriveType -ne 'Fixed') { throw 'TFI_DB_PATH' }
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_DB_PATH' }
    $parent=if ($item.PSIsContainer) { $item.Parent } else { $item.Directory }
    while ($null -ne $parent) {
        if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_DB_PATH' }
        $parent=$parent.Parent
    }
}

function Assert-TfiPrivateAcl([string]$Path,[bool]$Protected) {
    Assert-TfiLocalPath $Path
    $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl=Get-Acl -LiteralPath $Path
    $rules=@($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
    if (($Protected -and -not $acl.AreAccessRulesProtected) -or $acl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $sid -or
        $rules.Count -ne 1 -or $rules[0].IdentityReference -ne $sid -or $rules[0].AccessControlType -ne 'Allow' -or
        $rules[0].FileSystemRights -ne [Security.AccessControl.FileSystemRights]::FullControl) { throw 'TFI_DB_ACL' }
}

function New-TfiPrivateDirectory([string]$Path) {
    $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl=[Security.AccessControl.DirectorySecurity]::new()
    $acl.SetOwner($sid)
    $acl.SetAccessRuleProtection($true,$false)
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
    $null=[IO.Directory]::CreateDirectory($Path,$acl)
    Assert-TfiPrivateAcl $Path $true
}

function Get-TfiDbRoot([string]$Name,[bool]$Create) {
    if ($Name -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z') { throw 'TFI_DB_NAME' }
    $local=[Environment]::GetFolderPath('LocalApplicationData')
    Assert-TfiLocalPath $local
    $own=Join-Path $local 'TFI-PERSIST-02'
    if ($Create -and -not (Test-Path -LiteralPath $own)) { New-TfiPrivateDirectory $own }
    Assert-TfiPrivateAcl $own $true
    $path=Join-Path $own $Name
    if ($Create -and -not (Test-Path -LiteralPath $path)) { New-TfiPrivateDirectory $path }
    Assert-TfiPrivateAcl $path $true
    return $path
}

function Assert-TfiDbFiles([string]$Path) {
    foreach ($suffix in @('','-wal','-shm','-journal')) {
        $file=$Path+$suffix
        if (Test-Path -LiteralPath $file) {
            $item=Get-Item -LiteralPath $file -Force
            if ($item.PSIsContainer) { throw 'TFI_DB_PATH' }
            Assert-TfiPrivateAcl $file $false
            [Tfi.Persistence.Runtime.EmbeddedLoader]::AssertSingleLink($file)
        }
    }
}

function Initialize-TfiProvider([string]$Provider) {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion -lt [version]'5.1' -or
        -not [Environment]::Is64BitProcess -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'TFI_DB_RUNTIME' }
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'TFI_DB_RUNTIME_ELEVATED' }
    if ($null -ne $script:provider) {
        if ($script:provider.Name -cne $Provider) { throw 'TFI_DB_PROVIDER_FIXED' }
        return
    }
    if ('Tfi.Persistence.Runtime.NativeConnection' -as [type]) { throw 'TFI_DB_USE_CLEAN_PROCESS' }
    $sqliteModules=@('winsqlite3.dll','sqlite3.dll','e_sqlite3.dll','SQLite.Interop.dll')
    if ((Get-Process -Id $PID).Modules.ModuleName | Where-Object { $_ -in $sqliteModules }) { throw 'TFI_DB_USE_CLEAN_PROCESS' }
    $native=Join-Path ([Environment]::SystemDirectory) 'winsqlite3.dll'
    if ($Provider -ceq 'Embedded') {
        $dep='C:\IA-PROJETOS\dependencies\TFI-PERSIST-01'
        Assert-TfiPrivateAcl $dep $true
        $native=Join-Path $dep 'sqlite3.dll'
        Assert-TfiPrivateAcl $native $false
    }
    Assert-TfiLocalPath $native
    $hash=(Get-FileHash -LiteralPath $native -Algorithm SHA256).Hash
    if ($Provider -ceq 'WindowsNative') {
        $signature=Get-AuthenticodeSignature -LiteralPath $native
        if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '(?i)(^|,\s*)O=Microsoft Corporation(,|$)' -or
            $signature.SignerCertificate.Subject -notmatch '(?i)(^|,\s*)CN=Microsoft Windows(,|$)') { throw 'TFI_DB_SIGNATURE' }
    } elseif ($hash -ine '4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea') { throw 'TFI_DB_EMBEDDED_HASH' }
    $stream=[IO.File]::OpenRead($native)
    try {
        $reader=[IO.BinaryReader]::new($stream)
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw 'TFI_DB_ARCH' }
        $stream.Position=0x3c
        $stream.Position=$reader.ReadUInt32()
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) { throw 'TFI_DB_ARCH' }
        $source=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'SqliteBridge.cs'),$script:utf8)
        if ($Provider -ceq 'Embedded') {
            $source=$source.Replace('private const string Dll = "winsqlite3.dll";',('private const string Dll = @"'+$native+'";'))
        }
        $platform=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'EmbeddedLoader.cs'),$script:utf8)
        try { Add-Type -TypeDefinition ($source+[Environment]::NewLine+$platform) -Language CSharp -ErrorAction Stop }
        catch { throw 'TFI_DB_BRIDGE_UNAVAILABLE' }
        if ($Provider -ceq 'Embedded') { [Tfi.Persistence.Runtime.EmbeddedLoader]::Load($native) }
        $number=[Tfi.Persistence.Runtime.NativeConnection]::VersionNumber()
        $loaded=@((Get-Process -Id $PID).Modules | Where-Object ModuleName -In $sqliteModules)
        if ($loaded.Count -ne 1 -or $loaded[0].FileName -ine $native -or
            (Get-FileHash -LiteralPath $native -Algorithm SHA256).Hash -ine $hash) { throw 'TFI_DB_LOADED_IDENTITY' }
        if ($number -lt 3051003 -or $number -ge 4000000 -or
            ($Provider -ceq 'Embedded' -and $number -ne 3054001)) { throw 'TFI_DB_SQLITE_VERSION' }
        $memory=[Tfi.Persistence.Runtime.NativeConnection]::new(':memory:',$true,$false)
        try {
            $version=Invoke-TfiSql $memory 'SELECT sqlite_version()' @{} Scalar
            $v=[version]$version
            if ($v.Major*1000000+$v.Minor*1000+$v.Build -ne $number -or
                (Invoke-TfiSql $memory "SELECT json_valid('{}')" @{} Scalar) -ne 1) { throw 'TFI_DB_SQLITE_CAPABILITY' }
        } finally { $memory.Dispose() }
        $script:provider=[pscustomobject]@{Name=$Provider;Version=$version;Sha256=$hash;IdentityVerified=$true}
    } finally { $stream.Dispose() }
}

function Invoke-TfiSql($Db,[string]$Sql,[hashtable]$Params=@{},[string]$Mode='Exec',$Tx=$null) {
    $bindings=@{}
    foreach ($key in $Params.Keys) {
        $value=$Params[$key]
        if ($null -ne $value) { $value=$value.PSObject.BaseObject }
        $bindings[$key]=$value
    }
    try {
        $result=$Db.Execute($Sql,$bindings,$Mode,$Tx)
        if ($Mode -ceq 'Rows') { return ,$result }
        if ($Mode -cne 'Exec') { return $result }
    } catch {
        if ($_.Exception.GetBaseException().Message -cmatch '\ATFI_SQLITE_[0-9]+\z') {
            throw $_.Exception.GetBaseException().Message
        }
        throw 'TFI_DB_SQL'
    }
}

function Get-TfiUtc($Value) {
    if ($null -eq $Value) { return $null }
    $at=[datetimeoffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal)
    return $at.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiNow {
    [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiMigrations([switch]$Multichannel,[switch]$OutlookSemantic,[switch]$Calendar,[switch]$Ai) {
    if (($OutlookSemantic -and -not $Multichannel) -or ($Calendar -and -not $OutlookSemantic) -or ($Ai -and -not $Calendar)) { throw 'TFI_DB_MULTI_SCOPE' }
    $last=if ($Ai) {6} elseif ($Calendar) {5} elseif ($OutlookSemantic) {4} elseif ($Multichannel) {3} else {2}
    for ($version=1; $version -le $last; $version++) {
        $file=Join-Path $PSScriptRoot ('migrations/{0:000}.sql' -f $version)
        [pscustomobject]@{Version=$version;Hash=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
            Sql=[IO.File]::ReadAllText($file,$script:utf8)}
    }
}
function Assert-TfiIntegrity($Db) {
    $results=Invoke-TfiSql $Db 'PRAGMA integrity_check' @{} Rows
    if ($results.Count -ne 1 -or $results[0].integrity_check -cne 'ok' -or
        (Invoke-TfiSql $Db 'PRAGMA foreign_key_check' @{} Rows).Count -ne 0) { throw 'TFI_DB_INTEGRITY' }
}
function Get-TfiSchema($Db,$Migrations) {
    $version=Invoke-TfiSql $Db 'PRAGMA user_version' @{} Scalar
    if ($version -lt 1 -or $version -gt $Migrations.Count -or
        (Invoke-TfiSql $Db 'PRAGMA application_id' @{} Scalar) -ne 1413892402) { throw 'TFI_DB_SCHEMA_INCOMPATIBLE' }
    $entries=Invoke-TfiSql $Db 'SELECT version,sha256 FROM schema_migration ORDER BY version' @{} Rows
    if ($entries.Count -ne $version) { throw 'TFI_DB_SCHEMA_CHECKSUM' }
    for ($idx=0; $idx -lt $version; $idx++) {
        if ($entries[$idx].version -ne $Migrations[$idx].Version -or $entries[$idx].sha256 -cne $Migrations[$idx].Hash) {
            throw 'TFI_DB_SCHEMA_CHECKSUM'
        }
    }
    return $version
}
function Copy-TfiSnapshot($Db,[string]$Destination) {
    if (Test-Path -LiteralPath $Destination) { throw 'TFI_DB_BACKUP_EXISTS' }
    Invoke-TfiSql $Db 'VACUUM INTO @target' @{target=$Destination}
    Assert-TfiDbFiles $Destination
    $copy=[Tfi.Persistence.Runtime.NativeConnection]::new($Destination,$false,$true)
    try {
        $version=Invoke-TfiSql $copy 'PRAGMA user_version' @{} Scalar
        $null=Get-TfiSchema $copy @(Get-TfiMigrations -Multichannel:($version -in @(3,4,5,6)) -OutlookSemantic:($version -in @(4,5,6)) -Calendar:($version -in @(5,6)) -Ai:($version -eq 6))
        Assert-TfiIntegrity $copy
    } finally { $copy.Dispose() }
}

function Begin-TfiDbTransaction($Db,[bool]$Write) {
    try { $Db.BeginTransaction($Write) }
    catch {
        $code=$_.Exception.GetBaseException().Message
        if ($code -cmatch '\ATFI_SQLITE_[0-9]+\z') { throw $code }
        throw 'TFI_DB_TRANSACTION'
    }
}
function Enter-TfiDbLease([string]$Directory) {
    $existing=$script:leases[$Directory]
    if ($null -ne $existing) {
        $existing.References++
        return
    }
    $path=Join-Path $Directory 'tfi.lease'
    try {
        Assert-TfiDbFiles $path
        $handle=[IO.File]::Open($path,'OpenOrCreate','ReadWrite','None')
    }
    catch [IO.IOException] { throw 'TFI_DB_IN_USE' }
    $script:leases[$Directory]=[pscustomobject]@{Handle=$handle;References=1}
}

function Exit-TfiDbLease([string]$Directory) {
    $lease=$script:leases[$Directory]
    $lease.References--
    if ($lease.References -eq 0) {
        $lease.Handle.Dispose()
        $script:leases.Remove($Directory)
    }
}

function Assert-TfiProviderSwitch($Db,[string]$BackupName,[string]$Directory,$Migrations) {
    if (-not $BackupName) { throw 'TFI_DB_SWITCH_BACKUP_REQUIRED' }
    $backup=Get-TfiDbRoot $BackupName $false
    if ($backup -ieq $Directory) { throw 'TFI_DB_SWITCH_BACKUP_REQUIRED' }
    Enter-TfiDbLease $backup
    try {
        $path=Join-Path $backup 'tfi.db'
        Assert-TfiDbFiles $path
        $copy=[Tfi.Persistence.Runtime.NativeConnection]::new($path,$false,$true)
        try {
            if ((Get-TfiSchema $copy $Migrations) -ne $Migrations.Count) { throw 'TFI_DB_SWITCH_BACKUP_MISMATCH' }
            Assert-TfiIntegrity $copy
            Assert-TfiIntegrity $Db
            $keys='SELECT database_id,provider FROM database_identity'
            $state='SELECT instance,initial_cursor,cursor,generation,confirmed,projected FROM channel_instance ORDER BY instance'
            foreach ($sql in @($keys,$state)) {
                $expected=ConvertTo-TfiDbJson (Invoke-TfiSql $Db $sql @{} Rows)
                $actual=ConvertTo-TfiDbJson (Invoke-TfiSql $copy $sql @{} Rows)
                # Hashtable não garante ordem de chaves entre processos. Os dois lados
                # são lidos e serializados pela mesma ponte e pelo mesmo processo.
                if ($actual -cne $expected) { throw 'TFI_DB_SWITCH_BACKUP_MISMATCH' }
            }
        } finally { $copy.Dispose() }
    } finally { Exit-TfiDbLease $backup }
}
