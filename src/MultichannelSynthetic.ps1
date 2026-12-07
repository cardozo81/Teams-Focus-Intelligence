# Composição explícita de domínios sintéticos, um processo, um escritor SQLite.
. (Join-Path $PSScriptRoot 'MultisourceSynthetic.ps1')
. (Join-Path $PSScriptRoot 'OutlookSynthetic.ps1')
. (Join-Path $PSScriptRoot 'CalendarSynthetic.ps1')
. (Join-Path $PSScriptRoot 'CalendarInsights.ps1')
. (Join-Path $PSScriptRoot 'AiSynthetic.ps1')
. (Join-Path $PSScriptRoot 'AiLedger.ps1')
. (Join-Path $PSScriptRoot 'AiQuality.ps1')
function ConvertTo-TfiMultichannelSettings($Value,$PromptCatalog=$null) {
    $mode='Sequential';$workers=1;$timeout=30000;$teamDelay=0;$outDelay=0;$outUnavailable=$false
    if ($null -eq $Value -or $null -eq $Value.PSObject.Properties['Schema']) { throw 'TFI_MC_CONFIG' }
    if ($null -ne $PromptCatalog -and $Value.Schema -cne 'TFI.Multichannel/1.4') { throw 'TFI_MC_OPT_IN_REQUIRED' }
    $calendar=$null;$ai=$null
    if ($Value.Schema -cin @('TFI.Multichannel/1.1','TFI.Multichannel/1.2','TFI.Multichannel/1.3','TFI.Multichannel/1.4')) {
        $fields=@('Schema','BatchSize','PollMilliseconds','MaxBacklog','Teams','Outlook','Mode','Workers','TimeoutMilliseconds','TeamsDelayMilliseconds','OutlookDelayMilliseconds','OutlookUnavailable')
        if ($Value.Schema -cin @('TFI.Multichannel/1.3','TFI.Multichannel/1.4')) { $fields+=@('Calendar') }
        if ($Value.Schema -ceq 'TFI.Multichannel/1.4') { $fields+='Ai' }
        Assert-TfiSupervisorShape $Value $fields
        if ($Value.Schema -ceq 'TFI.Multichannel/1.4') {
            if ($null -eq $PromptCatalog) { $PromptCatalog=Read-TfiSyntheticFixture 'config/ai/prompts.synthetic.json' }
            $ai=Get-TfiAiConfiguration $Value.Ai $PromptCatalog
        }
        if ($Value.Schema -cin @('TFI.Multichannel/1.3','TFI.Multichannel/1.4')) { $calendar=ConvertTo-TfiCalendarSettings $Value.Calendar }
        if ($Value.Mode -cnotin @('Sequential','Concurrent') -or $Value.OutlookUnavailable -isnot [bool]) { throw 'TFI_MC_CONFIG' }
        Assert-TfiSupervisorInt $Value.Workers 1 2
        Assert-TfiSupervisorInt $Value.TimeoutMilliseconds 100 60000
        Assert-TfiSupervisorInt $Value.TeamsDelayMilliseconds 0 10000
        Assert-TfiSupervisorInt $Value.OutlookDelayMilliseconds 0 10000
        $mode=$Value.Mode;$workers=$Value.Workers;$timeout=$Value.TimeoutMilliseconds
        $teamDelay=$Value.TeamsDelayMilliseconds;$outDelay=$Value.OutlookDelayMilliseconds;$outUnavailable=$Value.OutlookUnavailable
    } else {
        Assert-TfiSupervisorShape $Value @('Schema','BatchSize','PollMilliseconds','MaxBacklog','Teams','Outlook')
        if ($Value.Schema -cne 'TFI.Multichannel/1.0') { throw 'TFI_MC_CONFIG' }
    }
    Assert-TfiSupervisorInt $Value.BatchSize 1 7
    Assert-TfiSupervisorInt $Value.PollMilliseconds 50 5000
    Assert-TfiSupervisorInt $Value.MaxBacklog 7 500
    Assert-TfiSupervisorShape $Value.Teams @('InstanceId','Enabled','FromUtc','ProductProfile','Seed','ScenarioIds')
    if ($Value.Schema -cin @('TFI.Multichannel/1.2','TFI.Multichannel/1.3','TFI.Multichannel/1.4')) {
        Assert-TfiSupervisorShape $Value.Outlook @('InstanceId','Enabled','FromUtc','SemanticProfile')
        if ($null -ne $Value.Outlook.SemanticProfile) { $null=New-TfiSemanticCandidateProfile $Value.Outlook.SemanticProfile }
    } else { Assert-TfiSupervisorShape $Value.Outlook @('InstanceId','Enabled','FromUtc') }
    foreach ($entry in @($Value.Teams,$Value.Outlook)) {
        if ($entry.Enabled -isnot [bool] -or $entry.InstanceId -isnot [string] -or $entry.InstanceId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z') { throw 'TFI_MC_CONFIG' }
        $null=Get-TfiOutlookUtc $entry.FromUtc
    }
    if ($Value.Teams.InstanceId -ieq $Value.Outlook.InstanceId -or (-not $Value.Teams.Enabled -and -not $Value.Outlook.Enabled -and ($null -eq $calendar -or -not $calendar.Enabled))) { throw 'TFI_MC_CONFIG' }
    if ($null -ne $calendar -and ($Value.Teams.InstanceId -in @('cal-shared','cal-independent') -or $Value.Outlook.InstanceId -in @('cal-shared','cal-independent'))) { throw 'TFI_MC_CONFIG' }
    $entry=[pscustomobject]@{InstanceId=$Value.Teams.InstanceId;Channel='Teams';Adapter='Synthetic';Enabled=$true;FromUtc=$Value.Teams.FromUtc
        ProductProfile=$Value.Teams.ProductProfile;Seed=$Value.Teams.Seed;ScenarioIds=@($Value.Teams.ScenarioIds);DelayMilliseconds=$teamDelay}
    if ($Value.Teams.ScenarioIds -isnot [array]) { throw 'TFI_MC_CONFIG' }
    $supervisor=[pscustomobject]@{Schema='TFI.Supervisor/1.0';Mode=$mode;Workers=$workers;BatchSize=$Value.BatchSize;MaxBacklog=$Value.MaxBacklog
        PollMilliseconds=$Value.PollMilliseconds;TimeoutMilliseconds=$timeout;MaxFailures=3;Sources=@($entry)}
    $validated=ConvertTo-TfiSupervisorSettings $supervisor
    $settings=[pscustomobject]@{Schema=$Value.Schema;BatchSize=$Value.BatchSize;PollMilliseconds=$Value.PollMilliseconds;MaxBacklog=$Value.MaxBacklog
        Mode=$mode;Workers=$workers;TimeoutMilliseconds=$timeout;OutlookDelayMilliseconds=$outDelay;OutlookUnavailable=$outUnavailable
        TeamsEnabled=$Value.Teams.Enabled;TeamsSettings=$validated;Outlook=(ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value.Outlook -Depth 8 -Compress));Calendar=$calendar}
    if ($null -ne $ai) { $settings | Add-Member -NotePropertyName Ai -NotePropertyValue $ai }
    $settings
}
function Invoke-TfiMultichannel($Store,$Settings,[int]$MaxPolls,[switch]$Interactive,[scriptblock]$Publish=$null,[string]$OperationalRunId,[switch]$EngineeringProgress,[ValidateRange(0,3600)][int]$EngineeringBudgetSeconds=0) {
    if ($Settings.Schema -cin @('TFI.Multichannel/1.1','TFI.Multichannel/1.2','TFI.Multichannel/1.3','TFI.Multichannel/1.4')) {
        return (Invoke-TfiHeterogeneousSupervisor $Store $Settings $MaxPolls -Interactive:$Interactive -Publish $Publish -OperationalRunId $OperationalRunId -EngineeringProgress:$EngineeringProgress -EngineeringBudgetSeconds $EngineeringBudgetSeconds)
    }
    if ($EngineeringProgress -or $EngineeringBudgetSeconds -gt 0) {throw 'TFI_ENG_FINITE_SYNTHETIC_ONLY'}
    # Validar identidades persistidas antes de inicializar novos canais.
    $teamsId=$Settings.TeamsSettings.Sources[0].InstanceId
    $outlookId=$Settings.Outlook.InstanceId
    & (Get-Module TFI.Persistence) {
        param($s,$team,$out)
        if ((Invoke-TfiSql $s.Connection 'PRAGMA user_version' @{} Scalar) -ne 3) { throw 'TFI_MC_SCHEMA' }
        $p=@{team=$team;out=$out}
        if ((Invoke-TfiSql $s.Connection 'SELECT count(*) FROM channel_instance WHERE instance<>@team COLLATE BINARY' $p Scalar) -ne 0 -or
            (Invoke-TfiSql $s.Connection 'SELECT count(*) FROM outlook_instance WHERE instance<>@out COLLATE BINARY' $p Scalar) -ne 0) { throw 'TFI_MC_IDENTITY' }
    } $Store $teamsId $outlookId
    $team=$null;$out=$null
    if ($Settings.TeamsEnabled) { $team=@(New-TfiSupervisorSessions $Store $Settings.TeamsSettings)[0] }
    if ($Settings.Outlook.Enabled) { $out=New-TfiOutlookSession $Store $Settings.Outlook }
    $teamDone=$null -eq $team;$outDone=$null -eq $out
    $teamStatus=if ($teamDone) {'Disabled'} else {'Pending'}
    $outStatus=if ($outDone) {'Disabled'} else {'Pending'}
    $teamFailures=0;$outFailures=0;$round=0;$stopped=$false
    $watch=[Diagnostics.Stopwatch]::StartNew();$reportClock=[Diagnostics.Stopwatch]::StartNew();$reportFailures=0
    while (-not $stopped) {
        $round++
        if (-not $teamDone -and $teamFailures -lt 3) {
            try {
                Invoke-TfiSupervisorDrain $Store $team $Settings.TeamsSettings
                $state=Get-TfiPersistenceState $Store $teamsId
                if ($state.confirmed -gt $state.projected -or -not (Test-TfiSupervisorCredit $Store 0 $Settings.BatchSize)) { $teamStatus='Backpressure' }
                else {
                    $at=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
                    $batch=Invoke-TfiPersistentBatch -Session $team.Session -ProcessedAtUtc $at -BatchSize $Settings.BatchSize
                    Invoke-TfiSupervisorDrain $Store $team $Settings.TeamsSettings
                    $teamStatus=$batch.State
                    if ($batch.State -ceq 'Unavailable') { $teamFailures++ }
                    else { $teamFailures=0;$teamDone=$batch.Complete }
                }
            } catch { $teamFailures++;$teamStatus='Failed' }
            if ($teamFailures -ge 3) { $teamStatus='RetryExhausted' }
        }
        if (-not $outDone -and $outFailures -lt 3) {
            try {
                if (-not (Test-TfiSupervisorCredit $Store 0 $Settings.BatchSize)) { $outStatus='Backpressure' }
                else {
                    $batch=Invoke-TfiOutlookBatch $out $Settings.BatchSize
                    $outDone=$batch.Complete;$outStatus=$batch.State
                    if ($batch.State -ceq 'Unavailable') { $outFailures++ } else { $outFailures=0 }
                }
            } catch { $outFailures++;$outStatus='Failed' }
            if ($outFailures -ge 3) { $outStatus='RetryExhausted' }
        }
        if ($null -ne $Publish -and ($round -eq 1 -or $reportClock.Elapsed.TotalSeconds -ge 30)) {
            try { $null=& $Publish $team $out $teamStatus $outStatus }
            catch { $reportFailures++;Write-Host 'TFI_MC_REPORT_FAILED' }
            $reportClock.Restart()
        }
        if (($teamDone -or $teamFailures -ge 3) -and ($outDone -or $outFailures -ge 3)) { $stopped=$true }
        if ($MaxPolls -gt 0 -and $round -ge $MaxPolls) { $stopped=$true }
        if ($Interactive -and [Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'S') { $stopped=$true }
        if (-not $stopped) { Start-Sleep -Milliseconds $Settings.PollMilliseconds }
    }
    $teamsSnapshot=if ($null -ne $team) { Get-TfiSyntheticInsights $Store $teamsId } else {$null}
    $outlookSnapshot=if ($null -ne $out) { Get-TfiOutlookInsights $out } else {$null}
    [pscustomobject]@{Schema='TFI.Multichannel.Result/1.0';Mode='Sequential';Rounds=$round;ElapsedMs=$watch.Elapsed.TotalMilliseconds
        TeamsState=$teamStatus;OutlookState=$outStatus;TeamsComplete=($Settings.TeamsEnabled -and $teamDone);OutlookComplete=($Settings.Outlook.Enabled -and $outDone)
        Teams=$teamsSnapshot;Outlook=$outlookSnapshot;ReportFailures=$reportFailures}
}

. (Join-Path $PSScriptRoot 'HeterogeneousSynthetic.ps1')
