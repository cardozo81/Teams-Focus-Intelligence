# Composição multifonte exclusivamente sintética. Nenhuma conexão no trabalhador.
. (Join-Path $PSScriptRoot 'PersistentSynthetic.ps1')

function Assert-TfiSupervisorShape($Value,[string[]]$Fields) {
    if ($null -eq $Value -or $Value -isnot [pscustomobject]) { throw 'TFI_MULTI_CONFIG' }
    $names=@($Value.PSObject.Properties.Name)
    if ($names.Count -ne $Fields.Count -or @($Fields | Where-Object { $_ -cnotin $names }).Count -ne 0) { throw 'TFI_MULTI_CONFIG' }
}
function Assert-TfiSupervisorInt($Value,[int]$Min,[int]$Max) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt $Min -or $Value -gt $Max) { throw 'TFI_MULTI_CONFIG' }
}
function ConvertTo-TfiSupervisorSettings($Value) {
    Assert-TfiSupervisorShape $Value @('Schema','Mode','Workers','BatchSize','MaxBacklog','PollMilliseconds','TimeoutMilliseconds','MaxFailures','Sources')
    if ($Value.Schema -cne 'TFI.Supervisor/1.0' -or $Value.Mode -cnotin @('Sequential','Concurrent') -or $Value.Sources -isnot [array] -or $Value.Sources.Count -notin 1..4) { throw 'TFI_MULTI_CONFIG' }
    Assert-TfiSupervisorInt $Value.Workers 1 4
    Assert-TfiSupervisorInt $Value.BatchSize 1 7
    Assert-TfiSupervisorInt $Value.MaxBacklog 7 500
    Assert-TfiSupervisorInt $Value.PollMilliseconds 50 5000
    Assert-TfiSupervisorInt $Value.TimeoutMilliseconds 100 60000
    Assert-TfiSupervisorInt $Value.MaxFailures 1 5
    if ($Value.Workers*$Value.BatchSize -gt $Value.MaxBacklog) { throw 'TFI_MULTI_CREDIT' }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $catalog=Read-TfiSyntheticFixture 'synthetic-data/scenarios/catalog.v1.json'
    $enabled=0
    foreach ($entry in $Value.Sources) {
        Assert-TfiSupervisorShape $entry @('InstanceId','Channel','Adapter','Enabled','FromUtc','ProductProfile','DelayMilliseconds','Seed','ScenarioIds')
        if ($entry.InstanceId -isnot [string] -or $entry.InstanceId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}\z' -or
            -not $seen.Add($entry.InstanceId) -or $entry.Channel -cne 'Teams' -or $entry.Adapter -cne 'Synthetic' -or $entry.Enabled -isnot [bool] -or
            $entry.ProductProfile -cnotin @('product-01','sem02-product-1.0','sem03-product-1.0','sem03h1-product-1.0','sem03h2-product-1.0','sem03h3-product-1.0') -or
            $entry.ScenarioIds -isnot [array] -or $entry.ScenarioIds.Count -notin 1..25) { throw 'TFI_MULTI_CONFIG' }
        Assert-TfiSupervisorInt $entry.DelayMilliseconds 0 10000
        Assert-TfiSupervisorInt $entry.Seed 0 2147483647
        foreach ($scenario in $entry.ScenarioIds) {
            if ($scenario -isnot [string] -or $scenario -cnotin $catalog.Scenarios.Id) { throw 'TFI_MULTI_CONFIG' }
        }
        if ($null -ne $entry.FromUtc) {
            $parsed=[datetimeoffset]::MinValue
            if ($entry.FromUtc -isnot [string] -or $entry.FromUtc -cnotmatch '\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z' -or
                -not [datetimeoffset]::TryParseExact($entry.FromUtc,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)) { throw 'TFI_MULTI_FROM' }
        }
        if ($entry.Enabled) { $enabled++ }
    }
    if ($enabled -eq 0) { throw 'TFI_MULTI_NO_SOURCE' }
    # Cópia independente; os parâmetros nunca são executados como código.
    ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value -Depth 8 -Compress)
}
function New-TfiSupervisorSourceConfiguration($Entry) {
    $cfg=Read-TfiSyntheticFixture 'config/synthetic.example.json'
    $cfg.InstanceId=$Entry.InstanceId
    $cfg.Seed=$Entry.Seed
    $cfg.ScenarioIds=@($Entry.ScenarioIds)
    $cfg
}
function New-TfiSupervisorSessions($Store,$Settings) {
    # Validar todo o cadastro contra as identidades persistidas antes de inicializar qualquer instância.
    $existing=& (Get-Module TFI.Persistence) {
        param($s)
        ,(Invoke-TfiSql $s.Connection 'SELECT * FROM channel_instance ORDER BY instance' @{} Rows)
    } $Store
    foreach ($row in $existing) {
        $match=@($Settings.Sources | Where-Object { $_.InstanceId -ieq $row.instance })
        if ($match.Count -ne 1 -or $match[0].InstanceId -cne $row.instance -or $row.adapter -cne 'Synthetic' -or $row.adapter_version -cne '0.1.0') { throw 'TFI_MULTI_IDENTITY' }
    }
    $prepared=@(foreach ($entry in $Settings.Sources) {
        if (-not $entry.Enabled) { continue }
        $cfg=New-TfiSupervisorSourceConfiguration $entry
        $prior=Get-TfiPersistenceState $Store $entry.InstanceId
        $cursor=''
        if ($null -ne $prior) {
            $expected=& (Get-Module TFI.Persistence) { param($v) Get-TfiUtc $v } $entry.FromUtc
            if ($prior.initial_utc -cne $expected) { throw 'TFI_MULTI_INITIAL_BOUNDARY' }
            $cursor=$prior.cursor
        }
        # Prova de compatibilidade do cursor com o catálogo/seed antes de qualquer escrita.
        $probe=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $cfg -Cursor $cursor -BatchSize 1
        if ($null -ne $probe.Error) { throw 'TFI_MULTI_SOURCE_CONFIGURATION' }
        [pscustomobject]@{Entry=$entry;Configuration=$cfg}
    })
    foreach ($p in $prepared) {
        $session=New-TfiSyntheticPersistenceSession -Store $Store -SourceConfiguration $p.Configuration -InitialUtc $p.Entry.FromUtc -ProductProfile $p.Entry.ProductProfile
        [pscustomobject]@{Entry=$p.Entry;Configuration=$p.Configuration;Session=$session;Job=$null;Sequence=0L;Completed=$false
            State='Pending';Failures=0;FailureTotal=0;NextAt=[datetime]::MinValue;Observations=0L;Acquisitions=0L;Timeouts=0L
            AcquisitionMs=0.0;ProcessingMs=0.0;CommitMs=0.0;ProjectionMs=0.0;FirstStartTick=0L;FirstEndTick=0L;FirstCommitTick=0L;LastFailure=$null;LateReturns=0;Quarantines=0;BlockedRounds=0
            Samples=@{Acquisition=[Collections.Generic.List[double]]::new();Processing=[Collections.Generic.List[double]]::new();Commit=[Collections.Generic.List[double]]::new();Projection=[Collections.Generic.List[double]]::new()}}
    }
}
# Código fixo de aquisição. Somente configuração serializada, token e caminho de módulo interno.
$script:TfiAcquisitionWorker={
    param([string]$AdapterPath,[string]$RequestJson)
    $ErrorActionPreference='Stop'
    $ProgressPreference='SilentlyContinue'
    $req=ConvertFrom-Json -InputObject $RequestJson
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $started=[Diagnostics.Stopwatch]::GetTimestamp()
    Import-Module $AdapterPath -Scope Local -ErrorAction Stop
    if ($req.DelayMilliseconds -gt 0) { Start-Sleep -Milliseconds $req.DelayMilliseconds }
    $batch=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $req.Configuration -Cursor $req.Cursor -BatchSize ([int]$req.Size)
    $watch.Stop()
    ConvertTo-Json -InputObject ([pscustomobject]@{Instance=$req.Instance;Sequence=$req.Sequence;Generation=$req.Generation
        Cursor=$req.Cursor;Snapshot=$req.Snapshot;Size=$req.Size;Milliseconds=$watch.Elapsed.TotalMilliseconds;StartedTick=$started;FinishedTick=[Diagnostics.Stopwatch]::GetTimestamp();Batch=$batch}) -Depth 12 -Compress
}
function New-TfiSupervisorRequest($Source,$State,[int]$Size) {
    $Source.Sequence++
    [pscustomobject]@{Instance=$Source.Entry.InstanceId;Sequence=$Source.Sequence;Generation=$State.generation;Cursor=$State.cursor
        Snapshot=$Source.Session.Snapshot.EffectiveConfiguration.ConfigurationVersion;Size=$Size
        Configuration=$Source.Configuration;DelayMilliseconds=$Source.Entry.DelayMilliseconds}
}
function Invoke-TfiSupervisorFailure($Source,$Settings,[string]$Code) {
    $Source.Failures++; $Source.FailureTotal++; $Source.LastFailure=$Code
    $Source.State=if ($Source.Failures -ge $Settings.MaxFailures) {'RetryExhausted'} else {$Code}
    $delay=[Math]::Min(30000,$Settings.PollMilliseconds*[Math]::Pow(2,$Source.Failures-1))
    $Source.NextAt=[datetime]::UtcNow.AddMilliseconds($delay)
}
function Complete-TfiSupervisorAcquisition($Store,$Source,$Settings,$Request,[string]$Json) {
    $reply=ConvertFrom-Json -InputObject $Json
    $state=Get-TfiPersistenceState $Store $Source.Entry.InstanceId
    if ($reply.Instance -cne $Request.Instance -or $reply.Sequence -ne $Request.Sequence -or
        $reply.Generation -ne $Request.Generation -or $reply.Cursor -cne $Request.Cursor -or $reply.Snapshot -cne $Request.Snapshot -or
        $reply.Size -ne $Request.Size -or $state.generation -ne $Request.Generation -or $state.cursor -cne $Request.Cursor -or
        $Source.Sequence -ne $Request.Sequence -or $Source.Session.Snapshot.EffectiveConfiguration.ConfigurationVersion -cne $Request.Snapshot -or
        $null -eq $reply.Batch -or $reply.Batch.Events.Count -gt $Request.Size) { throw 'TFI_MULTI_STALE' }
    if ($reply.StartedTick -le 0 -or $reply.FinishedTick -lt $reply.StartedTick) { throw 'TFI_MULTI_WORKER_CLOCK' }
    if ($Source.Acquisitions -eq 0) { $Source.FirstStartTick=$reply.StartedTick; $Source.FirstEndTick=$reply.FinishedTick }
    $Source.Acquisitions++; $Source.AcquisitionMs+=[double]$reply.Milliseconds
    Add-TfiSupervisorSample $Source.Samples.Acquisition ([double]$reply.Milliseconds)
    $batch=$reply.Batch
    $requestCursor=$Request.Cursor
    $requestSize=$Request.Size
    $reader={
        param($Cursor,$Size)
        if ($Cursor -cne $requestCursor -or $Size -ne $requestSize) { throw 'TFI_MULTI_STALE' }
        $batch
    }.GetNewClosure()
    $old=$Source.Session.ReadBatch
    $Source.Session.ReadBatch=$reader
    try {
        $at=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $result=Invoke-TfiPersistentBatch -Session $Source.Session -ProcessedAtUtc $at -BatchSize $Request.Size
    } finally { $Source.Session.ReadBatch=$old }
    $Source.Observations+=$result.Observations
    $Source.ProcessingMs+=[Math]::Max(0,$result.TotalMs-$result.CriticalMs)
    $Source.CommitMs+=$result.CriticalMs
    Add-TfiSupervisorSample $Source.Samples.Processing ([Math]::Max(0,$result.TotalMs-$result.CriticalMs))
    Add-TfiSupervisorSample $Source.Samples.Commit $result.CriticalMs
    if ($result.Observations -gt 0 -and $Source.FirstCommitTick -eq 0) { $Source.FirstCommitTick=[Diagnostics.Stopwatch]::GetTimestamp() }
    $Source.Completed=$result.Complete
    $Source.State=$result.State
    if ($result.State -ceq 'Unavailable') { Invoke-TfiSupervisorFailure $Source $Settings 'Unavailable' }
    else { $Source.Failures=0; $Source.NextAt=[datetime]::UtcNow.AddMilliseconds($Settings.PollMilliseconds) }
}
function Invoke-TfiSupervisorDrain($Store,$Source,$Settings) {
    $state=Get-TfiPersistenceState $Store $Source.Entry.InstanceId
    if ($state.confirmed -gt $state.projected) {
        $projection=Invoke-TfiPersistenceProjection $Store $Source.Entry.InstanceId -Limit $Settings.BatchSize
        $Source.ProjectionMs+=$projection.Milliseconds
        Add-TfiSupervisorSample $Source.Samples.Projection $projection.Milliseconds
    }
}
function Test-TfiSupervisorCredit($Store,[int]$Reserved,[int]$Size) {
    # Mesma estimativa conservadora do store, incluindo créditos ainda não confirmados.
    $capacity=& (Get-Module TFI.Persistence) {
        param($s,$extra)
        $pending=Invoke-TfiSql $s.Connection 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar
        Get-TfiCapacity $s ($pending+$extra)
    } $Store ($Reserved+$Size)
    return (-not $capacity.AdmissionBlocked -and $capacity.PendingObservations -le $Store.MaxBacklog)
}
function Add-TfiSupervisorSample($List,[double]$Value) {
    # Limite explícito; amostras além do limite não são apresentadas como universo completo.
    if ($List.Count -lt 10000) { $List.Add($Value) }
}
function Measure-TfiSupervisorSamples($List,[switch]$IncludeP99) {
    $ordered=@($List | Sort-Object)
    $result=[pscustomobject]@{Count=$ordered.Count;P50=$null;P95=$null;Max=$null;LimitReached=($ordered.Count -eq 10000)}
    if ($ordered.Count -gt 0) {
        $result.P50=$ordered[[int][Math]::Ceiling($ordered.Count*0.5)-1]
        $result.P95=$ordered[[int][Math]::Ceiling($ordered.Count*0.95)-1]
        $result.Max=$ordered[-1]
    }
    if ($IncludeP99) {
        $p99=if ($ordered.Count -ge 100) {$ordered[[int][Math]::Ceiling($ordered.Count*0.99)-1]}
        $result | Add-Member -NotePropertyName P99 -NotePropertyValue $p99
    }
    $result
}
function Get-TfiSupervisorResult($Store,$Settings,$Sources,$Round,$PeakSlots,$PeakCredits,$Elapsed,$Resources) {
    $rows=@(foreach ($source in $Sources) {
        $state=Get-TfiPersistenceState $Store $source.Entry.InstanceId
        $stats=[ordered]@{}
        foreach ($stage in @('Acquisition','Processing','Commit','Projection')) { $stats[$stage]=Measure-TfiSupervisorSamples $source.Samples[$stage] }
        [pscustomobject]@{Instance=$source.Entry.InstanceId;Channel='Teams';State=$source.State;Complete=$source.Completed
            Critical=$state.confirmed;Analytical=$state.projected;Generation=$state.generation;Coverage=$state.coverage;Availability=$state.availability
            Backlog=$state.confirmed-$state.projected;Acquisitions=$source.Acquisitions;Observations=$source.Observations;Failures=$source.FailureTotal
            Timeouts=$source.Timeouts;AcquisitionMs=$source.AcquisitionMs;ProcessingMs=$source.ProcessingMs;CommitMs=$source.CommitMs;ProjectionMs=$source.ProjectionMs
            FirstStartTick=$source.FirstStartTick;FirstEndTick=$source.FirstEndTick;FirstCommitTick=$source.FirstCommitTick
            LastFailure=$source.LastFailure;LateReturns=$source.LateReturns;Quarantines=$source.Quarantines;BlockedRounds=$source.BlockedRounds;Latency=[pscustomobject]$stats}
    })
    $count=[long](($rows | Measure-Object -Property Observations -Sum).Sum)
    $ms=$Elapsed.Elapsed.TotalMilliseconds
    [pscustomobject]@{Mode=$Settings.Mode;Rounds=$Round;PeakSlots=$PeakSlots;PeakCredits=$PeakCredits;ElapsedMs=$ms;Sources=$rows
        Throughput=if ($ms -gt 0) {1000.0*$count/$ms} else {$null};Resources=[pscustomobject]$Resources}
}
function Invoke-TfiSupervisor($Store,$Settings,[int]$MaxPolls,[switch]$Interactive,[scriptblock]$Publish=$null,[ValidateRange(5,600)][int]$ReportSeconds=30) {
    $sources=@(New-TfiSupervisorSessions $Store $Settings)
    $adapter=Join-Path $PSScriptRoot 'adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1'
    $pool=$null; $round=0; $peakSlots=0; $peakCredits=0; $stop=$false
    $elapsed=[Diagnostics.Stopwatch]::StartNew()
    $reportClock=[Diagnostics.Stopwatch]::StartNew(); $reportDue=$true
    $process=[Diagnostics.Process]::GetCurrentProcess(); $cpuStart=$process.TotalProcessorTime.TotalMilliseconds
    $resources=@{CpuMs=0.0;SampledPeakPrivateBytes=0L;SampledPeakWorkingSetBytes=0L;ReportFailures=0;ReportPublications=0;PeakDurableBacklog=0L;ResourceSampleFailures=0}
    try {
        if ($Settings.Mode -ceq 'Concurrent') {
            $pool=[runspacefactory]::CreateRunspacePool(1,[int]$Settings.Workers)
            $pool.Open()
        }
        while (-not $stop) {
            $round++
            # Drenar a fila confirmada por origem, inclusive após falha de aquisição.
            foreach ($source in $sources) {
                try { Invoke-TfiSupervisorDrain $Store $source $Settings }
                catch { if ($source.Failures -lt $Settings.MaxFailures) { Invoke-TfiSupervisorFailure $source $Settings 'ProjectionFailed' } }
            }
            foreach ($source in $sources) {
                $job=$source.Job
                if ($null -eq $job) { continue }
                if (-not $job.Expired -and -not $job.Async.IsCompleted -and $job.Clock.ElapsedMilliseconds -gt $Settings.TimeoutMilliseconds) {
                    $job.Expired=$true; $source.Timeouts++; $source.Quarantines++; $source.Sequence++
                    Invoke-TfiSupervisorFailure $source $Settings 'Quarantined'
                }
                if (-not $job.Async.IsCompleted) { continue }
                try {
                    $out=@($job.PowerShell.EndInvoke($job.Async))
                    if ($job.Expired) { $source.LateReturns++ }
                    if (-not $job.Expired) {
                        if ($job.PowerShell.HadErrors -or $out.Count -ne 1) { throw 'TFI_MULTI_WORKER' }
                        $reply=ConvertFrom-Json -InputObject ([string]$out[0])
                        $duration=1000.0*($reply.FinishedTick-$job.DispatchTick)/[Diagnostics.Stopwatch]::Frequency
                        if ($duration -gt $Settings.TimeoutMilliseconds) {
                            $source.Timeouts++; $source.Sequence++
                            Invoke-TfiSupervisorFailure $source $Settings 'Timeout'
                        } else { Complete-TfiSupervisorAcquisition $Store $source $Settings $job.Request ([string]$out[0]) }
                    }
                } catch { if (-not $job.Expired) { Invoke-TfiSupervisorFailure $source $Settings 'AcquisitionFailed' } }
                finally { $job.PowerShell.Dispose(); $source.Job=$null }
            }
            # Rodízio: uma admissão por origem em cada passagem, sem reposição de slot em quarentena.
            for ($offset=0;$offset -lt $sources.Count;$offset++) {
                $source=$sources[($round-1+$offset)%$sources.Count]
                if ($null -ne $source.Job -or $source.Completed -or $source.Failures -ge $Settings.MaxFailures -or $source.NextAt -gt [datetime]::UtcNow) { continue }
                $state=Get-TfiPersistenceState $Store $source.Entry.InstanceId
                if ($state.confirmed -gt $state.projected) { continue }
                $active=@($sources | Where-Object { $null -ne $_.Job }).Count
                if ($null -ne $pool -and $active -ge $Settings.Workers) { continue }
                $reserved=$active*$Settings.BatchSize
                if (-not (Test-TfiSupervisorCredit $Store $reserved $Settings.BatchSize)) { $source.State='Backpressure'; $source.BlockedRounds++; continue }
                $req=New-TfiSupervisorRequest $source $state $Settings.BatchSize
                $json=ConvertTo-Json -InputObject $req -Depth 8 -Compress
                $source.State='Acquiring'
                try {
                    if ($null -eq $pool) {
                        $watch=[Diagnostics.Stopwatch]::StartNew()
                        $out=& $script:TfiAcquisitionWorker $adapter $json
                        if ($watch.ElapsedMilliseconds -gt $Settings.TimeoutMilliseconds) {
                            $source.Timeouts++; $source.Sequence++
                            Invoke-TfiSupervisorFailure $source $Settings 'Timeout'
                        } else { Complete-TfiSupervisorAcquisition $Store $source $Settings $req $out }
                        $peakSlots=[Math]::Max(1,$peakSlots)
                        $peakCredits=[Math]::Max($peakCredits,$Settings.BatchSize)
                    } else {
                        $ps=[powershell]::Create()
                        try {
                            $ps.RunspacePool=$pool
                            $null=$ps.AddScript($script:TfiAcquisitionWorker.ToString()).AddArgument($adapter).AddArgument($json)
                            $watch=[Diagnostics.Stopwatch]::StartNew()
                            $dispatch=[Diagnostics.Stopwatch]::GetTimestamp()
                            $async=$ps.BeginInvoke()
                            $source.Job=[pscustomobject]@{PowerShell=$ps;Async=$async;Request=$req;Clock=$watch;DispatchTick=$dispatch;Expired=$false}
                            $ps=$null
                            $peakSlots=[Math]::Max($peakSlots,$active+1)
                            $peakCredits=[Math]::Max($peakCredits,$reserved+$Settings.BatchSize)
                        } finally { if ($null -ne $ps) { $ps.Dispose() } }
                    }
                } catch { Invoke-TfiSupervisorFailure $source $Settings 'AcquisitionFailed' }
            }
            try {
                $process.Refresh()
                $resources.CpuMs=$process.TotalProcessorTime.TotalMilliseconds-$cpuStart
                $resources.SampledPeakPrivateBytes=[Math]::Max($resources.SampledPeakPrivateBytes,$process.PrivateMemorySize64)
                $resources.SampledPeakWorkingSetBytes=[Math]::Max($resources.SampledPeakWorkingSetBytes,$process.WorkingSet64)
                $pending=& (Get-Module TFI.Persistence) {
                    param($s)
                    Invoke-TfiSql $s.Connection 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar
                } $Store
                $resources.PeakDurableBacklog=[Math]::Max($resources.PeakDurableBacklog,[long]$pending)
            } catch { $resources.ResourceSampleFailures++ }
            if ($null -ne $Publish -and ($reportDue -or $reportClock.Elapsed.TotalSeconds -ge $ReportSeconds)) {
                try {
                    $snapshot=Get-TfiSupervisorResult $Store $Settings $sources $round $peakSlots $peakCredits $elapsed $resources
                    $null=& $Publish $snapshot
                    $resources.ReportPublications++
                } catch { $resources.ReportFailures++; Write-Host 'TFI_MULTI_REPORT_FAILED: versão anterior preservada.' }
                $reportDue=$false; $reportClock.Restart()
            }
            if ($Interactive -and [Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'S') { $stop=$true }
            if ($MaxPolls -gt 0 -and $round -ge $MaxPolls) { $stop=$true }
            if (@($sources | Where-Object { -not $_.Completed -and $_.Failures -lt $Settings.MaxFailures }).Count -eq 0 -and
                @($sources | Where-Object { $null -ne $_.Job }).Count -eq 0) { $stop=$true }
            if (-not $stop) { Start-Sleep -Milliseconds $Settings.PollMilliseconds }
        }
    } finally {
        # Nenhum resultado pendente é aplicado após a parada; cursor durável permite repetir.
        # Trabalhadores sintéticos são finitos. Não prometer cancelamento de I/O real nem prazo rígido.
        foreach ($source in $sources) {
            if ($null -ne $source.Job) {
                $source.Sequence++
                try { $null=$source.Job.PowerShell.EndInvoke($source.Job.Async) }
                catch { }
                finally { $source.Job.PowerShell.Dispose(); $source.Job=$null; $source.State='StoppedPending' }
            }
            try { Invoke-TfiSupervisorDrain $Store $source $Settings }
            catch { $source.State='ProjectionFailed' }
        }
        if ($null -ne $pool) { $pool.Dispose() }
        try {
            $process.Refresh()
            $resources.CpuMs=$process.TotalProcessorTime.TotalMilliseconds-$cpuStart
            $resources.SampledPeakPrivateBytes=[Math]::Max($resources.SampledPeakPrivateBytes,$process.PrivateMemorySize64)
            $resources.SampledPeakWorkingSetBytes=[Math]::Max($resources.SampledPeakWorkingSetBytes,$process.WorkingSet64)
        } catch { $resources.ResourceSampleFailures++ }
        finally { $process.Dispose() }
    }
    Get-TfiSupervisorResult $Store $Settings $sources $round $peakSlots $peakCredits $elapsed $resources
}
