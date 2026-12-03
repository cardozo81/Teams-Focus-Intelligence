#requires -Version 5.1
[CmdletBinding()]
param([ValidateSet(0,100,250,500)][int]$History=100,[ValidateRange(3,30)][int]$Samples=5)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $PSScriptRoot 'Perf04.Fixtures.ps1')
Import-Perf04Engines
$oracle=Import-Perf04Oracle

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

$fixture=New-Perf04Fixture
$created=New-Perf04Input (New-Perf04Event $fixture 'perf04-seed') $fixture
$createdArgs=$created.Arguments
$seed=& $oracle @createdArgs
if ($seed.State -cne 'Available') { throw 'Semente de atenção indisponível.' }
$state=New-Perf04History $History $seed.Attention
$missing=New-Perf04Input (New-Perf04Event $fixture 'perf04-missing' 2 'Edited') $fixture
$missingArgs=$missing.Arguments
if ($missingArgs.IntegrityRecord.Decision.Decision -cne 'Inconclusive') { throw 'Controle de histórico sem serialização indisponível.' }
$stats=@{Analysis=@();Classification=@();Contracts=@();Empty=@();Full=@();Deserialize=@();Serialize=@();Difference=@();ConSame=@();ConChanged=@()}
$generated='2026-12-02T13:00:00.0000000Z'
$metric=Get-TfiMetricContributions $createdArgs.CanonicalEvent $createdArgs.IntegrityRecord $created.Analysis $createdArgs.Classification $seed.Attention $fixture.Snapshot
if ($metric.Error) { throw 'Fixture de contribuições indisponível.' }
$con=Resolve-TfiConsolidationBatch @($metric) -GeneratedAtUtc $generated
if ($con.Error) { throw 'Estado de consolidação indisponível.' }
for ($i=0;$i -lt $Samples;$i++) {
    $inputData=New-Perf04Input (New-Perf04Event $fixture "perf04-profile-$i") $fixture
    $stats.Analysis+=$inputData.AnalysisMs
    $stats.Classification+=$inputData.ClassificationMs
    $contract=Measure-Perf04Call { TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $seed.Attention }
    if (-not $contract.Value.IsValid) { throw 'Decisão sintética inválida.' }
    $stats.Contracts+=$contract.Ms
    # As duas chamadas têm o mesmo resultado lógico e percorrem o mesmo ramo sem
    # serialização de saída. Alternar a ordem reduz o viés de aquecimento.
    if ($i % 2 -eq 0) {
        $empty=Measure-Perf04Call { & $oracle @missingArgs }
        $full=Measure-Perf04Call { & $oracle @missingArgs -StateJson $state }
    } else {
        $full=Measure-Perf04Call { & $oracle @missingArgs -StateJson $state }
        $empty=Measure-Perf04Call { & $oracle @missingArgs }
    }
    if ($full.Value.State -cne 'Inconclusive' -or $empty.Value.State -cne 'Inconclusive' -or
        -not [string]::Equals($full.Value.NextStateJson,$state,[StringComparison]::Ordinal)) { throw 'Controle de histórico alterou a decisão.' }
    $stats.Empty+=$empty.Ms
    $stats.Full+=$full.Ms
    $stats.Difference+=($full.Ms-$empty.Ms)
    if ($History) {
        $parse=Measure-Perf04Call { ConvertFrom-Json -InputObject $state }
        $serialize=Measure-Perf04Call { ConvertTo-Json -InputObject $parse.Value -Depth 8 -Compress }
        if ($parse.Value.Records.Count -ne $History -or $serialize.Value -cne $state) { throw 'Round-trip do histórico divergente.' }
        $stats.Deserialize+=$parse.Ms
        $stats.Serialize+=$serialize.Ms
    }
    $sameSample=$null; $changedSample=$null
    $same=Resolve-TfiConsolidationBatch -StateJson $con.NextStateJson -GeneratedAtUtc $generated -Telemetry ([ref]$sameSample)
    $generated='2026-12-02T13:00:{0:d2}.0000000Z' -f ($i+1)
    $changed=Resolve-TfiConsolidationBatch -StateJson $con.NextStateJson -GeneratedAtUtc $generated -Telemetry ([ref]$changedSample)
    if ($same.Error -or $changed.Error -or -not $sameSample.Warm -or -not $changedSample.Warm -or
        $sameSample.ValidatedOutputRows -ne 0 -or $changedSample.ValidatedOutputRows -ne $sameSample.ReusedOutputRows -or
        $changed.NextStateJson -cne $same.NextStateJson) { throw 'Controle de consolidação divergente.' }
    $stats.ConSame+=$sameSample.WallMs.OutputValidation
    $stats.ConChanged+=$changedSample.WallMs.OutputValidation
    $bytes=if ($null -eq $state) { 0 } else { [Text.Encoding]::UTF8.GetByteCount($state) }
    Write-Output ('PERFIL histórico={0} amostra={1} bytes={2} cpu_atencao_ms={3} residente_bytes={4} pico_bytes={5} linhas_con={6}' -f $History,($i+1),$bytes,$full.CpuMs,$full.ResidentBytes,$full.PeakBytes,$changedSample.ValidatedOutputRows)
}
foreach ($key in ($stats.Keys | Sort-Object)) { if ($stats[$key].Count) { Write-Perf04Stats $key $stats[$key] } }
Write-Output 'STATUS: PERF04_PERFIL_OK'
