function Get-TfiOperationalHealth($Store,$Settings,$Sources=$null,$Resources=$null,[string]$RunState='StoredSnapshot',
    [string]$AiState='Unknown',$PeakSlots=$null,$PeakCredits=$null) {
    $snapshot=& (Get-Module TFI.Persistence) {
        param($s,$aiEnabled)
        $rows=Invoke-TfiSql $s.Connection @'
SELECT 'Teams' channel, instance, confirmed, projected, generation, availability, coverage FROM channel_instance
UNION ALL SELECT 'Outlook', instance, confirmed, confirmed, generation, availability, 'Unknown' FROM outlook_instance
UNION ALL SELECT 'Calendar', source, confirmed, confirmed, generation, availability, 'Unknown' FROM cal_source
'@ @{} Rows
        $pending=[long](($rows | ForEach-Object {$_.confirmed-$_.projected} | Measure-Object -Sum).Sum)
        $charged=if ($aiEnabled) {
            Invoke-TfiSql $s.Connection 'SELECT coalesce(sum(w.charged),0) FROM ai_work w JOIN database_identity d ON w.run_id=d.database_id' @{} Scalar
        }
        [pscustomobject]@{Rows=$rows;Capacity=(Get-TfiCapacity $s $pending);Charged=$charged}
    } $Store $Settings.Ai.Enabled
    $physical=@(
        @{Name='TeamsMessage';Channel='Teams';Instance=$Settings.TeamsSettings.Sources[0].InstanceId;Enabled=$Settings.TeamsEnabled}
        @{Name='OutlookEmail';Channel='Outlook';Instance=$Settings.Outlook.InstanceId;Enabled=$Settings.Outlook.Enabled}
        foreach ($entry in $Settings.Calendar.Sources) {
            @{Name=$entry.Id;Channel='Calendar';Instance=$entry.Id;Enabled=($Settings.Calendar.Enabled -and $entry.Enabled)}
        }
    )
    $rows=@(foreach ($p in $physical) {
        $stored=$snapshot.Rows | Where-Object { $_.channel -ceq $p.Channel -and $_.instance -ceq $p.Instance }
        $sample=$null
        if ($p.Enabled -and $null -ne $Sources) { $sample=$Sources | Where-Object { $_.Entry.Channel -ceq $p.Channel -and $_.Entry.InstanceId -ceq $p.Instance } }
        $latency=@(if ($null -ne $sample) {
            foreach ($stage in @($sample.Samples.Keys | Sort-Object)) {
                $stats=Measure-TfiSupervisorSamples $sample.Samples[$stage] -IncludeP99
                [pscustomobject]@{Stage=$stage;Count=$stats.Count;LimitReached=$stats.LimitReached
                    P50=$(if ($stats.Count -ge 2) {$stats.P50})
                    P95=$(if ($stats.Count -ge 20) {$stats.P95})
                    P99=$stats.P99}
            }
        })
        [pscustomobject]@{
            Source=$p.Name;State=if (-not $p.Enabled) {'Disabled'} elseif ($null -ne $sample) {$sample.State} else {'Unknown'}
            Availability=if ($null -ne $stored) {$stored.availability} else {'Unknown'}
            Coverage=if ($null -ne $stored) {$stored.coverage} else {'Unknown'}
            Confirmed=$(if ($null -ne $stored) {$stored.confirmed})
            Processed=$(if ($null -ne $stored) {$stored.projected})
            Generation=$(if ($null -ne $stored) {$stored.generation})
            Backlog=$(if ($null -ne $stored) {$stored.confirmed-$stored.projected})
            LastSuccessfulAcquisitionUtc=$(if ($null -ne $sample) {$sample.LastSuccessfulAcquisitionUtc})
            Failures=$(if ($null -ne $sample) {$sample.FailureTotal})
            Retries=$(if ($null -ne $sample) {$sample.Retries})
            Recoveries=$(if ($null -ne $sample) {$sample.Recoveries})
            Timeouts=$(if ($null -ne $sample) {$sample.Timeouts})
            Discarded=$(if ($null -ne $sample) {$sample.LateReturns+$sample.StoppedReturns})
            BlockedRounds=$(if ($null -ne $sample) {$sample.BlockedRounds})
            Latency=$latency
        }
    })
    $budget=if ($null -ne $snapshot.Charged) {
        [pscustomobject]@{Limit=$Settings.Ai.Limits.PerRun;Charged=$snapshot.Charged
            Remaining=[Math]::Max(0,$Settings.Ai.Limits.PerRun-$snapshot.Charged)}
    }
    [pscustomobject]@{Schema='TFI.Operational.Health/1.0';State=$RunState;Mode=$Settings.Mode;Sources=$rows;AiBudget=$budget
        Deterministic='Synthetic';AiState=$AiState;Resources=$Resources;Capacity=$snapshot.Capacity;PeakSlots=$PeakSlots;PeakCredits=$PeakCredits}
}
