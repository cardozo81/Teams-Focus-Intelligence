#requires -Version 5.1
# Infraestrutura dos ensaios PERF-02. A geração do corpus fica fora do intervalo do ENG-09.
function Read-PerfFixture([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),[Text.UTF8Encoding]::new($false,$true)))
}

function New-PerfCorpus([int]$Count) {
    foreach ($engine in 'Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention','Metrics','Contracts') {
        Import-Module (Join-Path $root "src/modules/TFI.$engine/TFI.$engine.psd1") -Scope Local
    }
    Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -Scope Local
    $config=Read-PerfFixture 'config/synthetic.example.json'
    $config.Cycles=[int][Math]::Ceiling($Count/37.0)
    $cursor=''
    $ledger=$null
    $attentionState=$null
    $snapshot=$null
    $items=[Collections.Generic.List[object]]::new()
    $latency=[Collections.Generic.List[double]]::new()
    do {
        $batch=Get-TfiSyntheticBatch -Configuration $config -Cursor $cursor -BatchSize 7
        if ($null -ne $batch.Error -or $cursor -ceq $batch.NextCursor) { throw 'Falha na fonte sintética.' }
        $cursor=$batch.NextCursor
        if ($batch.Events.Count -eq 0) { continue }
        if ($null -eq $snapshot) {
            $cap=Read-PerfFixture 'contracts/v1/examples/synthetic-contracts.json'
            $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$cap.SourceCapabilities}
            $port.Capabilities.SupportedFields=$batch.Capabilities.SupportedFields
            $port.Capabilities.Availability='Unknown'
            $port.Capabilities.CoverageStatus='Unknown'
            $general=Read-PerfFixture 'config/dictionaries/personal.general.example.json'
            $general.Terms+=@((Read-PerfFixture 'tests/fixtures/attention/profile.v1.json').Terms)
            $settings=@{
                ApplicationConfiguration=(Read-PerfFixture 'config/application.example.json')
                ChannelProfile=(Read-PerfFixture 'config/channel-profiles/teams.synthetic.json')
                ProductDefaults=(Read-PerfFixture 'config/dictionaries/product.default.json')
                ChannelDefaults=(Read-PerfFixture 'config/dictionaries/teams.default.json')
                UserGeneral=$general;UserChannel=(Read-PerfFixture 'config/dictionaries/personal.teams.example.json')
                SourcePort=$port;AsOfUtc='2026-12-02T12:00:00Z'
            }
            $resolved=Resolve-TfiConfiguration @settings
            if ($resolved.Error) { throw ('Configuração sintética: '+$resolved.Error.Code) }
            $snapshot=$resolved.SnapshotJson
        }
        $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $snapshot -ProcessedAtUtc '2026-12-02T13:00:00Z'
        if ($norm.Error) { throw ('Normalização: '+$norm.Error.Code) }
        $int=Resolve-TfiIntegrityBatch -CanonicalEvents $norm.Events -StateJson $ledger
        if ($int.Error) { throw ('Integridade: '+$int.Error.Code) }
        for ($i=0;$i -lt $norm.Events.Count -and $items.Count -lt $Count;$i++) {
            $e=$norm.Events[$i]; $record=$int.Decisions[$i]
            $watch=[Diagnostics.Stopwatch]::StartNew()
            $a=Get-TfiMessageAnalysis -CanonicalEvent $e -IntegrityRecord $record -SnapshotJson $snapshot
            if ($a.Error) { throw ('Análise: '+$a.Error.Code) }
            $classification=$null
            if ($a.State -ceq 'Available') {
                $c=Get-TfiMessageClassification -MessageAnalysis $a.Analysis -CanonicalEvent $e -SnapshotJson $snapshot
                if ($c.Error) { throw ('Classificação: '+$c.Error.Code) }
                $classification=$c.Classification
            }
            $context=[pscustomobject]@{FocusState='Inactive';EpisodeId=$null}
            $decision=Get-TfiAttentionDecision $e $record $classification $snapshot $context $attentionState
            if ($decision.Error) { throw ('Atenção: '+$decision.Error.Code) }
            $latency.Add($watch.Elapsed.TotalMilliseconds)
            $m=Get-TfiMetricContributions $e $record $a.Analysis $classification $decision.Attention $snapshot
            if ($m.Error) { throw ('Contribuição: '+$m.Error.Code) }
            $items.Add($m)
            $attentionState=$decision.NextStateJson
        }
        $ledger=$int.NextStateJson
        Write-Host ('CORPUS observações={0}/{1}' -f $items.Count,$Count)
    } while ($items.Count -lt $Count -and -not $batch.IsComplete)
    if ($items.Count -ne $Count) { throw 'Corpus incompleto.' }
    return [pscustomobject]@{Items=$items.ToArray();AnalysisAttentionMs=$latency.ToArray()}
}

function Assert-PerfEqual($Expected,$Actual) {
    if (-not [string]::Equals($Expected.NextStateJson,$Actual.NextStateJson,[StringComparison]::Ordinal)) { throw 'Divergência nos bytes UTF-8 do estado v1.' }
    foreach ($field in 'State','AcceptedCount','ReplayCount','RejectedCount','CurrentMessageCount','LogicalIdentityCount','DistinctRevisionCount') {
        if ($Expected.$field -cne $Actual.$field) { throw ('Divergência em '+$field) }
    }
    foreach ($field in 'Metrics','Error') {
        $left=ConvertTo-Json -InputObject $Expected.$field -Depth 16 -Compress
        $right=ConvertTo-Json -InputObject $Actual.$field -Depth 16 -Compress
        if (-not [string]::Equals($left,$right,[StringComparison]::Ordinal)) { throw ('Divergência em '+$field) }
    }
}

function Import-PerfEngines {
    $dir=Join-Path $root 'src/modules/TFI.Consolidation'
    $path=Join-Path $dir 'TFI.Consolidation.Perf01.psm1'
    $blob=& git.exe hash-object --no-filters -- $path
    if ($LASTEXITCODE -ne 0 -or $blob -cne '25777133a7de561a9ef798e8b7c5e208bd86df86') { throw 'Oráculo PERF-01 divergente.' }
    # Comandos vinculados aos módulos selecionados, inclusive quando os nomes exportados coincidem.
    $refModule=Import-Module $path -PassThru -Scope Local
    $subject=Import-Module (Join-Path $dir 'TFI.Consolidation.psd1') -PassThru -Scope Local
    return [pscustomobject]@{Oracle=$refModule.ExportedCommands['Resolve-TfiConsolidationBatch']
        Candidate=$subject.ExportedCommands['Resolve-TfiConsolidationBatch']}
}
