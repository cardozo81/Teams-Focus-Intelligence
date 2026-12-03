#requires -Version 5.1
[CmdletBinding()]
param([ValidateSet('Schema','Vertical','Complement','Recovery','Capacity','Interop','Benchmark')][string]$Stage,
    [ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run,
    [ValidateSet('WindowsNative','Embedded')][string]$Provider='WindowsNative',
    [ValidateSet('NativeWrite','EmbeddedWrite','NativeRead')][string]$Step='NativeWrite')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'src/PersistentSynthetic.ps1')
$time='2026-12-02T13:00:00Z'
$id='demo-01'
$script:checks=0
function Check([bool]$Passed,[string]$Description) {
    if (-not $Passed) { throw ('TFI_GATE_ASSERT '+$Description) }
    $script:checks++
}
function Expect([scriptblock]$Action,[string]$Code) {
    try { $null=& $Action }
    catch {
        Check ($_.Exception.Message -ceq $Code) ("esperado {0}, recebido {1}" -f $Code,$_.Exception.Message)
        return
    }
    throw ('TFI_GATE_NO_FAILURE '+$Code)
}
function Sql($Store,[string]$Text,[string]$Mode='Scalar',[hashtable]$Params=@{}) {
    $value=$Store.Connection.Execute($Text,$Params,$Mode,$null)
    if ($Mode -ceq 'Rows') { return ,$value }
    if ($Mode -cne 'Exec') { return $value }
}
function OpenLab([string]$Suffix,[int]$MaxBacklog=500,[int]$MaxDiskMiB=128) {
    Open-TfiPersistence -Name "$Run-$Suffix" -Create -Provider $Provider -MaxBacklog $MaxBacklog -MaxDiskMiB $MaxDiskMiB
}
function Invoke-LabBatch($Session,[int]$Size=1,[string]$Fault='None',[switch]$Ack) {
    Invoke-TfiPersistentBatch $Session -ProcessedAtUtc $time -BatchSize $Size -Fault $Fault -AcknowledgeSyntheticGap:$Ack
}
function Assert-Integrity($Store) {
    Check ((Sql $Store 'PRAGMA integrity_check') -ceq 'ok') 'integridade SQLite'
    Check ((Sql $Store 'PRAGMA foreign_key_check' Rows).Count -eq 0) 'integridade de referências'
}
function Test-Schema {
    Expect { Open-TfiPersistence -Name '..\externo' -Create } 'TFI_DB_NAME'
    $store=OpenLab 'schema'
    try {
        $diag=Get-TfiPersistenceDiagnostics $store
        Check ($diag.Schema -eq 2 -and $diag.Journal -ceq 'wal' -and $diag.Synchronous -eq 2 -and $diag.ForeignKeys -eq 1) 'schema e PRAGMAs efetivos'
        Check ((Sql $store 'SELECT count(*) FROM schema_migration') -eq 2) 'migrações registradas'
        $types=Sql $store 'SELECT @big AS big,@value AS text,@empty AS nil' Row @{big=[long]9007199254740991;value="açúcar – 'Teste'";empty=$null}
        Check ($types.big -is [long] -and $types.big -eq 9007199254740991 -and $types.text -ceq "açúcar – 'Teste'" -and $null -eq $types.nil) 'Int64 Unicode e NULL'
        Assert-Integrity $store
        Sql $store 'PRAGMA user_version=99' Exec
    } finally { Close-TfiPersistence $store }
    Expect { OpenLab 'schema' } 'TFI_DB_SCHEMA_INCOMPATIBLE'

    # A versão operacional 1 é criada na própria raiz de teste pela mesma migração versionada.
    $module=Get-Module TFI.Persistence
    & $module {
        param($name)
        $dir=Get-TfiDbRoot $name $true
        $path=Join-Path $dir 'tfi.db'
        $db=[Tfi.Persistence.Runtime.NativeConnection]::new($path,$true,$false)
        $tx=$db.BeginTransaction($true)
        try {
            $first=@(Get-TfiMigrations)[0]
            Invoke-TfiSql $db $first.Sql @{} Exec $tx
            Invoke-TfiSql $db 'INSERT INTO schema_migration VALUES(1,@hash,@at)' @{hash=$first.Hash;at=(Get-TfiNow)} Exec $tx
            Invoke-TfiSql $db 'PRAGMA user_version=1' @{} Exec $tx
            Invoke-TfiSql $db "INSERT INTO channel_instance(instance,channel,mode,adapter,adapter_version,surface,initial_cursor,cursor) VALUES('old','Teams','Synthetic','Synthetic','0.1.0','Synthetic','c0','c0')" @{} Exec $tx
            $tx.Commit()
        } finally { $tx.Dispose(); $db.Dispose() }
    } "$Run-migrated"
    $store=OpenLab 'migrated'
    try {
        Check ((Get-TfiPersistenceState $store old).cursor -ceq 'c0') 'migração preserva cursor existente'
        Check ((Get-TfiPersistenceDiagnostics $store).Schema -eq 2) 'migração operacional v1 para v2'
        Assert-Integrity $store
        Sql $store "UPDATE schema_migration SET sha256=printf('%064d',0) WHERE version=2" Exec
    } finally { Close-TfiPersistence $store }
    Expect { OpenLab 'migrated' } 'TFI_DB_SCHEMA_CHECKSUM'

    $store=Open-TfiPersistence -Name "$Run-delete" -Create -Journal DELETE
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        $null=Invoke-LabBatch $session 1
        $null=Invoke-TfiPersistenceProjection $store $id
        $d=Get-TfiPersistenceDiagnostics $store
        Check ($d.Journal -ceq 'delete' -and $d.Synchronous -eq 2 -and $d.ForeignKeys -eq 1 -and $d.WalBytes -eq 0) 'journal DELETE explícito'
        Check ((Get-TfiPersistenceIndicators $store $id -Metric DELIVERY_COUNT).Rows[0].metric_value -eq 1) 'fluxo operacional em DELETE'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }
}

function Read-Indicators($Store,[int]$PageSize=100) {
    $page=$null
    do {
        $report=Get-TfiPersistenceIndicators $Store $id -PageSize $PageSize -PageToken $page
        $report.Rows
        $page=$report.NextPage
    } while ($null -ne $page)
}
function Test-Vertical {
    . (Join-Path $PSScriptRoot 'Perf02.Corpus.ps1')
    $corpus=New-PerfCorpus 37
    Import-Module (Join-Path $root 'src/modules/TFI.Consolidation/TFI.Consolidation.psd1')
    $oracle=Resolve-TfiConsolidationBatch -MetricResults $corpus.Items -GeneratedAtUtc '2026-12-04T12:00:00Z'
    Check ($null -eq $oracle.Error) 'oráculo JSON validado'
    $expected=@{}
    foreach ($m in $oracle.Metrics) {
        $key=@($m.MetricId,$m.PeriodStartUtc,$m.PeriodEndUtc,$m.ConfigurationVersion,$m.MetricVersion) -join '|'
        $expected.Add($key,$m)
    }
    $frozen=@($corpus.Items | ForEach-Object Contributions | ForEach-Object ContributionId | Sort-Object -CaseSensitive)
    $general=(Read-TfiSyntheticFixture 'tests/fixtures/attention/profile.v1.json').Terms
    foreach ($size in 1,3,7) {
        $store=OpenLab "vertical-$size"
        try {
            $session=New-TfiSyntheticPersistenceSession $store -AdditionalTerms $general
            for ($iteration=0;$iteration -lt 80;$iteration++) {
                $received=Invoke-LabBatch $session $size -Ack
                $null=Invoke-TfiPersistenceProjection $store $id
                if ($received.Complete) { break }
            }
            $frontier=Get-TfiPersistenceState $store $id
            Check ($received.Complete -and $frontier.confirmed -eq 37 -and $frontier.projected -eq 37) "37 observações em lote $size"
            $rows=@(Read-Indicators $store 11)
            Check ($rows.Count -eq $expected.Count) "dimensões do catálogo lote $size"
            foreach ($a in $rows) {
                $key=@($a.metric,$a.first_utc,$a.last_utc,$a.configuration,$a.metric_version) -join '|'
                Check ($expected.ContainsKey($key)) ('dimensão '+$a.metric)
                $e=$expected[$key]
                Check ($e.Unit -ceq $a.unit -and $e.TimeBasis -ceq $a.time_basis -and
                    $e.ValueStatus -ceq $a.value_status -and $e.CompletenessStatus -ceq $a.completeness -and
                    $e.MetricValue -ceq $a.metric_value -and $e.MetricNumerator -ceq $a.metric_numerator -and
                    $e.MetricDenominator -ceq $a.metric_denominator -and $e.Revision -eq $a.revision -and
                    $e.ClassificationMethodBreakdown.RulesOnly -eq $a.rules_only -and
                    $e.ClassificationMethodBreakdown.Inconclusive -eq $a.inconclusive) ('indicador '+$a.metric)
            }
            # O hashtable da porta SQL guarda as colunas como chaves.
            $found=@((Sql $store 'SELECT contribution FROM contribution' Rows) | ForEach-Object { $_.contribution } | Sort-Object -CaseSensitive)
            Check (($found -join ',') -ceq ($frozen -join ',')) "identidades de contribuições lote $size"
            Check ((Sql $store 'SELECT count(*) FROM delivery') -eq $oracle.AcceptedCount) "entregas únicas lote $size"
            Check ((Sql $store 'SELECT count(*) FROM revision') -eq $oracle.DistinctRevisionCount) "revisões lote $size"
            Check ((Sql $store 'SELECT count(*) FROM logical_event') -eq $oracle.LogicalIdentityCount) "identidades lógicas lote $size"
            Check ((Sql $store "SELECT count(*) FROM revision r JOIN logical_event e ON e.instance=r.instance AND e.event=r.event AND e.head=r.revision WHERE r.kind='Deleted' AND r.applied=1") -gt 0) "tombstone lote $size"
            Check ((Sql $store "SELECT count(*) FROM cursor_transition WHERE source_state='GapAcknowledged'") -gt 0) "lacunas identificadas lote $size"
            Assert-Integrity $store
            $sample=$rows | Where-Object { $_.metric -cin @('DELIVERY_COUNT','CURRENT_MESSAGE_COUNT','CURRENT_GREETING_COUNT','CURRENT_DEMAND_COUNT','CURRENT_EXCLUSIVE_GREETING_RATE','DELETE_COUNT') }
            Write-Host ('INDICADORES lote='+$size+' '+(ConvertTo-Json -InputObject @($sample | Select-Object metric,metric_value,metric_numerator,metric_denominator,value_status) -Compress))
        } finally { Close-TfiPersistence $store }
    }
}

function Test-Recovery {
    $store=OpenLab 'recovery' 7
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        $initial=Get-TfiPersistenceState $store $id
        Expect { Invoke-LabBatch $session 1 BeforeCommit } 'TFI_DB_CRITICAL_BEFORE_COMMIT'
        Check ((Get-TfiPersistenceState $store $id).cursor -ceq $initial.cursor) 'falha crítica pré-commit conserva cursor'
        Check ((Sql $store 'SELECT count(*) FROM observation') -eq 0) 'falha crítica pré-commit conserva tabelas'
        Expect { Invoke-LabBatch $session 1 AfterCommit } 'TFI_DB_CRITICAL_AFTER_COMMIT'
        Check ((Sql $store 'SELECT count(*) FROM projection_work') -eq 1) 'confirmação crítica durável'
    } finally { Close-TfiPersistence $store }

    $store=OpenLab 'recovery' 7
    try {
        $session=New-TfiSyntheticPersistenceSession $store -InitialCursor 'ignorar-ao-retomar'
        $first=Get-TfiPersistenceState $store $id
        Check ($first.confirmed -eq 1 -and $first.cursor -cne 'ignorar-ao-retomar') 'reabertura preserva fronteira'
        Expect {
            Save-TfiPersistenceBatch -Store $store -Expected $initial -Snapshot $session.Snapshot -CatalogVersion '1.0' -Changes @() -NextCursor 'stale' -SourceState Completed -Coverage Known
        } 'TFI_DB_CURSOR_CHANGED'
        Expect { Invoke-TfiPersistenceProjection $store $id -Fault BeforeCommit } 'TFI_DB_PROJECTION_BEFORE_COMMIT'
        Check ((Sql $store 'SELECT count(*) FROM contribution') -eq 0) 'falha analítica pré-commit conserva saldo'
        Expect { Invoke-TfiPersistenceProjection $store $id -Fault AfterCommit } 'TFI_DB_PROJECTION_AFTER_COMMIT'
        $count=Sql $store 'SELECT count(*) FROM contribution'
        $state=Get-TfiPersistenceState $store $id
        Check ($state.projected -eq 1 -and $count -gt 0) 'confirmação analítica durável'
    } finally { Close-TfiPersistence $store }
    $store=OpenLab 'recovery' 7
    try {
        Check ((Invoke-TfiPersistenceProjection $store $id).Processed -eq 0 -and (Sql $store 'SELECT count(*) FROM contribution') -eq $count) 'dreno repetido idempotente'
        $config=Read-TfiSyntheticFixture 'config/synthetic.example.json'
        $reader=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
        $savedDelivery=Sql $store 'SELECT delivery FROM delivery'
        $conflict={
            param($cursor,$size)
            $batch=& $reader -Configuration $config -Cursor $cursor -BatchSize $size
            $batch.Events[0].DeliveryId=$savedDelivery
            $batch
        }.GetNewClosure()
        $session=New-TfiSyntheticPersistenceSession $store -SourceReader $conflict
        Expect { Invoke-LabBatch $session } 'TFI_PIPELINE_CONFLICT_DeliveryConflict'
        Check ((Get-TfiPersistenceState $store $id).cursor -ceq $first.cursor) 'conflito conserva cursor'
        $session=New-TfiSyntheticPersistenceSession $store
        $null=Invoke-LabBatch $session 7
        Expect { Invoke-LabBatch $session } 'TFI_DB_BACKLOG'
        Check ((Get-TfiPersistenceState $store $id).confirmed -eq 8) 'contrapressão conserva prefixo'
        $null=Invoke-TfiPersistenceProjection $store $id
        $null=Invoke-LabBatch $session 1
        Check ((Get-TfiPersistenceState $store $id).confirmed -eq 9) 'continua após esvaziar backlog'
        $null=Invoke-TfiPersistenceProjection $store $id
        $previous=Get-TfiPersistenceIndicators $store $id -PageSize 1
        $null=Invoke-LabBatch $session 1
        Expect { Get-TfiPersistenceIndicators $store $id -PageSize 1 -PageToken $previous.NextPage } 'TFI_DB_QUERY_STALE_PAGE'
        $readerDb=OpenLab 'recovery'
        $readTx=$readerDb.Connection.BeginTransaction($false)
        try {
            $null=$readerDb.Connection.Execute('SELECT confirmed FROM channel_instance',@{},'Scalar',$readTx)
            $null=Invoke-TfiPersistenceProjection $store $id
            $checkpoint=Get-TfiPersistenceDiagnostics $store -Checkpoint
            Check ($checkpoint.Checkpoint.log -gt $checkpoint.Checkpoint.checkpointed) 'leitor segura frames WAL'
        } finally { $readTx.Dispose(); Close-TfiPersistence $readerDb }
        $checkpoint=Get-TfiPersistenceDiagnostics $store -Checkpoint
        Check ($checkpoint.Checkpoint.log -eq $checkpoint.Checkpoint.checkpointed) 'checkpoint após liberar leitor'
        $lockDb=OpenLab 'recovery'
        $lock=$lockDb.Connection.BeginTransaction($true)
        try { Expect { Invoke-TfiPersistenceProjection $store $id } 'TFI_SQLITE_5' }
        finally { $lock.Dispose(); Close-TfiPersistence $lockDb }
        Sql $store "INSERT INTO telemetry(stage,status,at_utc) VALUES('Test','Finished','2000-01-01T00:00:00.0000000Z'),('Test','Finished','2000-01-01T00:00:00.0000000Z')" Exec
        Check ((Clear-TfiPersistenceTelemetry $store -BeforeUtc '2001-01-01T00:00:00Z' -Limit 1) -eq 1 -and
            (Sql $store 'SELECT count(*) FROM observation') -eq 10) 'retenção limitada a telemetria'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }
}

function Test-Interop {
    $name="$Run-interop"
    if ($Step -ceq 'EmbeddedWrite') {
        $null=Restore-TfiPersistence "$Run-native-copy" "$Run-embedded-restore" -Provider $Provider
    }
    $verified=''
    if ($Step -cne 'NativeWrite') {
        Expect { Open-TfiPersistence -Name $name -Provider $Provider } 'TFI_DB_SWITCH_BACKUP_REQUIRED'
        $verified=if ($Step -ceq 'EmbeddedWrite') {"$Run-native-copy"} else {"$Run-embedded-copy"}
    }
    $store=Open-TfiPersistence -Name $name -Create:($Step -ceq 'NativeWrite') -Provider $Provider -VerifiedBackup $verified
    try {
        switch ($Step) {
            'NativeWrite' {
                $session=New-TfiSyntheticPersistenceSession $store
                $null=Invoke-LabBatch $session 3
                $null=Invoke-TfiPersistenceProjection $store $id
                Check ((Backup-TfiPersistence $store "$Run-native-copy").Integrity -ceq 'Verified') 'snapshot nativo verificado'
            }
            'EmbeddedWrite' {
                Check ((Get-TfiPersistenceState $store $id).confirmed -eq 3) 'Embedded lê estado WindowsNative fechado'
                $restored=Open-TfiPersistence -Name "$Run-embedded-restore" -Provider Embedded
                try { Check ((Get-TfiPersistenceState $restored $id).projected -eq 3) 'backup nativo restaurado no Embedded' }
                finally { Close-TfiPersistence $restored }
                $session=New-TfiSyntheticPersistenceSession $store
                $null=Invoke-LabBatch $session 3
                $null=Invoke-TfiPersistenceProjection $store $id
                Check ((Backup-TfiPersistence $store "$Run-embedded-copy").Integrity -ceq 'Verified') 'snapshot Embedded verificado'
                Expect { Open-TfiPersistence -Name $name -Provider WindowsNative } 'TFI_DB_PROVIDER_FIXED'
            }
            'NativeRead' {
                $null=Restore-TfiPersistence "$Run-embedded-copy" "$Run-native-restore"
                $restored=Open-TfiPersistence -Name "$Run-native-restore"
                try {
                    Check ((Get-TfiPersistenceState $restored $id).projected -eq 6) 'backup Embedded restaurado no WindowsNative'
                    $page=Get-TfiPersistenceIndicators $store $id -PageSize 1
                    Expect { Get-TfiPersistenceIndicators $restored $id -PageSize 1 -PageToken $page.NextPage } 'TFI_DB_QUERY_STALE_PAGE'
                }
                finally { Close-TfiPersistence $restored }
                $report=Get-TfiPersistenceIndicators $store $id -Metric 'DELIVERY_COUNT' -PageSize 1
                Check ($report.Critical -eq 6 -and $report.Analytical -eq 6 -and $report.Rows[0].metric_value -eq 6) 'consulta após volta do provedor'
                $detail=Get-TfiPersistenceIndicators $store $id -Detail -Category 'Inconclusive' -Method 'Inconclusive' -From '2026-12-02T00:00:00Z' -Until '2026-12-03T01:00:00Z'
                Check ($detail.Rows.Count -gt 0 -and @($detail.Rows | Where-Object category -CNE 'Inconclusive').Count -eq 0) 'consulta por categoria e janela'
            }
        }
        Assert-Integrity $store
        $diag=Get-TfiPersistenceDiagnostics $store
        Write-Host ("SQLITE {0} {1} {2}" -f $Step,$diag.Provider,$diag.Version)
    } finally { Close-TfiPersistence $store }
}


function Test-Complement {
    Check (-not ('Tfi.Persistence.Runtime.NativeConnection' -as [type])) 'importação passiva da ponte'
    $store=OpenLab 'complement'
    try {
        $config=Read-TfiSyntheticFixture 'config/synthetic.example.json'
        $config.ScenarioIds=@('SIM-001','SIM-023')
        $profile=(Read-TfiSyntheticFixture 'tests/fixtures/attention/profile.v1.json').Terms
        $case=(Read-TfiSyntheticFixture 'tests/fixtures/attention/scenarios.v1.json').Cases |
            Where-Object Id -CEQ 'M3-A02'
        $adapter=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
        $read={
            param($cursor,$size)
            $batch=& $adapter -Configuration $config -Cursor $cursor -BatchSize $size
            foreach ($event in $batch.Events) {
                if ($event.ObservedAtUtc -ceq '2026-12-02T12:00:02Z') {
                    foreach ($field in @('Text','FormalMention','TextStatus','Direction')) { $event.$field=$case.$field }
                }
            }
            $batch
        }.GetNewClosure()
        $setup=@{Store=$store;SourceConfiguration=$config;AdditionalTerms=$profile
            InitialUtc='2026-12-02T12:00:01Z';SourceReader=$read}
        $session=New-TfiSyntheticPersistenceSession @setup
        $pre=Invoke-LabBatch $session
        $cursor=(Get-TfiPersistenceState $store $id).cursor
        Check ($pre.Observations -eq 0 -and $pre.Confirmed -eq 0 -and $cursor.Length -gt 0) 'fronteira temporal anterior à captação'
        $outage=Invoke-LabBatch $session
        Check ($outage.State -ceq 'Unavailable' -and (Get-TfiPersistenceState $store $id).cursor -ceq $cursor) 'indisponibilidade conserva cursor'
        $gap=Invoke-LabBatch $session -Ack
        Check ($gap.State -ceq 'GapAcknowledged' -and (Get-TfiPersistenceState $store $id).cursor -cne $cursor) 'avanço sintético explícito registra lacuna'
        $committed=Invoke-LabBatch $session
        $null=Invoke-TfiPersistenceProjection $store $id
        Check ($committed.Complete -and $committed.Confirmed -eq 1) 'fonte retomada projeta nova chegada'
        $readout=Get-TfiPersistenceIndicators $store $id -Metric 'CURRENT_DEMAND_COUNT' -Category $case.ExpectedCategory -Priority $case.ExpectedPriority
        Check ($readout.AcknowledgedGaps -eq 1 -and $readout.Rows[0].metric_value -eq 1) 'demanda persistida por categoria e prioridade'
        $alert=Sql $store 'SELECT state FROM simulated_alert'
        $reason=Sql $store 'SELECT attention_json->>''$.ReasonCode'' FROM derived'
        Check ($alert -ceq 'Simulated' -and $reason -ceq $case.ExpectedReason) 'intenção de alerta permaneceu simulada'
        $leak=Sql $store 'SELECT count(*) FROM derived WHERE instr(analysis_json,@raw)>0 OR instr(attention_json,@raw)>0' Scalar @{raw=$case.Text}
        Check ($leak -eq 0) 'derivados excluem o texto da mensagem sintética'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }
}

function Test-Capacity {
    $name="$Run-capacity"
    $store=Open-TfiPersistence -Name $name -Create -MaxDiskMiB 32
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        $null=Invoke-LabBatch $session 1
        $frontier=Get-TfiPersistenceState $store $id
        Sql $store 'CREATE TABLE capacity_fixture(payload BLOB); INSERT INTO capacity_fixture VALUES(zeroblob(8388608));' Exec
        $diag=Get-TfiPersistenceDiagnostics $store
        Check ($diag.Capacity.AdmissionBlocked -and -not $diag.Capacity.RecoveryBlocked -and
            $diag.Capacity.PendingObservations -eq 1 -and $diag.Capacity.ProjectionReserveBytes -eq 256KB) 'pressão com reserva analítica disponível'
        Expect { Invoke-LabBatch $session } 'TFI_DB_DISK_PRESSURE'
        $blocked=Get-TfiPersistenceState $store $id
        Check ($blocked.cursor -ceq $frontier.cursor -and $blocked.generation -eq $frontier.generation -and
            $blocked.confirmed -eq 1 -and $blocked.projected -eq 0 -and
            (Sql $store 'SELECT count(*) FROM projection_work') -eq 1) 'recusa conserva cursor, geração e fila'
        $recovered=Invoke-TfiPersistenceProjection $store $id
        Check ($recovered.Processed -eq 1 -and $recovered.Projected -eq 1 -and $recovered.Backlog -eq 0) 'drenagem usa margem reservada'
        Check ((Clear-TfiPersistenceTelemetry $store -BeforeUtc '2026-12-03T00:00:00Z') -eq 0) 'manutenção recebe a margem de recuperação'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }

    $name="$Run-full"
    $store=Open-TfiPersistence -Name $name -Create -MaxDiskMiB 32
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        $null=Invoke-LabBatch $session 7
        $frontier=Get-TfiPersistenceState $store $id
        # Simula esgotamento real de alocação do SQLite no laboratório, sem preencher o volume.
        $pages=Sql $store 'PRAGMA page_count'
        $null=Sql $store "PRAGMA max_page_count=$pages"
        Expect { Invoke-TfiPersistenceProjection $store $id } 'TFI_SQLITE_13'
        $blocked=Get-TfiPersistenceState $store $id
        Check ($blocked.cursor -ceq $frontier.cursor -and $blocked.confirmed -eq 7 -and $blocked.projected -eq 0 -and
            (Sql $store 'SELECT count(*) FROM projection_work') -eq 7 -and
            (Sql $store 'SELECT count(*) FROM contribution') -eq 0) 'SQLite cheio preserva cursor, fila e acumuladores'
    } finally { Close-TfiPersistence $store }

    $script=Join-Path $root 'src/Invoke-TfiPersistentSynthetic.ps1'
    $exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
    $out=& $exe -NoProfile -NonInteractive -File $script -Name $name -DrainOnly -MaxDiskMiB 96
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_CAPACITY_CLI' }
    $report=ConvertFrom-Json -InputObject ($out -join [Environment]::NewLine)
    Check ($report.Source -ceq 'Drained' -and $report.Critical -eq 7 -and $report.Analytical -eq 7 -and $report.Backlog -eq 0 -and
        $report.Capacity.ConfiguredBytes -eq 96MB -and $report.Capacity.DatabaseLimitBytes -eq 32MB) 'retomada explícita e diagnóstico via CLI'
    $store=Open-TfiPersistence -Name $name -MaxDiskMiB 96
    try {
        $state=Get-TfiPersistenceState $store $id
        Check ($state.cursor -ceq $frontier.cursor -and (Invoke-TfiPersistenceProjection $store $id).Processed -eq 0 -and
            (Sql $store 'SELECT count(*) FROM contribution') -eq (Sql $store 'SELECT count(DISTINCT contribution) FROM contribution')) 'retomada idempotente sem alterar cursor'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }

    $store=Open-TfiPersistence -Name "$Run-default" -Create
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        # Reproduz o tamanho do pico anterior, sem repetir o benchmark de 1.000 mensagens.
        Sql $store 'CREATE TABLE capacity_fixture(payload BLOB); INSERT INTO capacity_fixture VALUES(zeroblob(73150464));' Exec
    } finally { Close-TfiPersistence $store }
    $store=Open-TfiPersistence -Name "$Run-default"
    try {
        $session=New-TfiSyntheticPersistenceSession $store
        $diag=Get-TfiPersistenceDiagnostics $store
        Check ($diag.Capacity.ConfiguredBytes -eq 512MB -and $diag.Capacity.AdmissionLimitBytes -eq 128MB -and
            $diag.Capacity.LogicalDatabaseBytes -ge 73150464 -and -not $diag.Capacity.AdmissionBlocked) 'configuração padrão admite o tamanho do benchmark anterior'
        $null=Invoke-LabBatch $session 1
        $projection=Invoke-TfiPersistenceProjection $store $id
        Check ($projection.Processed -eq 1 -and $projection.Projected -eq 1) 'confirma e projeta uma chegada acima do teto antigo'
        Assert-Integrity $store
    } finally { Close-TfiPersistence $store }
}

switch ($Stage) {
    'Schema' { Test-Schema }
    'Vertical' { Test-Vertical }
    'Complement' { Test-Complement }
    'Recovery' { Test-Recovery }
    'Capacity' { Test-Capacity }
    'Interop' { Test-Interop }
    'Benchmark' { . (Join-Path $PSScriptRoot 'Persist02.Benchmark.ps1'); Test-Benchmark }
}
Write-Host ("CASOS etapa={0} passo={1} aprovados={2}" -f $Stage,$Step,$script:checks)
