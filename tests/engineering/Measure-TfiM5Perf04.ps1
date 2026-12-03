#requires -Version 5.1
[CmdletBinding()]
param([ValidateSet(0,100,250,500)][int]$History=100,[ValidateSet(1,3,7)][int]$BatchSize=1,[ValidateRange(3,30)][int]$Samples=20)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $PSScriptRoot 'Perf04.Fixtures.ps1')
Import-Perf04Engines
$oracle=Import-Perf04Oracle
$engine=(Get-Module -Name TFI.Attention).ExportedCommands['Get-TfiAttentionDecision']
$fixture=New-Perf04Fixture
$seedInput=New-Perf04Input (New-Perf04Event $fixture 'perf04-seed') $fixture
$seedArgs=$seedInput.Arguments
$seed=& $oracle @seedArgs
if ($seed.State -cne 'Available') { throw 'Semente de atenção indisponível.' }
$state=New-Perf04History $History $seed.Attention
$coldInput=New-Perf04Input (New-Perf04Event $fixture 'perf04-cold') $fixture
$coldArgs=$coldInput.Arguments
$expected=Measure-Perf04Call { & $oracle @coldArgs -StateJson $state }
$t=$null
$actual=Measure-Perf04Call { & $engine @coldArgs -StateJson $state -Telemetry ([ref]$t) }
Assert-Perf04Equal $expected.Value $actual.Value
if ($actual.Value.Error -or $t.Warm -or $t.RecordsRebuilt -ne $History) { throw 'Recuperação fria inesperada.' }
Write-Output ("FRIO histórico={0} oraculo_ms={1:F3} candidato_ms={2:F3} cpu_ms={3:F3} bytes={4} reconstruidos={5} contratos={6} residente_bytes={7} pico_bytes={8}" -f
    $History,$expected.Ms,$actual.Ms,$actual.CpuMs,$t.StateBytes,$t.RecordsRebuilt,$t.ContractValidations,$actual.ResidentBytes,$actual.PeakBytes)
Write-Output ('FASES_FRIO '+(ConvertTo-Json -InputObject $t.PhaseMs -Compress))
$state=$actual.Value.NextStateJson
$ledger=$null
$conState=$null
$stats=@{Oracle=@();Candidate=@();CriticalPath=@();BurstCriticalPath=@();Consolidation=@();Integrity=@();Analysis=@();Classification=@();Cpu=@()}
$phases=[ordered]@{}
foreach ($name in $t.PhaseMs.PSObject.Properties.Name) { $phases[$name]=[Collections.Generic.List[double]]::new() }
for ($i=0;$i -lt $Samples;$i++) {
    $batch=[Collections.Generic.List[object]]::new()
    $burstMs=0.0
    for ($j=0;$j -lt $BatchSize;$j++) {
        $inputData=New-Perf04Input (New-Perf04Event $fixture "perf04-arrival-$i-$j") $fixture $ledger
        $argsMap=$inputData.Arguments
        $ledger=$inputData.Ledger
        # Alternar a ordem dentro do par. A equivalência exige exatamente o mesmo estado de entrada.
        $t=$null
        if (($i*$BatchSize+$j) % 2 -eq 0) {
            $expected=Measure-Perf04Call { & $oracle @argsMap -StateJson $state }
            $actual=Measure-Perf04Call { & $engine @argsMap -StateJson $state -Telemetry ([ref]$t) }
        } else {
            $actual=Measure-Perf04Call { & $engine @argsMap -StateJson $state -Telemetry ([ref]$t) }
            $expected=Measure-Perf04Call { & $oracle @argsMap -StateJson $state }
        }
        Assert-Perf04Equal $expected.Value $actual.Value
        if ($actual.Value.Error -or -not $t.Warm -or $t.RecordsRebuilt -ne 0 -or $t.ContractValidations -ne 7 -or
            $t.HistoricalValidationsReused -ne ($History+1+$i*$BatchSize+$j)) { throw 'Trajetória quente inesperada.' }
        if ($History -eq 0) {
            $metric=Get-TfiMetricContributions $argsMap.CanonicalEvent $argsMap.IntegrityRecord $inputData.Analysis $argsMap.Classification $actual.Value.Attention $fixture.Snapshot
            if ($metric.Error) { throw ('Contribuição: '+$metric.Error.Code) }
            $batch.Add($metric)
        }
        $state=$actual.Value.NextStateJson
        $critical=$inputData.IntegrityMs+$inputData.AnalysisMs+$inputData.ClassificationMs+$actual.Ms
        $burstMs+=$critical
        $stats.Oracle+=$expected.Ms
        $stats.Candidate+=$actual.Ms
        $stats.CriticalPath+=$critical
        $stats.Integrity+=$inputData.IntegrityMs
        $stats.Analysis+=$inputData.AnalysisMs
        $stats.Classification+=$inputData.ClassificationMs
        $stats.Cpu+=$actual.CpuMs
        foreach ($name in $phases.Keys) { $phases[$name].Add($t.PhaseMs.$name) }
        Write-Output ("QUENTE histórico={0} amostra={1}.{2} oraculo_ms={3:F3} candidato_ms={4:F3} crítico_ms={5:F3} bytes={6} reconstruidos={7} contratos={8} provas_reutilizadas={9} cpu_ms={10:F3} residente_bytes={11} pico_bytes={12}" -f
            $History,($i+1),($j+1),$expected.Ms,$actual.Ms,$critical,$t.StateBytes,$t.RecordsRebuilt,$t.ContractValidations,$t.HistoricalValidationsReused,$actual.CpuMs,$actual.ResidentBytes,$actual.PeakBytes)
    }
    $stats.BurstCriticalPath+=$burstMs
    if ($History -eq 0) {
        $when=[datetime]::new(2026,12,2,13,0,0,[DateTimeKind]::Utc).AddSeconds($i).ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $conTelemetry=$null
        $measured=Measure-Perf04Call { Resolve-TfiConsolidationBatch -MetricResults $batch.ToArray() -StateJson $conState -GeneratedAtUtc $when -Telemetry ([ref]$conTelemetry) }
        if ($measured.Value.Error -or $measured.Value.AcceptedCount -ne $BatchSize -or
            $measured.Value.CurrentMessageCount -ne (($i+1)*$BatchSize)) { throw 'Contagem consolidada divergente.' }
        $conState=$measured.Value.NextStateJson
        if ($i -ne 0) { $stats.Consolidation+=$measured.Ms }
        Write-Output ("CONSOLIDAÇÃO amostra={0} lote={1} quente={2} ms={3:F3} cpu_ms={4:F3} bytes={5} linhas_validadas={6} validação_saída_ms={7:F3}" -f
            ($i+1),$BatchSize,$conTelemetry.Warm,$measured.Ms,$measured.CpuMs,$conTelemetry.StateBytes,$conTelemetry.ValidatedOutputRows,$conTelemetry.WallMs.OutputValidation)
    }
}
if ($History -eq 0) {
    $replay=Resolve-TfiConsolidationBatch -StateJson $conState -MetricResults $batch.ToArray() -GeneratedAtUtc $when
    if ($replay.Error -or $replay.AcceptedCount -ne 0 -or $replay.ReplayCount -ne $BatchSize -or
        $replay.NextStateJson -cne $conState) { throw 'Replay de contribuições divergente.' }
}
foreach ($key in ($stats.Keys | Sort-Object)) { if ($stats[$key].Count) { Write-Perf04Stats $key $stats[$key] } }
foreach ($key in $phases.Keys) { Write-Perf04Stats ('Atenção.'+$key) $phases[$key].ToArray() }
Write-Output 'STATUS: PERF04_OPERACIONAL_OK'
