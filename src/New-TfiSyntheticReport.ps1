#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')][string]$Name,
    [ValidatePattern('\A[A-Za-z0-9_.:-]{1,128}\z')][string]$Instance='demo-01',
    [ValidateSet('WindowsNative','Embedded')][string]$Provider='WindowsNative',
    [ValidateRange(32,1024)][int]$MaxDiskMiB=512,
    [ValidateRange(0,600)][int]$RefreshSeconds=0,
    $MonitorTelemetry=$null,$FollowupPolicy=$null,[switch]$UseFollowupSnapshot)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'ReportingSynthetic.ps1')
. (Join-Path $PSScriptRoot 'FollowupSynthetic.ps1')
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Reporting/TFI.Reporting.psd1')
$store=Open-TfiPersistence -Name $Name -Provider $Provider -MaxDiskMiB $MaxDiskMiB -ReadOnly
try {
    $snapshot=Get-TfiSyntheticInsights $store $Instance
    $followup=$null
    try {
        if (-not $UseFollowupSnapshot) { $FollowupPolicy=Get-TfiFollowupPolicy $store $Name }
        if ($null -ne $FollowupPolicy -and $FollowupPolicy.Instance -ceq $Instance) {
            $audit=$null
            try { $audit=Read-TfiAudioAudit $store $Name -MissingAsNull } catch { }
            $followup=Get-TfiFollowupPresentation $FollowupPolicy ([datetime]::UtcNow) $audit
        }
    } catch { $followup=$null }
    $html=ConvertTo-TfiReportHtml $snapshot -RefreshSeconds $RefreshSeconds -MonitorTelemetry $MonitorTelemetry -Followup $followup
    # Reutiliza exclusivamente o mecanismo de raiz e ACL do próprio laboratório.
    $path=& (Get-Module TFI.Persistence) {
        param($lab,$expected,$document)
        $directory=Get-TfiDbRoot $lab $false
        if ($directory -ine $expected) { throw 'TFI_REPORT_ROOT' }
        $directory=Join-Path $directory 'reports'
        if (-not (Test-Path -LiteralPath $directory)) { New-TfiPrivateDirectory $directory }
        Assert-TfiPrivateAcl $directory $true
        $target=Join-Path $directory 'report.html'
        Assert-TfiDbFiles $target
        $temporary=Join-Path $directory ('report-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
        try {
            try {
                $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($document)
                $stream.Write($bytes,0,$bytes.Length)
                $stream.Flush($true)
            } finally { $stream.Dispose() }
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary,$target) }
        } finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
        $target
    } $Name $store.Directory $html
    [pscustomobject]@{Path=$path;State=$snapshot.State}
} finally { Close-TfiPersistence $store }
