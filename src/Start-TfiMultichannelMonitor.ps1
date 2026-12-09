#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A(?:wave04-[A-Za-z0-9][A-Za-z0-9_-]{0,55}|wave05-ai-[A-Za-z0-9][A-Za-z0-9_-]{0,53})\z')][string]$Name,
    $Configuration,[ValidateRange(0,10000)][int]$MaxPolls=0,[ValidateRange(32,1024)][int]$MaxDiskMiB=512,$PromptCatalog,$OperationalPlan=$null,
    [string]$RegisteredFingerprint,[string]$ExpectedDatabaseId,$DemandProfile,
    [string]$ExternalAiPath,[ValidatePattern('\A[a-f0-9]{64}\z')][string]$ExpectedExternalFingerprint,[switch]$AuthorizeExternalAiSpend,
    [switch]$EngineeringProgress,[ValidateRange(0,3600)][int]$EngineeringBudgetSeconds=0)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'MultichannelReporting.ps1')
. (Join-Path $PSScriptRoot 'AiExternalEvaluation.ps1')
$governed=[bool]$RegisteredFingerprint
$resume=[bool]$ExpectedDatabaseId
$preferences=$null
if ($resume -and -not $governed) {throw 'TFI_OP_RESUME_PIN_REQUIRED'}
if ($resume -and $ExpectedDatabaseId -cnotmatch '\A[a-f0-9]{32}\z') {throw 'TFI_OP_BINDING'}
if ($governed) {
    if ($Name -cnotmatch '\Awave05-ai-[a-f0-9]{32}\z') {throw 'TFI_OP_GOVERNED_OPTIONS'}
    foreach ($option in @('Configuration','PromptCatalog','OperationalPlan','MaxDiskMiB')) {
        if ($PSBoundParameters.ContainsKey($option)) {throw 'TFI_OP_GOVERNED_OPTIONS'}
    }
    . (Join-Path $PSScriptRoot 'OperationalConfiguration.ps1')
    . (Join-Path $PSScriptRoot 'OperationalRepository.ps1')
    if ($resume) { Assert-TfiOperationalBinding $Name $RegisteredFingerprint $ExpectedDatabaseId }
    $bundle=Read-TfiRegisteredBundle $RegisteredFingerprint
    $OperationalPlan=New-TfiOperationalPlan $bundle
    if ($OperationalPlan.Schema -ceq 'TFI.Operational.Plan/1.1') {
        $preferences=ConvertTo-TfiOperationalPreferences $bundle.Value.Preferences $bundle.Value.Revision
    }
    $Configuration=$bundle.Value.Configuration
    $PromptCatalog=$bundle.Value.PromptCatalog
    $MaxDiskMiB=$bundle.Value.Runtime.MaxDiskMiB
    if (-not $PSBoundParameters.ContainsKey('MaxPolls')) {$MaxPolls=$bundle.Value.Runtime.MaxPolls}
}
if ($null -eq $Configuration) { $Configuration=Read-TfiSyntheticFixture 'config/multichannel.synthetic.example.json' }
$settings=ConvertTo-TfiMultichannelSettings $Configuration $PromptCatalog
if ($null -ne $OperationalPlan -and ($settings.Schema -cne 'TFI.Multichannel/1.4' -or $OperationalPlan.Schema -cnotin @('TFI.Operational.Plan/1.0','TFI.Operational.Plan/1.1') -or $OperationalPlan.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z')) {throw 'TFI_OP_PLAN'}
$interactive=$MaxPolls -eq 0
if ($interactive -and ([Console]::IsInputRedirected -or $Host.Name -ne 'ConsoleHost')) { throw 'TFI_MC_INTERACTIVE_REQUIRED' }
$ai=$settings.Schema -ceq 'TFI.Multichannel/1.4'
$calendar=$settings.Schema -cin @('TFI.Multichannel/1.3','TFI.Multichannel/1.4')
$semantic=$settings.Schema -cin @('TFI.Multichannel/1.2','TFI.Multichannel/1.3','TFI.Multichannel/1.4')
if (($EngineeringProgress -or $EngineeringBudgetSeconds -gt 0) -and
    ($governed -or $resume -or $interactive -or $settings.Schema -cne 'TFI.Multichannel/1.4' -or
    $settings.Mode -cne 'Sequential' -or $settings.Ai.Enabled)) {throw 'TFI_ENG_FINITE_SYNTHETIC_ONLY'}
$external=$null
if ($ExternalAiPath -or $ExpectedExternalFingerprint -or $AuthorizeExternalAiSpend) {
    if (-not $ExternalAiPath -or -not $ExpectedExternalFingerprint -or -not $governed -or $resume -or $interactive -or
        -not $ai -or -not $settings.Ai.Enabled -or $EngineeringProgress -or $EngineeringBudgetSeconds -gt 0 -or
        $PSBoundParameters.ContainsKey('DemandProfile')) {throw 'TFI_AI_EXTERNAL_FINITE_NEW_LAB_ONLY'}
    $external=Read-TfiAiExternalEvaluation $ExternalAiPath
    if ($external.Fingerprint -cne $ExpectedExternalFingerprint) {throw 'TFI_AI_EXTERNAL_PIN'}
}
$demandSettings=$null;$demandEvidence=$null
if ($PSBoundParameters.ContainsKey('DemandProfile')) {
    if (-not $ai -or $settings.Ai.Enabled -or $interactive) {throw 'TFI_DEMAND_OPT_IN_FINITE_SYNTHETIC'}
    . (Join-Path $PSScriptRoot 'DemandIntelligence.ps1')
    $demandSettings=ConvertTo-TfiDemandProfile $DemandProfile
    $demandEvidence=ConvertTo-TfiDemandEvidence (Read-TfiSyntheticFixture 'synthetic-data/demand/evidence.v1.json')
}
$open=@{Name=$Name;Create=(-not $resume);Multichannel=$true;OutlookSemantic=$semantic;Calendar=$calendar;Ai=$ai
    MaxBatch=$settings.BatchSize;MaxBacklog=$settings.MaxBacklog;MaxDiskMiB=$MaxDiskMiB;RequireNew=(($governed -or $null -ne $demandSettings -or $EngineeringProgress -or $EngineeringBudgetSeconds -gt 0) -and -not $resume)}
if ($resume) {
    $open.ExpectedDatabaseId=$ExpectedDatabaseId
    $open.ExpectedOperationalFingerprint=$RegisteredFingerprint
}
if ($resume) {
    # A prohibited resume must be rejected before opening the existing database for writes.
    $preflight=Open-TfiPersistence -Name $Name -ReadOnly -Multichannel -OutlookSemantic:$semantic -Calendar:$calendar -Ai:$ai -ExpectedDatabaseId $ExpectedDatabaseId
    try {if (Test-TfiAiExternalEvaluationExists $preflight) {throw 'TFI_AI_EXTERNAL_NO_REPLAY'}} finally {Close-TfiPersistence $preflight}
}
$store=Open-TfiPersistence @open
try {
    if ($resume -and (Test-TfiAiExternalEvaluationExists $store)) {throw 'TFI_AI_EXTERNAL_NO_REPLAY'}
    $databaseId=$ExpectedDatabaseId
    if ($governed) {
        if (-not $resume) {$databaseId=Set-TfiOperationalBinding $store $Name $RegisteredFingerprint}
        Write-Host ('TFI_OP_LAB '+$Name+' DATABASE='+$databaseId+' SHA256='+$RegisteredFingerprint)
    }
    if ($null -ne $external) {
        Initialize-TfiAiExternalEvaluation $store $external ([bool]$AuthorizeExternalAiSpend) $RegisteredFingerprint
        Write-Host ('TFI_AI_EXTERNAL_PREPARED '+$external.Fingerprint+' authorized='+[bool]$AuthorizeExternalAiSpend)
    }
    $aiLabel=if ($ai -and $settings.Ai.Enabled) {'IA simulada; som desligado'} else {'IA e som desligados'}
    Write-Host ('TFI | Teams + Outlook sintéticos | '+$settings.Mode+' | S encerra | '+$aiLabel)
    $teamQuery=Get-Command Get-TfiSyntheticInsights
    $outQuery=Get-Command Get-TfiOutlookInsights
    $reportCommand=Get-Command Write-TfiMultichannelReport
    $simulate=if ($null -ne $preferences) {Get-Command Get-TfiOperationalSimulation}
    $publications=[Collections.Generic.List[double]]::new()
    $publisher={
        param($team,$out,$teamState,$outState,$cal=$null,$aiInsights=$null,$health=$null)
        $ts=if ($null -ne $team) { & $teamQuery $store $team.Entry.InstanceId } else {$null}
        $os=if ($null -ne $out) { & $outQuery $out } else {$null}
        $simulation=$null;$followup=$null
        if ($null -ne $simulate -and $null -ne $health) {
            $simulation=& $simulate $store $preferences $health ([datetime]::UtcNow)
            $followup=$simulation.Groups
        }
        $renderTimer=[Diagnostics.Stopwatch]::StartNew()
        & $reportCommand $store $Name $ts $os $teamState $outState $settings.Mode $cal $aiInsights -OperationalPlan $OperationalPlan -OperationalHealth $health -Simulation $simulation -Followup $followup
        if ($publications.Count -lt 40) {$publications.Add($renderTimer.Elapsed.TotalMilliseconds)}
    }.GetNewClosure()
    $result=Invoke-TfiMultichannel $store $settings $MaxPolls -Interactive:$interactive -Publish $publisher -OperationalRunId $databaseId -EngineeringProgress:$EngineeringProgress -EngineeringBudgetSeconds $EngineeringBudgetSeconds
    if ($EngineeringProgress) {Write-Host 'TFI_7E3_PROGRESS stage=FinalReport'}
    if ($null -ne $external) {
        try {
            Invoke-TfiAiExternalEvaluation $store $external ([bool]$AuthorizeExternalAiSpend)
        } catch {
            try {Set-TfiAiExternalPhase $store 'Failed'} catch {Write-Host 'TFI_AI_EXTERNAL_LEDGER_FAILED'}
            Write-Host 'TFI_AI_EXTERNAL_EVALUATION_FAILED'
        }
        $externalSnapshot=$null
        try {$externalSnapshot=Get-TfiAiExternalEvaluationSnapshot $store} catch {Write-Host 'TFI_AI_EXTERNAL_SNAPSHOT_FAILED'}
        if ($null -ne $externalSnapshot) {
            $result.Ai | Add-Member -NotePropertyName ExternalEvaluation -NotePropertyValue $externalSnapshot
            Write-Host ('TFI_AI_EXTERNAL_PHASE '+$externalSnapshot.Phase+' rows='+$externalSnapshot.Rows.Count)
        } else {
            $result.Ai | Add-Member -NotePropertyName ExternalEvaluation -NotePropertyValue ([pscustomobject]@{Phase='Unavailable'})
        }
    }
    $cal=if ($calendar) {$result.Calendar} else {$null}
    $aiInsights=if ($ai) {$result.Ai} else {$null}
    $health=$null;$simulation=$null;$followup=$null
    if ($governed) {$health=$result.OperationalHealth}
    if ($null -ne $simulate) {
        $simulation=Get-TfiOperationalSimulation $store $preferences $health ([datetime]::UtcNow)
        $followup=$simulation.Groups
    }
    $demand=$null
    if ($null -ne $demandSettings) {
        $analysisTimer=[Diagnostics.Stopwatch]::StartNew()
        $snapshot=Read-TfiDemandSnapshot $store $settings
        $readMs=$analysisTimer.Elapsed.TotalMilliseconds
        $analysisTimer.Restart()
        $demand=New-TfiDemandProjection $snapshot $demandSettings $demandEvidence $cal $result.Outlook ([datetime]::UtcNow)
        $analysisMs=$analysisTimer.Elapsed.TotalMilliseconds
        $review=$null
        if ($governed) {
            . (Join-Path $PSScriptRoot 'DemandReview.ps1')
            $records=@(Read-TfiDemandReviewRecords $store)
            $context=$null
            if (@($records | Where-Object {$_.Record.Origin -ceq 'Human'}).Count) {
                $catalogHash=(Get-FileHash -LiteralPath (Join-Path $script:tfiSyntheticRoot 'synthetic-data/demand/evidence.v1.json')).Hash.ToLowerInvariant()
                $context=Get-TfiDemandReviewContext $snapshot $demandSettings $demandEvidence $databaseId $RegisteredFingerprint $catalogHash
            }
            $review=Get-TfiDemandReviewSummary $records $context
        }
        $diagnostics=Get-TfiDemandDiagnostics $store $result $snapshot $demand $review $publications $readMs $analysisMs
        $demand | Add-Member -NotePropertyName Operations -NotePropertyValue $diagnostics
    }
    $finalReportTimer=[Diagnostics.Stopwatch]::StartNew()
    $report=Write-TfiMultichannelReport $store $Name $result.Teams $result.Outlook $result.TeamsState $result.OutlookState $settings.Mode $cal $aiInsights -OperationalPlan $OperationalPlan -OperationalHealth $health -Simulation $simulation -Followup $followup -Demand $demand
    if ($null -ne $demand) {
        $result | Add-Member -NotePropertyName DemandReportTelemetry -NotePropertyValue ([pscustomobject]@{
            Operations=$diagnostics;PublicationMs=[math]::Round($finalReportTimer.Elapsed.TotalMilliseconds,2)
            Bytes=([IO.FileInfo]::new($report)).Length})
    }
    $result | Add-Member -NotePropertyName ReportPath -NotePropertyValue $report
    if ($EngineeringProgress) {Write-Host 'TFI_7E3_PROGRESS stage=ReportComplete'}
    if ($governed) {
        $result | Add-Member -NotePropertyName DatabaseId -NotePropertyValue $databaseId
        $result | Add-Member -NotePropertyName OperationalPlan -NotePropertyValue $OperationalPlan
        if ($null -ne $simulation) {$result | Add-Member -NotePropertyName AlertSimulation -NotePropertyValue ($simulation | Select-Object LocalTime,Quiet,Priorities,Channels)}
    }
    $result
} finally { Close-TfiPersistence $store }
