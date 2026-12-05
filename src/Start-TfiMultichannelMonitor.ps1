#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\Awave04-[A-Za-z0-9][A-Za-z0-9_-]{0,55}\z')][string]$Name,
    $Configuration,[ValidateRange(0,10000)][int]$MaxPolls=0,[ValidateRange(32,1024)][int]$MaxDiskMiB=512)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'MultichannelReporting.ps1')
if ($null -eq $Configuration) { $Configuration=Read-TfiSyntheticFixture 'config/multichannel.synthetic.example.json' }
$settings=ConvertTo-TfiMultichannelSettings $Configuration
$interactive=$MaxPolls -eq 0
if ($interactive -and ([Console]::IsInputRedirected -or $Host.Name -ne 'ConsoleHost')) { throw 'TFI_MC_INTERACTIVE_REQUIRED' }
$calendar=$settings.Schema -ceq 'TFI.Multichannel/1.3'
$semantic=$settings.Schema -cin @('TFI.Multichannel/1.2','TFI.Multichannel/1.3')
$store=Open-TfiPersistence -Name $Name -Create -Multichannel -OutlookSemantic:$semantic -Calendar:$calendar -MaxBatch $settings.BatchSize -MaxBacklog $settings.MaxBacklog -MaxDiskMiB $MaxDiskMiB
try {
    Write-Host ('TFI | Teams + Outlook sintéticos | '+$settings.Mode+' | S encerra | IA e som desligados')
    $teamQuery=Get-Command Get-TfiSyntheticInsights
    $outQuery=Get-Command Get-TfiOutlookInsights
    $reportCommand=Get-Command Write-TfiMultichannelReport
    $publisher={
        param($team,$out,$teamState,$outState,$cal=$null)
        $ts=if ($null -ne $team) { & $teamQuery $store $team.Entry.InstanceId } else {$null}
        $os=if ($null -ne $out) { & $outQuery $out } else {$null}
        & $reportCommand $store $Name $ts $os $teamState $outState $settings.Mode $cal
    }.GetNewClosure()
    $result=Invoke-TfiMultichannel $store $settings $MaxPolls -Interactive:$interactive -Publish $publisher
    $cal=if ($calendar) {$result.Calendar} else {$null}
    $report=Write-TfiMultichannelReport $store $Name $result.Teams $result.Outlook $result.TeamsState $result.OutlookState $settings.Mode $cal
    $result | Add-Member -NotePropertyName ReportPath -NotePropertyValue $report
    $result
} finally { Close-TfiPersistence $store }
