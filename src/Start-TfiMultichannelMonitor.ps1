#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A(?:wave04-[A-Za-z0-9][A-Za-z0-9_-]{0,55}|wave05-ai-[A-Za-z0-9][A-Za-z0-9_-]{0,53})\z')][string]$Name,
    $Configuration,[ValidateRange(0,10000)][int]$MaxPolls=0,[ValidateRange(32,1024)][int]$MaxDiskMiB=512,$PromptCatalog,$OperationalPlan=$null)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'MultichannelReporting.ps1')
if ($null -eq $Configuration) { $Configuration=Read-TfiSyntheticFixture 'config/multichannel.synthetic.example.json' }
$settings=ConvertTo-TfiMultichannelSettings $Configuration $PromptCatalog
if ($null -ne $OperationalPlan -and ($settings.Schema -cne 'TFI.Multichannel/1.4' -or $OperationalPlan.Schema -cne 'TFI.Operational.Plan/1.0' -or $OperationalPlan.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z')) {throw 'TFI_OP_PLAN'}
$interactive=$MaxPolls -eq 0
if ($interactive -and ([Console]::IsInputRedirected -or $Host.Name -ne 'ConsoleHost')) { throw 'TFI_MC_INTERACTIVE_REQUIRED' }
$ai=$settings.Schema -ceq 'TFI.Multichannel/1.4'
$calendar=$settings.Schema -cin @('TFI.Multichannel/1.3','TFI.Multichannel/1.4')
$semantic=$settings.Schema -cin @('TFI.Multichannel/1.2','TFI.Multichannel/1.3','TFI.Multichannel/1.4')
$store=Open-TfiPersistence -Name $Name -Create -Multichannel -OutlookSemantic:$semantic -Calendar:$calendar -Ai:$ai -MaxBatch $settings.BatchSize -MaxBacklog $settings.MaxBacklog -MaxDiskMiB $MaxDiskMiB
try {
    $aiLabel=if ($ai -and $settings.Ai.Enabled) {'IA simulada; som desligado'} else {'IA e som desligados'}
    Write-Host ('TFI | Teams + Outlook sintéticos | '+$settings.Mode+' | S encerra | '+$aiLabel)
    $teamQuery=Get-Command Get-TfiSyntheticInsights
    $outQuery=Get-Command Get-TfiOutlookInsights
    $reportCommand=Get-Command Write-TfiMultichannelReport
    $publisher={
        param($team,$out,$teamState,$outState,$cal=$null,$aiInsights=$null)
        $ts=if ($null -ne $team) { & $teamQuery $store $team.Entry.InstanceId } else {$null}
        $os=if ($null -ne $out) { & $outQuery $out } else {$null}
        & $reportCommand $store $Name $ts $os $teamState $outState $settings.Mode $cal $aiInsights -OperationalPlan $OperationalPlan
    }.GetNewClosure()
    $result=Invoke-TfiMultichannel $store $settings $MaxPolls -Interactive:$interactive -Publish $publisher
    $cal=if ($calendar) {$result.Calendar} else {$null}
    $aiInsights=if ($ai) {$result.Ai} else {$null}
    $report=Write-TfiMultichannelReport $store $Name $result.Teams $result.Outlook $result.TeamsState $result.OutlookState $settings.Mode $cal $aiInsights -OperationalPlan $OperationalPlan
    $result | Add-Member -NotePropertyName ReportPath -NotePropertyValue $report
    $result
} finally { Close-TfiPersistence $store }
