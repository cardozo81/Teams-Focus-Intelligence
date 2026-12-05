#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\Awave03-[A-Za-z0-9][A-Za-z0-9_-]{0,55}\z')][string]$Name,
    $Configuration,
    [ValidateRange(0,10000)][int]$MaxPolls=0,
    [ValidateRange(32,1024)][int]$MaxDiskMiB=512
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'MultisourceSynthetic.ps1')
. (Join-Path $PSScriptRoot 'MultisourceReporting.ps1')
if ($null -eq $Configuration) { $Configuration=Read-TfiSyntheticFixture 'config/supervisor.synthetic.example.json' }
$settings=ConvertTo-TfiSupervisorSettings $Configuration
$interactive=$MaxPolls -eq 0
if ($interactive -and ([Console]::IsInputRedirected -or $Host.Name -ne 'ConsoleHost')) { throw 'TFI_MULTI_INTERACTIVE_REQUIRED' }
$store=Open-TfiPersistence -Name $Name -Create -MaxDiskMiB $MaxDiskMiB -MaxBacklog $settings.MaxBacklog -MaxBatch $settings.BatchSize
try {
    Write-Host 'TFI | multifonte Teams sintético | áudio e IA desligados | S encerra'
    $reportCommand=Get-Command Write-TfiMultisourceReport
    $publisher={ param($snapshot) & $reportCommand $store $Name $snapshot }.GetNewClosure()
    $result=Invoke-TfiSupervisor $store $settings $MaxPolls -Interactive:$interactive -Publish $publisher
    $report=Write-TfiMultisourceReport $store $Name $result
    $result | Add-Member -NotePropertyName ReportPath -NotePropertyValue $report
    $result
} finally { Close-TfiPersistence $store }
