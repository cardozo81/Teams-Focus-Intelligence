#requires -Version 5.1
# Fixtures próprias determinísticas, sem gravar dados. O chamador define a raiz Git revisada.
function Read-Perf04Fixture([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),[Text.UTF8Encoding]::new($false,$true)))
}

function Import-Perf04Engines {
    foreach ($name in 'Contracts','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Metrics','Consolidation','Attention') {
        Import-Module (Join-Path $root "src/modules/TFI.$name/TFI.$name.psd1") -ErrorAction Stop
    }
}

function New-Perf04Fixture([string]$Instance='demo-01',[bool]$Alternate=$false) {
    $fixtures=Read-Perf04Fixture 'contracts/v1/examples/synthetic-contracts.json'
    $cap=$fixtures.SourceCapabilities
    $cap.InstanceId=$Instance
    $cap.SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
    $cap.CoverageStatus='Known'
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=(ConvertFrom-Json -InputObject (ConvertTo-Json $cap -Depth 8))}
    $port.Capabilities.Availability='Unknown'
    $port.Capabilities.CoverageStatus='Unknown'
    $general=Read-Perf04Fixture 'config/dictionaries/personal.general.example.json'
    $general.Terms+=@((Read-Perf04Fixture 'tests/fixtures/attention/profile.v1.json').Terms)
    if ($Alternate) { $general.Version='perf04-alternate'; $general.PriorityThreshold=0.65 }
    $configuration=@{
        ApplicationConfiguration=(Read-Perf04Fixture 'config/application.example.json')
        ChannelProfile=(Read-Perf04Fixture 'config/channel-profiles/teams.synthetic.json')
        ProductDefaults=(Read-Perf04Fixture 'config/dictionaries/product.default.json')
        ChannelDefaults=(Read-Perf04Fixture 'config/dictionaries/teams.default.json')
        UserGeneral=$general;UserChannel=(Read-Perf04Fixture 'config/dictionaries/personal.teams.example.json')
        SourcePort=$port;AsOfUtc='2026-12-02T12:00:00Z'
    }
    $resolved=Resolve-TfiConfiguration @configuration
    if ($resolved.Error) { throw ('Configuração sintética: '+$resolved.Error.Code) }
    $fixtures.SourceEvent.InstanceId=$Instance
    return [pscustomobject]@{Source=$fixtures.SourceEvent;Capabilities=$cap;Snapshot=$resolved.SnapshotJson}
}

function New-Perf04Event($Fixture,[string]$Id,[int]$Revision=1,[string]$Kind='Created',[string]$Text='Por gentileza, favor verificar o exemplo',[string]$Delivery='') {
    $event=$Fixture.Source.PSObject.Copy()
    $event.EventId=$Id
    $event.EventRevision=$Revision
    $event.EventKind=$Kind
    $event.DeliveryId=if ($Delivery) { $Delivery } else { "delivery-$Id-$Revision" }
    $event.Text=$Text
    if ($Kind -ceq 'Deleted') { $event.Text=$null; $event.TextStatus='Unavailable' }
    $batch=ConvertTo-TfiCanonicalBatch -SourceEvents @($event) -SourceCapabilities $Fixture.Capabilities -SnapshotJson $Fixture.Snapshot -ProcessedAtUtc '2026-12-02T13:00:00Z'
    if ($batch.Error) { throw ('Normalização sintética: '+$batch.Error.Code) }
    return $batch.Events[0]
}

function New-Perf04Input($Event,$Fixture,$Ledger=$null,[string]$Episode='') {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $int=Resolve-TfiIntegrityBatch -CanonicalEvents @($Event) -StateJson $Ledger
    if ($int.Error) { throw ('Integridade sintética: '+$int.Error.Code) }
    $integrityMs=$clock.Elapsed.TotalMilliseconds
    $clock.Restart()
    $analysis=Get-TfiMessageAnalysis $Event $int.Decisions[0] $Fixture.Snapshot
    $analysisMs=$clock.Elapsed.TotalMilliseconds
    if ($analysis.Error) { throw ('Análise sintética: '+$analysis.Error.Code) }
    $classification=$null
    $classificationMs=0.0
    if ($analysis.State -ceq 'Available') {
        $clock.Restart()
        $classified=Get-TfiMessageClassification $analysis.Analysis $Event $Fixture.Snapshot
        $classificationMs=$clock.Elapsed.TotalMilliseconds
        if ($classified.Error) { throw ('Classificação sintética: '+$classified.Error.Code) }
        $classification=$classified.Classification
    }
    $context=[pscustomobject]@{FocusState='Inactive';EpisodeId=$null}
    if ($Episode) { $context.EpisodeId=$Episode }
    return [pscustomobject]@{Arguments=@{CanonicalEvent=$Event;IntegrityRecord=$int.Decisions[0];Classification=$classification;SnapshotJson=$Fixture.Snapshot;Context=$context}
        Ledger=$int.NextStateJson;IntegrityMs=$integrityMs;Analysis=$analysis.Analysis;AnalysisMs=$analysisMs;ClassificationMs=$classificationMs}
}

function Import-Perf04Oracle {
    $path=Join-Path $root 'src/modules/TFI.Attention/TFI.Attention.Perf03.psm1'
    $blob=& git.exe hash-object --no-filters -- $path
    if ($LASTEXITCODE -ne 0 -or $blob -cne '8ea18c2d9c4ae38ff77fc0283e4e85b20131adca') { throw 'Oráculo de atenção PERF-03 divergente.' }
    $module=Import-Module $path -PassThru -Scope Local -ErrorAction Stop
    return $module.ExportedCommands['Get-TfiAttentionDecision']
}

function New-Perf04History([int]$Count,$Seed) {
    if ($Count -eq 0) { return $null }
    $records=[Collections.Generic.List[object]]::new()
    for ($i=1;$i -le $Count;$i++) {
        $row=$Seed.PSObject.Copy()
        $row.EventId='perf04-historical-{0:d4}' -f $i
        $records.Add($row)
    }
    # As linhas clonam uma decisão do oráculo, variando somente identidades sintéticas únicas.
    # O oráculo valida o prefixo completo durante a comparação.
    return (ConvertTo-Json -InputObject ([ordered]@{StateVersion='1.0';Records=$records.ToArray()}) -Depth 8 -Compress)
}

function Assert-Perf04Equal($Expected,$Actual) {
    if (-not [string]::Equals($Expected.NextStateJson,$Actual.NextStateJson,[StringComparison]::Ordinal)) { throw 'Estado de atenção v1 divergente.' }
    foreach ($field in 'State','Attention','Error') {
        $left=ConvertTo-Json -InputObject $Expected.$field -Depth 8 -Compress
        $right=ConvertTo-Json -InputObject $Actual.$field -Depth 8 -Compress
        if (-not [string]::Equals($left,$right,[StringComparison]::Ordinal)) { throw ('Atenção divergente em '+$field) }
    }
}


function Measure-Perf04Call([scriptblock]$Call) {
    $process=[Diagnostics.Process]::GetCurrentProcess()
    try {
        $cpu=$process.TotalProcessorTime
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $value=& $Call
        $ms=$watch.Elapsed.TotalMilliseconds
        $process.Refresh()
        return [pscustomobject]@{Value=$value;Ms=$ms;CpuMs=($process.TotalProcessorTime-$cpu).TotalMilliseconds
            ResidentBytes=$process.WorkingSet64;PeakBytes=$process.PeakWorkingSet64}
    } finally { $process.Dispose() }
}

function Write-Perf04Stats([string]$Engine,[double[]]$Times) {
    $ordered=@($Times | Sort-Object)
    $p50=$ordered[[int][Math]::Ceiling($ordered.Count*0.50)-1]
    $p95=$ordered[[int][Math]::Ceiling($ordered.Count*0.95)-1]
    Write-Output ([string]::Format([Globalization.CultureInfo]::InvariantCulture,
        'TEMPO componente={0} N={1} P50_ms={2:F3} P95_ms={3:F3} max_ms={4:F3}', $Engine,$ordered.Count,$p50,$p95,$ordered[-1]))
}
