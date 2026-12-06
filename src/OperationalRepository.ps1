# Pacotes imutáveis e vínculo do laboratório são privados e independentes do schema SQLite.
function Get-TfiOperationalRepository([switch]$Create) {
    & (Get-Module TFI.Persistence) {
        param($make)
        Initialize-TfiProvider WindowsNative
        $local=[Environment]::GetFolderPath('LocalApplicationData')
        Assert-TfiLocalPath $local
        $directory=Join-Path $local 'TFI-Operational'
        if (-not (Test-Path -LiteralPath $directory)) {
            if (-not $make) { return }
            New-TfiPrivateDirectory $directory
        }
        Assert-TfiPrivateAcl $directory $true
        if (-not [IO.Directory]::Exists($directory)) { throw 'TFI_OP_REPOSITORY' }
        $directory
    } ([bool]$Create)
}

function Write-TfiOperationalImmutable([string]$Path,[byte[]]$Bytes) {
    & (Get-Module TFI.Persistence) { param($file) Assert-TfiDbFiles $file } $Path
    if ([IO.File]::Exists($Path)) { return }
    $temporary=Join-Path ([IO.Path]::GetDirectoryName($Path)) ('publish-'+[guid]::NewGuid().ToString('N')+'.tmp')
    $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
    try {
        try { $stream.Write($Bytes,0,$Bytes.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
        try { [IO.File]::Move($temporary,$Path) }
        catch [IO.IOException] {
            # Outro editor pode ter publicado os mesmos bytes entre a consulta e o rename.
            if (-not [IO.File]::Exists($Path)) { throw }
        }
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}

function Read-TfiRegisteredBundle([string]$Fingerprint) {
    if ($Fingerprint -cnotmatch '\A[a-f0-9]{64}\z') { throw 'TFI_OP_PIN_REQUIRED' }
    $directory=Get-TfiOperationalRepository
    if (-not $directory) { throw 'TFI_OP_NOT_REGISTERED' }
    $path=Join-Path $directory ($Fingerprint+'.json')
    & (Get-Module TFI.Persistence) { param($file) Assert-TfiDbFiles $file } $path
    if (-not [IO.File]::Exists($path)) { throw 'TFI_OP_NOT_REGISTERED' }
    $bundle=Read-TfiOperationalBundle $path
    if ($bundle.Fingerprint -cne $Fingerprint) { throw 'TFI_OP_REPOSITORY_HASH' }
    $bundle
}

function Register-TfiOperationalBundle($Bundle) {
    $dir=Get-TfiOperationalRepository -Create
    Write-TfiOperationalImmutable (Join-Path $dir ($Bundle.Fingerprint+'.json')) $Bundle.Bytes
    $null=Read-TfiRegisteredBundle $Bundle.Fingerprint
}

function Get-TfiOperationalHistory {
    $dir=Get-TfiOperationalRepository
    if (-not $dir) { return }
    foreach ($file in @(Get-ChildItem -LiteralPath $dir -Force | Where-Object Name -CMatch '\A[a-f0-9]{64}\.json\z' | Sort-Object CreationTimeUtc,Name)) {
        $bundle=Read-TfiRegisteredBundle $file.BaseName
        $plan=New-TfiOperationalPlan $bundle
        [pscustomobject]@{Revision=$plan.Revision;Fingerprint=$plan.Fingerprint;RegisteredUtc=$file.CreationTimeUtc}
    }
}

function Get-TfiOperationalBindingPath([string]$Name) {
    & (Get-Module TFI.Persistence) {
        param($lab)
        Initialize-TfiProvider WindowsNative
        $file=Join-Path (Get-TfiDbRoot $lab $false) 'operational-binding.json'
        Assert-TfiDbFiles $file
        $file
    } $Name
}

function Read-TfiOperationalBinding([string]$Name) {
    $file=Get-TfiOperationalBindingPath $Name
    if (-not [IO.File]::Exists($file)) { throw 'TFI_OP_UNBOUND_LAB' }
    $binding=(Read-TfiOperationalBundle $file).Value
    Assert-TfiSupervisorShape $binding @('Schema','Name','DatabaseId','Fingerprint')
    if ($binding.Schema -isnot [string] -or $binding.Schema -cne 'TFI.Operational.Binding/1.0' -or
        $binding.Name -isnot [string] -or $binding.Name -cne $Name -or
        $binding.DatabaseId -isnot [string] -or $binding.DatabaseId -cnotmatch '\A[a-f0-9]{32}\z' -or
        $binding.Fingerprint -isnot [string] -or $binding.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z') { throw 'TFI_OP_BINDING' }
    $binding
}

function Assert-TfiOperationalBinding([string]$Name,[string]$Fingerprint,[string]$DatabaseId) {
    $binding=Read-TfiOperationalBinding $Name
    if ($binding.Fingerprint -cne $Fingerprint -or $binding.DatabaseId -cne $DatabaseId) { throw 'TFI_OP_BINDING_MISMATCH' }
}

function Set-TfiOperationalBinding($Store,[string]$Name,[string]$Fingerprint) {
    $databaseId=& (Get-Module TFI.Persistence) {
        param($s)
        Invoke-TfiSql $s.Connection 'SELECT database_id FROM database_identity WHERE singleton=1' @{} Scalar
    } $Store
    $binding=[ordered]@{Schema='TFI.Operational.Binding/1.0';Name=$Name;DatabaseId=$databaseId;Fingerprint=$Fingerprint}
    $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $binding -Compress))
    Write-TfiOperationalImmutable (Get-TfiOperationalBindingPath $Name) $bytes
    Assert-TfiOperationalBinding $Name $Fingerprint $databaseId
    $databaseId
}
