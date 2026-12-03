function Get-TfiBenchmarkStats([double[]]$Values) {
    [array]::Sort($Values)
    [pscustomobject]@{P95=[math]::Round($Values[[int][math]::Ceiling($Values.Count*0.95)-1],2)
        Max=[math]::Round($Values[-1],2);Samples=$Values.Count}
}

function Test-Benchmark {
    $store=OpenLab 'benchmark' 500 512
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        $null=Invoke-LabBatch $session 1
        $template=Sql $store @'
SELECT p.envelope,r.*,o.delivery,o.observed_utc,o.processed_utc,d.attention_json,d.category,d.priority,d.classification_method
FROM projection_work p JOIN observation o USING (instance,seq)
JOIN revision r USING (instance,event,revision)
JOIN derived d USING (instance,event,revision)
'@ Row
        $null=Invoke-TfiPersistenceProjection $store $id
        $sample=(ConvertFrom-Json -InputObject $template.envelope)
        $state=Get-TfiPersistenceState $store $id
        $sourceCursor=$state.cursor
        $lastCommitted=1
        $benchInstance='bench-synthetic'
        # A carga de persistência mantém métricas e cardinalidade de um envelope real
        # e troca apenas as identidades sintéticas sob uma partição reservada ao ensaio.
        $snapshot=ConvertFrom-Json -InputObject $session.SnapshotJson
        $snapshot.SourceIdentity.InstanceId=$benchInstance
        $benchState=Initialize-TfiPersistenceInstance $store $snapshot.SourceIdentity
        $process=[Diagnostics.Process]::GetCurrentProcess()
        $stopwatch=[Diagnostics.Stopwatch]::StartNew()
        foreach ($target in @(100,500,1000)) {
            $critical=[Collections.Generic.List[double]]::new()
            $analytical=[Collections.Generic.List[double]]::new()
            $query=[Collections.Generic.List[double]]::new()
            $endToEnd=[Collections.Generic.List[double]]::new()
            $maxDelay=0.0; $maxBacklog=0
            do {
                $size=[Math]::Min(7,$target-$benchState.confirmed)
                $changes=@(for ($j=1;$j -le $size;$j++) {
                    $number=$benchState.confirmed+$j
                    $eventId="bench-$number"
                    $op=[pscustomobject]@{Rows=@($sample.Rows | ForEach-Object {
                        $row=$_.PSObject.Copy()
                        $row.Id=$_.Id+'-'+$number
                        $row
                    });Previous=$null;Category=$sample.Category;Priority=$sample.Priority;Group=$sample.Group;Method=$sample.Method}
                    $a=ConvertFrom-Json -InputObject $template.attention_json
                    $a.InstanceId=$benchInstance; $a.EventId=$eventId
                    [pscustomobject]@{AddRevision=$true;AddDelivery=$true;Alert=$false;Values=@{
                        event=$eventId;revision=1L;delivery="$eventId-delivery";configuration=$template.configuration
                        fingerprint=$template.fingerprint;kind='Created';conversation=$template.conversation
                        direction=$template.direction;conversation_kind=$template.conversation_kind;group_id=$sample.Group
                        applied=$true;occurred=$template.occurred_utc;observed=$template.observed_utc;processed=$template.processed_utc
                        text_status=$template.text_status;decision='Accepted';reason='NewEvent'
                        attention_json=(ConvertTo-Json -InputObject $a -Compress);analysis_state='Available';analysis_json=$null
                        category=$template.category;priority=$template.priority;method=$template.classification_method;classification_version='1.0'
                        envelope=(ConvertTo-Json -InputObject $op -Depth 8 -Compress)
                    }}
                })
                $save=@{Store=$store;Expected=$benchState;Snapshot=$snapshot;CatalogVersion='1.0';Changes=$changes
                    NextCursor=("bench::"+($benchState.confirmed+$size));SourceState='Available';Coverage='Known'}
                $tick=[Diagnostics.Stopwatch]::StartNew()
                $committed=Save-TfiPersistenceBatch @save
                $critical.Add($tick.Elapsed.TotalMilliseconds)
                $maxBacklog=[Math]::Max($maxBacklog,$committed.Confirmed-$committed.Projected)
                $projected=Invoke-TfiPersistenceProjection $store $benchInstance
                $analytical.Add($projected.Milliseconds)
                $maxDelay=[Math]::Max($maxDelay,$projected.MaxDelayMs)
                $benchState=Get-TfiPersistenceState $store $benchInstance
                $tick.Restart()
                $row=(Get-TfiPersistenceIndicators $store $benchInstance -Metric 'DELIVERY_COUNT' -PageSize 1).Rows[0]
                $query.Add($tick.Elapsed.TotalMilliseconds)
                Check ($row.metric_value -eq $benchState.confirmed) 'benchmark reconcilia entrega'
            } while ($benchState.confirmed -lt $target)

            # O ensaio ponta a ponta mede a composição real na mesma base.
            for ($i=0;$i -lt 3;$i++) {
                $step=Invoke-LabBatch $session 1
                Check ($step.Observations -eq 1) 'benchmark composição 1 observação'
                $projection=Invoke-TfiPersistenceProjection $store $id
                $endToEnd.Add($step.TotalMs+$projection.Milliseconds)
                $lastCommitted++
            }
            $process.Refresh()
            $diagnostic=Get-TfiPersistenceDiagnostics $store
            $stats=[ordered]@{Acumulado=$target;CriticaMs=(Get-TfiBenchmarkStats $critical.ToArray())
                AnaliticaMs=(Get-TfiBenchmarkStats $analytical.ToArray());ConsultaMs=(Get-TfiBenchmarkStats $query.ToArray())
                ComposicaoMs=(Get-TfiBenchmarkStats $endToEnd.ToArray());AtrasoMaxMs=[math]::Round($maxDelay,2)
                BacklogMax=$maxBacklog;BancoBytes=$diagnostic.DatabaseBytes;WalBytes=$diagnostic.WalBytes
                CpuMs=[math]::Round($process.TotalProcessorTime.TotalMilliseconds,2);RamBytes=$process.WorkingSet64
                PicoRamBytes=$process.PeakWorkingSet64;TotalMs=$stopwatch.ElapsedMilliseconds}
            Write-Host ('BENCHMARK '+(ConvertTo-Json -InputObject $stats -Depth 4 -Compress))
            Check ($stats.CriticaMs.P95 -le 250 -and $stats.AnaliticaMs.P95 -le 500 -and
                $stats.AtrasoMaxMs -le 2000 -and $stats.ConsultaMs.P95 -le 500) "alvos focais patamar $target"
        }
        Check ((Get-TfiPersistenceState $store $id).projected -eq $lastCommitted -and
            (Get-TfiPersistenceState $store $id).cursor -cne $sourceCursor) 'fronteira ponta a ponta avança nos patamares'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }
}
