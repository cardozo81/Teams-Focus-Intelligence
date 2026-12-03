#requires -Version 5.1
# Somente dot-source pelo executor, após verificações de identidade e ACL.
if ($Stage -cne 'Lifecycle' -or $LifecycleId -cnotmatch '^[0-9a-f]{32}$') { throw 'Contexto de ciclo inválido.' }
$second=New-PersistInput lab-cycle 2 d2 event2 1 -Greeting 1 -Alert 1
$third=New-PersistInput lab-cycle 3 d3 event3 1 -Greeting 0
$first=New-PersistInput lab-cycle 1 d1 event1 1 -Greeting 0
function Assert-CycleState([long]$Confirmed,[long]$Projected,[long]$Count,[long]$Greetings,[long]$Alerts) {
    Check 'ciclo: cursor crítico' ((Scalar "SELECT confirmed_seq FROM channel_cursor WHERE instance='lab-cycle'") -eq $Confirmed)
    Check 'ciclo: cursor analítico' ((Scalar "SELECT projected_seq FROM projection_cursor WHERE instance='lab-cycle'") -eq $Projected)
    Check 'ciclo: entregas/revisões/cabeças/trabalho' ((Scalar 'SELECT count(*) FROM delivery') -eq $Confirmed -and (Scalar 'SELECT count(*) FROM event_revision') -eq $Confirmed -and (Scalar 'SELECT count(*) FROM event_head') -eq $Confirmed -and (Scalar 'SELECT count(*) FROM logical_event') -eq $Confirmed -and (Scalar 'SELECT count(*) FROM projection_work') -eq $Confirmed)
    Check 'ciclo: estoque, saudação, outbox' ((Scalar 'SELECT count(*) FROM metric_contribution') -eq $Count -and (Scalar 'SELECT sum(current_count) FROM consolidated_metric') -eq $Count -and (Scalar 'SELECT sum(greetings) FROM consolidated_metric') -eq $Greetings -and (Scalar 'SELECT count(*) FROM attention_outbox') -eq $Alerts)
    Check-Reconciliation
    Verify-Db
}
if ($LifecycleAction -ceq 'Seed') {
    $c=Open-PersistLab $db -Initialize -Journal WAL
    Add-PersistInstance $c lab-cycle
    Check 'ciclo: chegada inicial' ((Add-PersistArrival $c $first) -ceq 'Accepted')
    Drain lab-cycle
    Assert-CycleState 1 1 1 0 0
} else {
    $c=Open-PersistLab $db
    Check 'ciclo: journal WAL preservado' ((Scalar 'PRAGMA journal_mode') -ieq 'WAL')
    switch -CaseSensitive ($LifecycleAction) {
        'CrashCritical' {
            Assert-CycleState 1 1 1 0 0
            # Transação sintética sem commit: simula escrita parcial, não altera motor homologado.
            $tx=$c.BeginTransaction()
            Invoke-PersistSql $c $tx 'INSERT INTO logical_event VALUES(@i,@e)' $second
            Invoke-PersistSql $c $tx 'INSERT INTO event_revision VALUES(@i,@e,@r,@a,@g,@cfg,@day,@vs,@gr,@al)' $second
            Invoke-PersistSql $c $tx 'INSERT INTO event_head VALUES(@i,@e,@r,0)' $second
            Invoke-PersistSql $c $tx "INSERT INTO attention_outbox VALUES(@i,@e,@r,'SimulatedPending')" $second
            Invoke-PersistSql $c $tx 'INSERT INTO delivery VALUES(@i,@d,@e,@r,@hash,@a,@g,@cfg,@day)' $second
            Invoke-PersistSql $c $tx 'INSERT INTO projection_work VALUES(@i,@seq,@d,1)' $second
            Invoke-PersistSql $c $tx 'UPDATE channel_cursor SET confirmed_seq=@seq WHERE instance=@i' $second
            Check 'ciclo: escrita crítica não confirmada visível na conexão' ((Invoke-PersistSql $c $tx 'SELECT count(*) FROM delivery' @{} Scalar) -eq 2)
            [Console]::WriteLine('TFI_CRASH_ARMED=Critical')
            [Console]::Out.Flush()
            # Somente este processo filho, sem finally/Dispose; nenhum outro processo é encerrado.
            [Environment]::Exit(91)
        }
        'RecoverCritical' {
            Assert-CycleState 1 1 1 0 0
            Check 'ciclo: reentrega após saída abrupta' ((Add-PersistArrival $c $second) -ceq 'Accepted')
            Check 'ciclo: replay após commit' ((Add-PersistArrival $c $second) -ceq 'Replay')
            Assert-CycleState 2 1 1 0 1
        }
        'CrashProjection' {
            Assert-CycleState 2 1 1 0 1
            $tx=$c.BeginTransaction()
            Invoke-PersistSql $c $tx 'INSERT INTO metric_contribution SELECT instance,event_id,revision,group_id,config_version,period_utc,value_status,greeting,alert FROM event_revision WHERE instance=@i AND event_id=@e AND revision=@r' $second
            Invoke-PersistSql $c $tx 'UPDATE consolidated_metric SET deliveries=deliveries+1,current_count=current_count+1,observed=observed+1,greetings=greetings+1,alerts=alerts+1 WHERE instance=@i AND group_id=@g AND config_version=@cfg AND period_utc=@day' $second
            Invoke-PersistSql $c $tx 'UPDATE projection_cursor SET projected_seq=@seq WHERE instance=@i' $second
            Check 'ciclo: escrita analítica não confirmada visível' ((Invoke-PersistSql $c $tx 'SELECT sum(current_count) FROM consolidated_metric' @{} Scalar) -eq 2)
            [Console]::WriteLine('TFI_CRASH_ARMED=Projection')
            [Console]::Out.Flush()
            [Environment]::Exit(92)
        }
        'RecoverProjection' {
            Assert-CycleState 2 1 1 0 1
            Check 'ciclo: projeção retomada' (Invoke-PersistProjection $c lab-cycle)
            Check 'ciclo: nenhuma reaplicação' (-not (Invoke-PersistProjection $c lab-cycle))
            Assert-CycleState 2 2 2 1 1
            $backup=Join-Path $lab 'handoff.sqlite'
            if (Test-Path -LiteralPath $backup) { throw 'Backup de ciclo já existe.' }
            Invoke-PersistSql $c $null 'VACUUM INTO @file' @{file=$backup}
            $b=Open-PersistLab $backup
            try {
                Check 'ciclo: backup pré-troca íntegro' ((Invoke-PersistSql $b $null 'PRAGMA integrity_check' @{} Scalar) -ceq 'ok' -and (Invoke-PersistSql $b $null 'SELECT count(*) FROM delivery' @{} Scalar) -eq 2 -and (Invoke-PersistSql $b $null 'SELECT sum(current_count) FROM consolidated_metric' @{} Scalar) -eq 2 -and (Invoke-PersistSql $b $null 'SELECT projected_seq FROM projection_cursor' @{} Scalar) -eq 2)
            } finally { $b.Dispose() }
        }
        'EmbeddedRoundTrip' {
            Assert-CycleState 2 2 2 1 1
            Check 'ciclo: replay nativo reconhecido no embarcado' ((Add-PersistArrival $c $second) -ceq 'Replay')
            Check 'ciclo: nova chegada no embarcado' ((Add-PersistArrival $c $third) -ceq 'Accepted')
            Drain lab-cycle
            Assert-CycleState 3 3 3 1 1
            $backup=Join-Path $lab 'handoff.sqlite'
            $b=Open-PersistLab $backup
            try {
                Check 'ciclo: backup pré-troca preservado no embarcado' ((Invoke-PersistSql $b $null 'PRAGMA integrity_check' @{} Scalar) -ceq 'ok' -and (Invoke-PersistSql $b $null 'SELECT count(*) FROM delivery' @{} Scalar) -eq 2)
            } finally { $b.Dispose() }
            $returnBackup=Join-Path $lab 'handoff-return.sqlite'
            if (Test-Path -LiteralPath $returnBackup) { throw 'Backup de retorno já existe.' }
            Invoke-PersistSql $c $null 'VACUUM INTO @file' @{file=$returnBackup}
            $b=Open-PersistLab $returnBackup
            try {
                Check 'ciclo: backup embarcado pré-retorno íntegro' ((Invoke-PersistSql $b $null 'PRAGMA integrity_check' @{} Scalar) -ceq 'ok' -and (Invoke-PersistSql $b $null 'SELECT count(*) FROM delivery' @{} Scalar) -eq 3 -and (Invoke-PersistSql $b $null 'SELECT projected_seq FROM projection_cursor' @{} Scalar) -eq 3)
            } finally { $b.Dispose() }
        }
        'NativeVerify' {
            Assert-CycleState 3 3 3 1 1
            Check 'ciclo: replay embarcado reconhecido no nativo' ((Add-PersistArrival $c $third) -ceq 'Replay')
            Check 'ciclo: nenhuma projeção pendente' (-not (Invoke-PersistProjection $c lab-cycle))
            Assert-CycleState 3 3 3 1 1
            $returnBackup=Join-Path $lab 'handoff-return.sqlite'
            $b=Open-PersistLab $returnBackup
            try {
                Check 'ciclo: backup embarcado legível no nativo' ((Invoke-PersistSql $b $null 'PRAGMA integrity_check' @{} Scalar) -ceq 'ok' -and (Invoke-PersistSql $b $null 'SELECT count(*) FROM delivery' @{} Scalar) -eq 3 -and (Invoke-PersistSql $b $null 'SELECT sum(current_count) FROM consolidated_metric' @{} Scalar) -eq 3 -and (Invoke-PersistSql $b $null 'SELECT projected_seq FROM projection_cursor' @{} Scalar) -eq 3)
            } finally { $b.Dispose() }
        }
        default { throw 'Ação de ciclo incompatível.' }
    }
}
