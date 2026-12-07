# Supervisor heterogêneo opt-in. Apenas a aquisição ocorre nos trabalhadores.
# O domínio e a escrita permanecem no runspace coordenador.
. (Join-Path $PSScriptRoot 'OperationalHealth.ps1')
$script:TfiHeterogeneousWorker={
    param([string]$Root,[string]$RequestJson)
    Set-StrictMode -Version Latest
    $ErrorActionPreference='Stop';$ProgressPreference='SilentlyContinue'
    $req=ConvertFrom-Json -InputObject $RequestJson
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $started=[Diagnostics.Stopwatch]::GetTimestamp()
    if ($req.DelayMilliseconds -gt 0) { Start-Sleep -Milliseconds $req.DelayMilliseconds }
    $status='Acquired';$batch=$null
    switch -CaseSensitive ($req.Channel) {
        'Teams' {
            Import-Module (Join-Path $Root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -Scope Local -ErrorAction Stop
            $batch=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $req.Configuration -Cursor $req.Cursor -BatchSize ([int]$req.Size)
        }
        'Outlook' {
            $script:tfiSyntheticRoot=$Root
            . (Join-Path $Root 'src/OutlookSynthetic.ps1')
            $variant=if ($null -ne $req.PSObject.Properties['CorpusVariant']) {$req.CorpusVariant} else {'1.0'}
            if ($variant -cnotin @('1.0','2.0')) { throw 'TFI_OUT_SEM_STREAM' }
            $corpus=Get-TfiOutlookCorpus -Semantic:($variant -ceq '2.0')
            $fingerprint=Get-TfiOutlookHash ('TFI.Outlook.Synthetic/'+$variant+'|'+$req.Instance+'|'+$corpus.Fingerprint)
            if ($fingerprint -cne $req.Snapshot) { throw 'TFI_OUT_CONFIGURATION_CHANGED' }
            if ($req.Unavailable) { $status='Unavailable' }
            else {
                $session=[pscustomobject]@{Fingerprint=$fingerprint;InitialUtc=$req.InitialUtc;Corpus=$corpus}
                $state=[pscustomobject]@{fingerprint=$fingerprint;position=[long]$req.Cursor;generation=[long]$req.Generation}
                $batch=Get-TfiOutlookBatch $session $state ([int]$req.Size)
            }
        }
        'Calendar' {
            $script:tfiSyntheticRoot=$Root
            . (Join-Path $Root 'src/OutlookSynthetic.ps1')
            . (Join-Path $Root 'src/CalendarSynthetic.ps1')
            $corpus=Get-TfiCalendarCorpus $req.Instance
            if ($corpus.Fingerprint -cne $req.Snapshot) { throw 'TFI_CAL_CONFIGURATION_CHANGED' }
            if ($req.Unavailable) { $status='Unavailable' }
            else {
                $session=[pscustomobject]@{Fingerprint=$corpus.Fingerprint;InitialUtc=$req.InitialUtc;Corpus=$corpus}
                $state=[pscustomobject]@{fingerprint=$corpus.Fingerprint;position=[long]$req.Cursor;generation=[long]$req.Generation}
                $batch=Get-TfiCalendarBatch $session $state ([int]$req.Size)
            }
        }
        default { throw 'TFI_HET_CHANNEL' }
    }
    $watch.Stop()
    $reply=[pscustomobject]@{Channel=$req.Channel;Instance=$req.Instance;Sequence=$req.Sequence;Generation=$req.Generation
        Cursor=$req.Cursor;Snapshot=$req.Snapshot;Size=$req.Size;Status=$status;Milliseconds=$watch.Elapsed.TotalMilliseconds
        StartedTick=$started;FinishedTick=[Diagnostics.Stopwatch]::GetTimestamp();Batch=$batch}
    if ($null -ne $req.PSObject.Properties['CorpusVariant']) {
        $reply | Add-Member -NotePropertyName CorpusVariant -NotePropertyValue $req.CorpusVariant
        $reply | Add-Member -NotePropertyName SemanticFingerprint -NotePropertyValue $req.SemanticFingerprint
    }
    ConvertTo-Json -InputObject $reply -Depth 12 -Compress
}
function New-TfiHeterogeneousRequest($Store,$Source,$Settings) {
    if ($Source.Entry.Channel -ceq 'Teams') {
        $state=Get-TfiPersistenceState $Store $Source.Entry.InstanceId
        $req=New-TfiSupervisorRequest $Source $state $Settings.BatchSize
        $req | Add-Member -NotePropertyName Channel -NotePropertyValue 'Teams'
        return $req
    }
    if ($Source.Entry.Channel -ceq 'Calendar') {
        $state=Get-TfiCalendarState $Source.Session;$Source.Sequence++
        return [pscustomobject]@{Channel='Calendar';Instance=$Source.Entry.InstanceId;Sequence=$Source.Sequence;Generation=$state.generation
            Cursor=[string]$state.position;Snapshot=$Source.Session.Fingerprint;Size=$Settings.BatchSize;InitialUtc=$Source.Session.InitialUtc;DelayMilliseconds=0;Unavailable=$Source.Session.Unavailable}
    }
    $state=Get-TfiOutlookState $Source.Session
    $Source.Sequence++
    $request=[pscustomobject]@{Channel='Outlook';Instance=$Source.Entry.InstanceId;Sequence=$Source.Sequence;Generation=$state.generation
        Cursor=[string]$state.position;Snapshot=$Source.Session.Fingerprint;Size=$Settings.BatchSize;InitialUtc=$Source.Session.InitialUtc
        DelayMilliseconds=$Settings.OutlookDelayMilliseconds;Unavailable=$Settings.OutlookUnavailable}
    if ($Source.Session.Variant -ceq '2.0') {
        $fingerprint=if ($null -eq $Source.Session.SemanticProfile) {Get-TfiOutlookHash 'outlook-rules-1.0'} else {$Source.Session.SemanticProfile.Fingerprint}
        $request | Add-Member -NotePropertyName CorpusVariant -NotePropertyValue '2.0'
        $request | Add-Member -NotePropertyName SemanticFingerprint -NotePropertyValue $fingerprint
    }
    $request
}
function Complete-TfiHeterogeneousAcquisition($Store,$Source,$Settings,$Request,[string]$Json) {
    $reply=ConvertFrom-Json -InputObject $Json
    $fields=@('Channel','Instance','Sequence','Generation','Cursor','Snapshot','Size','Status','Milliseconds','StartedTick','FinishedTick','Batch')
    if ($Source.Entry.Channel -ceq 'Outlook' -and $Source.Session.Variant -ceq '2.0') {
        $fields+=@('CorpusVariant','SemanticFingerprint')
        $fingerprint=if ($null -eq $Source.Session.SemanticProfile) {Get-TfiOutlookHash 'outlook-rules-1.0'} else {$Source.Session.SemanticProfile.Fingerprint}
        Assert-TfiSupervisorShape $reply $fields
        if ($Request.CorpusVariant -cne '2.0' -or $reply.CorpusVariant -cne $Request.CorpusVariant -or
            $reply.SemanticFingerprint -cne $Request.SemanticFingerprint -or $Request.SemanticFingerprint -cne $fingerprint) { throw 'TFI_HET_STALE' }
    } else { Assert-TfiSupervisorShape $reply $fields }
    if ($reply.Channel -cne $Source.Entry.Channel -or $reply.Channel -cne $Request.Channel -or
        $reply.Instance -cne $Request.Instance -or $reply.Instance -cne $Source.Entry.InstanceId -or
        $reply.Sequence -ne $Request.Sequence -or $Source.Sequence -ne $Request.Sequence -or
        $reply.Generation -ne $Request.Generation -or $reply.Cursor -cne $Request.Cursor -or
        $reply.Snapshot -cne $Request.Snapshot -or $reply.Size -ne $Request.Size -or
        $reply.StartedTick -le 0 -or $reply.FinishedTick -lt $reply.StartedTick -or
        $reply.Milliseconds -lt 0 -or $reply.Status -cnotin @('Acquired','Unavailable')) { throw 'TFI_HET_STALE' }
    if ($Source.Entry.Channel -ceq 'Teams') {
        if ($reply.Status -cne 'Acquired' -or $null -eq $reply.Batch) { throw 'TFI_HET_STALE' }
        $priorFailures=$Source.Failures
        Complete-TfiSupervisorAcquisition $Store $Source $Settings.TeamsSettings $Request $Json
        if ($Source.Failures -eq 0 -and $null -ne $Source.PSObject.Properties['LastSuccessfulAcquisitionUtc']) {
            $Source.LastSuccessfulAcquisitionUtc=[datetime]::UtcNow
            if ($priorFailures -gt 0) {$Source.Recoveries++}
        }
        return
    }
    $isCalendar=$Source.Entry.Channel -ceq 'Calendar'
    $state=if ($isCalendar) {Get-TfiCalendarState $Source.Session} else {Get-TfiOutlookState $Source.Session}
    if ($state.generation -ne $Request.Generation -or [string]$state.position -cne $Request.Cursor -or
        $state.fingerprint -cne $Request.Snapshot -or $Source.Session.Fingerprint -cne $Request.Snapshot -or
        ($reply.Status -ceq 'Unavailable') -ne [bool]$Request.Unavailable) { throw 'TFI_HET_STALE' }
    if ($reply.Status -ceq 'Unavailable') {
        if ($null -ne $reply.Batch) { throw 'TFI_HET_STALE' }
    } elseif ($null -eq $reply.Batch) { throw 'TFI_HET_STALE' }
    if ($Source.Acquisitions -eq 0) { $Source.FirstStartTick=$reply.StartedTick;$Source.FirstEndTick=$reply.FinishedTick }
    $Source.Acquisitions++;$Source.AcquisitionMs+=[double]$reply.Milliseconds
    Add-TfiSupervisorSample $Source.Samples.Acquisition ([double]$reply.Milliseconds)
    $watch=[Diagnostics.Stopwatch]::StartNew()
    if ($isCalendar) {
        if ($reply.Status -ceq 'Unavailable') { $result=Invoke-TfiCalendarBatch $Source.Session $Request.Size -Unavailable }
        else { $result=Invoke-TfiCalendarBatch $Source.Session $Request.Size -AcquiredBatch $reply.Batch }
    } elseif ($reply.Status -ceq 'Unavailable') { $result=Invoke-TfiOutlookBatch $Source.Session $Request.Size -Unavailable }
    else { $result=Invoke-TfiOutlookBatch $Source.Session $Request.Size -AcquiredBatch $reply.Batch }
    $watch.Stop()
    # Outlook ainda não expõe relógios separados de commit e processamento.
    Add-TfiSupervisorSample $Source.Samples.ProcessingAndCommit $watch.Elapsed.TotalMilliseconds
    $Source.Observations+=$result.Observations
    if ($result.Observations -gt 0 -and $Source.FirstCommitTick -eq 0) { $Source.FirstCommitTick=[Diagnostics.Stopwatch]::GetTimestamp() }
    $Source.Completed=$result.Complete;$Source.State=$result.State
    if ($result.State -ceq 'Unavailable') { Invoke-TfiSupervisorFailure $Source $Settings.TeamsSettings 'Unavailable' }
    else {
        if ($null -ne $Source.PSObject.Properties['LastSuccessfulAcquisitionUtc']) {
            if ($Source.Failures -gt 0) {$Source.Recoveries++}
            $Source.LastSuccessfulAcquisitionUtc=[datetime]::UtcNow
        }
        $Source.Failures=0;$Source.NextAt=[datetime]::UtcNow.AddMilliseconds($Settings.PollMilliseconds)
    }
}
function Invoke-TfiHeterogeneousSupervisor($Store,$Settings,[int]$MaxPolls,[switch]$Interactive,[scriptblock]$Publish=$null,[ValidateRange(1,600)][int]$ReportSeconds=30,[string]$OperationalRunId,
    [switch]$EngineeringProgress,[ValidateRange(0,3600)][int]$EngineeringBudgetSeconds=0) {
    if (($EngineeringProgress -or $EngineeringBudgetSeconds -gt 0) -and
        ($OperationalRunId -or $Interactive -or $MaxPolls -le 0 -or $Settings.Schema -cne 'TFI.Multichannel/1.4' -or
        $Settings.Mode -cne 'Sequential' -or $Settings.Ai.Enabled)) {throw 'TFI_ENG_FINITE_SYNTHETIC_ONLY'}
    $teamsId=$Settings.TeamsSettings.Sources[0].InstanceId;$outlookId=$Settings.Outlook.InstanceId
    $schema=if ($Settings.Schema -ceq 'TFI.Multichannel/1.4') {6} elseif ($Settings.Schema -ceq 'TFI.Multichannel/1.3') {5} elseif ($Settings.Schema -ceq 'TFI.Multichannel/1.2') {4} else {3}
    & (Get-Module TFI.Persistence) {
        param($s,$team,$out,$schema)
        if ((Invoke-TfiSql $s.Connection 'PRAGMA user_version' @{} Scalar) -ne $schema) { throw 'TFI_MC_SCHEMA' }
        $p=@{team=$team;out=$out}
        if ((Invoke-TfiSql $s.Connection 'SELECT count(*) FROM channel_instance WHERE instance<>@team COLLATE BINARY' $p Scalar) -ne 0 -or
            (Invoke-TfiSql $s.Connection 'SELECT count(*) FROM outlook_instance WHERE instance<>@out COLLATE BINARY' $p Scalar) -ne 0) { throw 'TFI_MC_IDENTITY' }
    } $Store $teamsId $outlookId $schema
    $team=$null;$out=$null;$mail=$null
    if ($Settings.TeamsEnabled) { $team=@(New-TfiSupervisorSessions $Store $Settings.TeamsSettings)[0] }
    if ($Settings.Outlook.Enabled) {
        $out=New-TfiOutlookSession $Store $Settings.Outlook
        $mail=[pscustomobject]@{Entry=[pscustomobject]@{Channel='Outlook';InstanceId=$out.Instance};Session=$out;Job=$null;Sequence=0L
            Completed=$false;State='Pending';Failures=0;FailureTotal=0;NextAt=[datetime]::MinValue;Observations=0L;Acquisitions=0L
            Timeouts=0L;AcquisitionMs=0.0;FirstStartTick=0L;FirstEndTick=0L;FirstCommitTick=0L;LastFailure=$null;LateReturns=0L;Quarantines=0L;BlockedRounds=0L
            Samples=@{Acquisition=[Collections.Generic.List[double]]::new();ProcessingAndCommit=[Collections.Generic.List[double]]::new()}}
    }
    $calSources=@()
    if ($schema -in @(5,6) -and $Settings.Calendar.Enabled) {
        $calSources=@(foreach ($entry in $Settings.Calendar.Sources) {
            if (-not $entry.Enabled) { continue }
            $session=New-TfiCalendarSession $Store $entry $Settings.Calendar
            [pscustomobject]@{Entry=[pscustomobject]@{Channel='Calendar';InstanceId=$session.Instance};Session=$session;Job=$null;Sequence=0L
                Completed=$false;State='Pending';Failures=0;FailureTotal=0;NextAt=[datetime]::MinValue;Observations=0L;Acquisitions=0L
                Timeouts=0L;AcquisitionMs=0.0;FirstStartTick=0L;FirstEndTick=0L;FirstCommitTick=0L;LastFailure=$null;LateReturns=0L;Quarantines=0L;BlockedRounds=0L
                Samples=@{Acquisition=[Collections.Generic.List[double]]::new();ProcessingAndCommit=[Collections.Generic.List[double]]::new()}}
        })
    }
    $sources=@(@($team,$mail)+$calSources | Where-Object { $null -ne $_ })
    foreach ($source in $sources) {
        $source | Add-Member -NotePropertyName LastSuccessfulAcquisitionUtc -NotePropertyValue $null
        $source | Add-Member -NotePropertyName Recoveries -NotePropertyValue ([long]0)
        $source | Add-Member -NotePropertyName Retries -NotePropertyValue ([long]0)
        $source | Add-Member -NotePropertyName StoppedReturns -NotePropertyValue ([long]0)
    }
    $aiRun=$null;$aiState='Disabled';$aiQuality=@()
    if ($schema -eq 6) {
        try {
            $aiRun=Start-TfiAiLedger $Store $Settings.Ai $OperationalRunId
            if ($Settings.Ai.Enabled) {
                $aiState='Simulated'
                $aiQuality=@(Measure-TfiAiQuality $Settings.Ai)
            }
        } catch {
            $aiState='Unavailable';$aiRun=$null
            try { Stop-TfiAiIntake $Store } catch { Write-Host 'TFI_AI_LEDGER_FAILED' }
        }
    }
    $pool=$null;$round=0;$peakSlots=0;$peakCredits=0;$stop=$false;$runState='RetryExhausted'
    $watch=[Diagnostics.Stopwatch]::StartNew();$reportClock=[Diagnostics.Stopwatch]::StartNew();$reportFailures=0
    $process=[Diagnostics.Process]::GetCurrentProcess();$cpuStart=$process.TotalProcessorTime.TotalMilliseconds
    $resources=@{CpuMs=0.0;SampledPeakPrivateBytes=0L;SampledPeakWorkingSetBytes=0L;SampledPeakDurableBacklog=0L;SampleFailures=0}
    $root=$script:tfiSyntheticRoot
    $budgetReached=$false
    $lastAdvanceMs=0.0;$lastObservations=0L
    if ($EngineeringProgress) {Write-Host 'TFI_7E3_PROGRESS stage=SupervisorStart'}
    try {
        if ($Settings.Mode -ceq 'Concurrent') { $pool=[runspacefactory]::CreateRunspacePool(1,[int]$Settings.Workers);$pool.Open() }
        while (-not $stop) {
            if ($EngineeringBudgetSeconds -gt 0 -and $watch.Elapsed.TotalSeconds -ge $EngineeringBudgetSeconds) {$budgetReached=$true;$stop=$true;break}
            $round++
            if ($null -ne $team) {
                try { Invoke-TfiSupervisorDrain $Store $team $Settings.TeamsSettings }
                catch { if ($team.Failures -lt 3) { Invoke-TfiSupervisorFailure $team $Settings.TeamsSettings 'ProjectionFailed' } }
            }
            foreach ($source in $sources) {
                $job=$source.Job
                if ($null -eq $job) { continue }
                if (-not $job.Expired -and -not $job.Async.IsCompleted -and $job.Clock.ElapsedMilliseconds -gt $Settings.TimeoutMilliseconds) {
                    $job.Expired=$true;$source.Timeouts++;$source.Quarantines++;$source.Sequence++
                    Invoke-TfiSupervisorFailure $source $Settings.TeamsSettings 'Quarantined'
                }
                if (-not $job.Async.IsCompleted) { continue }
                try {
                    $output=@($job.PowerShell.EndInvoke($job.Async))
                    if ($job.Expired) { $source.LateReturns++ }
                    else {
                        if ($job.PowerShell.HadErrors -or $output.Count -ne 1) { throw 'TFI_HET_WORKER' }
                        $reply=ConvertFrom-Json -InputObject ([string]$output[0])
                        $duration=1000.0*($reply.FinishedTick-$job.DispatchTick)/[Diagnostics.Stopwatch]::Frequency
                        if ($duration -lt 0 -or $reply.StartedTick -lt $job.DispatchTick) { throw 'TFI_HET_WORKER_CLOCK' }
                        if ($duration -gt $Settings.TimeoutMilliseconds) {
                            $source.Timeouts++;$source.Sequence++
                            Invoke-TfiSupervisorFailure $source $Settings.TeamsSettings 'Timeout'
                        } else {
                            # Reavaliar capacidade antes de consumir uma reserva; as demais continuam reservadas.
                            $active=@($sources | Where-Object { $null -ne $_.Job }).Count
                            if (-not (Test-TfiSupervisorCredit $Store (($active-1)*$Settings.BatchSize) $Settings.BatchSize)) {
                                $source.BlockedRounds++;$source.State='Backpressure'
                            } else { Complete-TfiHeterogeneousAcquisition $Store $source $Settings $job.Request ([string]$output[0]) }
                        }
                    }
                } catch { if (-not $job.Expired) { Invoke-TfiSupervisorFailure $source $Settings.TeamsSettings 'AcquisitionFailed' } }
                finally { $job.PowerShell.Dispose();$source.Job=$null }
            }
            for ($offset=0;$offset -lt $sources.Count;$offset++) {
                if ($EngineeringBudgetSeconds -gt 0 -and $watch.Elapsed.TotalSeconds -ge $EngineeringBudgetSeconds) {$budgetReached=$true;$stop=$true;break}
                $source=$sources[($round-1+$offset)%$sources.Count]
                if ($null -ne $source.Job -or $source.Completed -or $source.Failures -ge 3 -or $source.NextAt -gt [datetime]::UtcNow) { continue }
                if ($source.Entry.Channel -ceq 'Teams') {
                    $state=Get-TfiPersistenceState $Store $teamsId
                    if ($state.confirmed -gt $state.projected) { continue }
                }
                $active=@($sources | Where-Object { $null -ne $_.Job }).Count
                if ($null -ne $pool -and $active -ge $Settings.Workers) { continue }
                $reserved=$active*$Settings.BatchSize
                if (-not (Test-TfiSupervisorCredit $Store $reserved $Settings.BatchSize)) { $source.State='Backpressure';$source.BlockedRounds++;continue }
                $req=New-TfiHeterogeneousRequest $Store $source $Settings
                $json=ConvertTo-Json -InputObject $req -Depth 8 -Compress
                if ($EngineeringBudgetSeconds -gt 0 -and $watch.Elapsed.TotalSeconds -ge $EngineeringBudgetSeconds) {$budgetReached=$true;$stop=$true;break}
                $source.State='Acquiring'
                if ($source.Failures -gt 0) {$source.Retries++}
                if ($EngineeringProgress) {Write-Host ('TFI_7E3_PROGRESS stage=Dispatch round={0} source={1} instance={2} observations={3} elapsedMs={4:F0}' -f $round,$source.Entry.Channel,$source.Entry.InstanceId,$source.Observations,$watch.Elapsed.TotalMilliseconds)}
                try {
                    if ($null -eq $pool) {
                        $clock=[Diagnostics.Stopwatch]::StartNew()
                        $output=& $script:TfiHeterogeneousWorker $root $json
                        if ($clock.ElapsedMilliseconds -gt $Settings.TimeoutMilliseconds) {
                            $source.Timeouts++;$source.Sequence++;Invoke-TfiSupervisorFailure $source $Settings.TeamsSettings 'Timeout'
                        } else { Complete-TfiHeterogeneousAcquisition $Store $source $Settings $req $output }
                        $peakSlots=[Math]::Max($peakSlots,1);$peakCredits=[Math]::Max($peakCredits,$Settings.BatchSize)
                    } else {
                        $ps=[powershell]::Create()
                        try {
                            $ps.RunspacePool=$pool
                            $null=$ps.AddScript($script:TfiHeterogeneousWorker.ToString()).AddArgument($root).AddArgument($json)
                            $clock=[Diagnostics.Stopwatch]::StartNew();$dispatch=[Diagnostics.Stopwatch]::GetTimestamp();$async=$ps.BeginInvoke()
                            $source.Job=[pscustomobject]@{PowerShell=$ps;Async=$async;Request=$req;Clock=$clock;DispatchTick=$dispatch;Expired=$false}
                            $ps=$null;$peakSlots=[Math]::Max($peakSlots,$active+1);$peakCredits=[Math]::Max($peakCredits,$reserved+$Settings.BatchSize)
                        } finally { if ($null -ne $ps) { $ps.Dispose() } }
                    }
                } catch { Invoke-TfiSupervisorFailure $source $Settings.TeamsSettings 'AcquisitionFailed' }
                if ($EngineeringProgress) {
                    $totalNow=[long](($sources | Measure-Object -Property Observations -Sum).Sum)
                    if ($totalNow -gt $lastObservations) {$lastAdvanceMs=$watch.Elapsed.TotalMilliseconds;$lastObservations=$totalNow}
                    $noAdvanceMs=$watch.Elapsed.TotalMilliseconds-$lastAdvanceMs
                    Write-Host ('TFI_7E3_PROGRESS stage=Return round={0} source={1} observations={2} total={3} elapsedMs={4:F0} noObservationMs={5:F0} state={6}' -f $round,$source.Entry.InstanceId,$source.Observations,$totalNow,$watch.Elapsed.TotalMilliseconds,$noAdvanceMs,$source.State)
                }
            }
            if ($stop) {break}
            if ($null -ne $aiRun -and $aiState -ceq 'Simulated') {
                try { Invoke-TfiAiDrain $Store $Settings.Ai $aiRun -Governed:([bool]$OperationalRunId) }
                catch {
                    $aiState='Unavailable'
                    try { Stop-TfiAiIntake $Store } catch { Write-Host 'TFI_AI_LEDGER_FAILED' }
                }
            }
            try {
                $process.Refresh();$resources.CpuMs=$process.TotalProcessorTime.TotalMilliseconds-$cpuStart
                $resources.SampledPeakPrivateBytes=[Math]::Max($resources.SampledPeakPrivateBytes,$process.PrivateMemorySize64)
                $resources.SampledPeakWorkingSetBytes=[Math]::Max($resources.SampledPeakWorkingSetBytes,$process.WorkingSet64)
                $pending=& (Get-Module TFI.Persistence) { param($s) Invoke-TfiSql $s.Connection 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar } $Store
                $resources.SampledPeakDurableBacklog=[Math]::Max($resources.SampledPeakDurableBacklog,[long]$pending)
            } catch { $resources.SampleFailures++ }
            if ($null -ne $Publish -and ($round -eq 1 -or $reportClock.Elapsed.TotalSeconds -ge $ReportSeconds)) {
                try {
                    $ts=if ($null -eq $team) {'Disabled'} else {$team.State}
                    $os=if ($null -eq $mail) {'Disabled'} else {$mail.State}
                    if ($schema -in @(5,6)) {
                        $cal=if ($Settings.Calendar.Enabled) {Get-TfiCalendarInsights $Store $Settings.Calendar} else {$null}
                        if ($schema -eq 6) {
                            $aiInsights=Get-TfiAiInsights $Store $Settings.Ai $aiState
                            $aiInsights.Quality=$aiQuality
                            if ($OperationalRunId) {
                                $health=Get-TfiOperationalHealth $Store $Settings $sources ([pscustomobject]$resources) 'Running' $aiState $peakSlots $peakCredits
                                $null=& $Publish $team $out $ts $os $cal $aiInsights $health
                            } else { $null=& $Publish $team $out $ts $os $cal $aiInsights }
                        } else { $null=& $Publish $team $out $ts $os $cal }
                    } else { $null=& $Publish $team $out $ts $os }
                } catch { $reportFailures++;Write-Host 'TFI_MC_REPORT_FAILED' }
                $reportClock.Restart()
            }
            if ($Interactive -and [Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'S') { $stop=$true;$runState='OperatorStop' }
            if ($MaxPolls -gt 0 -and $round -ge $MaxPolls) { $stop=$true;$runState='RoundLimit' }
            if (@($sources | Where-Object { -not $_.Completed -and $_.Failures -lt 3 }).Count -eq 0 -and
                @($sources | Where-Object { $null -ne $_.Job }).Count -eq 0) { $stop=$true }
            if (-not $stop -and $EngineeringBudgetSeconds -gt 0 -and $watch.Elapsed.TotalSeconds -ge $EngineeringBudgetSeconds) {$budgetReached=$true;$stop=$true}
            if (-not $stop) { Start-Sleep -Milliseconds $Settings.PollMilliseconds }
        }
    } finally {
        if ($EngineeringProgress) {Write-Host ('TFI_7E3_PROGRESS stage=Drain budgetReached='+$budgetReached)}
        foreach ($source in $sources) {
            if ($null -ne $source.Job) {
                $source.Sequence++
                try { $null=$source.Job.PowerShell.EndInvoke($source.Job.Async) } catch { }
                finally {$source.Job.PowerShell.Dispose();$source.Job=$null;$source.State='StoppedPending';$source.StoppedReturns++}
            }
        }
        if ($null -ne $team) {
            try { Invoke-TfiSupervisorDrain $Store $team $Settings.TeamsSettings }
            catch { $team.State='ProjectionFailed';$team.Completed=$false }
            $state=Get-TfiPersistenceState $Store $teamsId
            if ($state.confirmed -gt $state.projected) { $team.Completed=$false;$team.State='ProjectionPending' }
        }
        if ($null -ne $pool) { $pool.Dispose() }
        try {
            $process.Refresh();$resources.CpuMs=$process.TotalProcessorTime.TotalMilliseconds-$cpuStart
            $resources.SampledPeakPrivateBytes=[Math]::Max($resources.SampledPeakPrivateBytes,$process.PrivateMemorySize64)
            $resources.SampledPeakWorkingSetBytes=[Math]::Max($resources.SampledPeakWorkingSetBytes,$process.WorkingSet64)
        } catch { $resources.SampleFailures++ }
        finally { $process.Dispose() }
    }
    $watch.Stop()
    $telemetry=@(foreach ($source in $sources) {
        $latency=[ordered]@{}
        foreach ($stage in @($source.Samples.Keys | Sort-Object)) { $latency[$stage]=Measure-TfiSupervisorSamples $source.Samples[$stage] }
        [pscustomobject]@{Channel=$source.Entry.Channel;Instance=$source.Entry.InstanceId;State=$source.State;Completed=$source.Completed
            Observations=$source.Observations;Acquisitions=$source.Acquisitions;Failures=$source.FailureTotal;Timeouts=$source.Timeouts
            Quarantines=$source.Quarantines;LateReturns=$source.LateReturns;BlockedRounds=$source.BlockedRounds;LastFailure=$source.LastFailure
            FirstStartTick=$source.FirstStartTick;FirstEndTick=$source.FirstEndTick;FirstCommitTick=$source.FirstCommitTick;Latency=[pscustomobject]$latency}
    })
    $teamsSnapshot=if ($null -ne $team) {Get-TfiSyntheticInsights $Store $teamsId} else {$null}
    $outlookSnapshot=if ($null -ne $out) {Get-TfiOutlookInsights $out} else {$null}
    $total=[long](($telemetry | Measure-Object -Property Observations -Sum).Sum)
    $result=[pscustomobject]@{Schema='TFI.Multichannel.Result/1.1';Mode=$Settings.Mode;Rounds=$round;ElapsedMs=$watch.Elapsed.TotalMilliseconds
        PeakSlots=$peakSlots;PeakCredits=$peakCredits;WorkloadThroughput=if ($watch.Elapsed.TotalMilliseconds -gt 0) {1000.0*$total/$watch.Elapsed.TotalMilliseconds} else {$null}
        Resources=[pscustomobject]$resources;Sources=$telemetry
        TeamsState=if ($null -eq $team) {'Disabled'} else {$team.State};OutlookState=if ($null -eq $mail) {'Disabled'} else {$mail.State}
        TeamsComplete=($null -ne $team -and $team.Completed);OutlookComplete=($null -ne $mail -and $mail.Completed)
        Teams=$teamsSnapshot;Outlook=$outlookSnapshot;ReportFailures=$reportFailures}
    if ($schema -in @(5,6)) {
        $result.Schema='TFI.Multichannel.Result/1.3'
        $cal=if ($Settings.Calendar.Enabled) {Get-TfiCalendarInsights $Store $Settings.Calendar} else {$null}
        $result | Add-Member -NotePropertyName Calendar -NotePropertyValue $cal
        $result | Add-Member -NotePropertyName CalendarComplete -NotePropertyValue ($Settings.Calendar.Enabled -and @($calSources | Where-Object { -not $_.Completed }).Count -eq 0)
    }
    if ($schema -eq 6) {
        try {
            Stop-TfiAiIntake $Store
            $aiInsights=Get-TfiAiInsights $Store $Settings.Ai $aiState
            $aiInsights.Quality=$aiQuality
        } catch {
            $aiInsights=[pscustomobject]@{State='Unavailable';PresentationLocale=$Settings.Ai.PresentationLocale;Quality=@()}
        }
        $result.Schema='TFI.Multichannel.Result/1.4'
        $result | Add-Member -NotePropertyName Ai -NotePropertyValue $aiInsights
        if ($OperationalRunId) {
            if (@($sources | Where-Object { -not $_.Completed }).Count -eq 0) {$runState='CorpusCompleted'}
            $health=Get-TfiOperationalHealth $Store $Settings $sources ([pscustomobject]$resources) $runState $aiInsights.State $peakSlots $peakCredits
            $result | Add-Member -NotePropertyName OperationalHealth -NotePropertyValue $health
        }
    }
    if ($EngineeringProgress -or $EngineeringBudgetSeconds -gt 0) {
        $result | Add-Member -NotePropertyName EngineeringExecution -NotePropertyValue ([pscustomobject]@{
            State=if ($budgetReached) {'TimeBudget'} elseif ($EngineeringBudgetSeconds -gt 0) {'NotReached'} else {'NotRequested'}
            BudgetSeconds=$EngineeringBudgetSeconds;LoopAndDrainMs=$watch.Elapsed.TotalMilliseconds;Scope='AdmissionAtSafeBoundary'})
    }
    $result
}
