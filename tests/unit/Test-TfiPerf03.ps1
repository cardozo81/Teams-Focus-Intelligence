#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'tests/engineering/Perf02.Corpus.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1')
$pair=Import-PerfEngines
$resolve=$pair.Candidate
$oracle=$pair.Oracle
$passed=0
function Check([string]$Name,[bool]$Value) {
    if (-not $Value) { throw ('FALHA '+$Name) }
    $script:passed++
    Write-Host ('CASO {0} {1}' -f $script:passed,$Name)
}
function Copy-Row($Row) { ConvertFrom-Json (ConvertTo-Json -InputObject $Row -Compress -Depth 16) }
function Compare-Validation([string]$Name,[string]$Contract,[object[]]$Items,[int]$Invalid) {
    $expected=$null
    for ($i=0;$i -lt $Items.Count;$i++) {
        $expected=Test-TfiContract -Contract $Contract -Value $Items[$i]
        if (-not $expected.IsValid) { break }
    }
    $batch=Test-TfiContract -Contract $Contract -MetricRows $Items
    $same=$batch.IsValid -eq $expected.IsValid
    if ($Invalid -ge 0) {
        $same=$same -and -not $expected.IsValid -and $i -eq $Invalid -and $batch.InvalidIndex -eq $Invalid
    } else { $same=$same -and $expected.IsValid -and $null -eq $batch.InvalidIndex }
    $a=ConvertTo-Json -InputObject $expected.Errors -Depth 6 -Compress
    $b=ConvertTo-Json -InputObject $batch.Errors -Depth 6 -Compress
    Check $Name ($same -and [string]::Equals($a,$b,[StringComparison]::Ordinal))
}
$f=Read-PerfFixture 'contracts/v1/examples/synthetic-contracts.json'
$c=$f.MetricContribution
$m=$f.ConsolidatedMetric
Compare-Validation 'Contribuições válidas repetidas' MetricContribution (@($c)*4) -1
Compare-Validation 'Saídas válidas repetidas' ConsolidatedMetric (@($m)*4) -1
$bad=Copy-Row $c
$bad.MetricId=$c.PeriodStartUtc
$bad.SchemaVersion='2.0'
Compare-Validation 'Strings de colunas distintas e diagnósticos completos' MetricContribution @($c,$bad) 1
$bad=Copy-Row $c
$bad.PSObject.Properties.Remove('Method')
$bad | Add-Member NoteProperty CampoExtra 0
Compare-Validation 'Campo faltante e campo extra com mesma contagem' MetricContribution @($c,$bad) 1
$bad=Copy-Row $c
$bad.PeriodEndUtc=$bad.PeriodStartUtc
Compare-Validation 'Invariante temporal por linha' MetricContribution @($c,$bad) 1
$bad=Copy-Row $m
$bad.SourceLineage[0].AdapterVersion=$null
Compare-Validation 'Mudança de objeto aninhado' ConsolidatedMetric @($m,$bad) 1
$bad=Copy-Row $m
$bad.CoverageStatus='Known'; $bad.CoverageRate=$null
Compare-Validation 'Cobertura conhecida sem taxa' ConsolidatedMetric @($m,$bad) 1
$map=[ordered]@{}
foreach ($property in $c.PSObject.Properties) { $map[$property.Name]=$property.Value }
Compare-Validation 'Representação em dicionário usa o percurso escalar' MetricContribution @($map,$c) -1
$bad=Copy-Row $c
$bad.EventRevision=[string]$bad.EventRevision
Compare-Validation 'Texto e número não compartilham prova' MetricContribution @($c,$bad) 1
Check 'Limite explícito da porta em lote' (-not (Test-TfiContract -Contract MetricContribution -MetricRows (@($c)*129)).IsValid)
Check 'Porta em lote restrita a métricas' (-not (Test-TfiContract -Contract SourceEvent -MetricRows @($f.SourceEvent)).IsValid)
$inputs=(New-PerfCorpus 3).Items
$when='2026-12-04T12:00:00Z'
$base=& $resolve -MetricResults @($inputs[0]) -GeneratedAtUtc $when
if ($base.State -cne 'Available') { throw 'Linha de base inválida.' }
$t=$null
$view=& $resolve -StateJson $base.NextStateJson -GeneratedAtUtc $when -Telemetry ([ref]$t)
$reference=& $oracle -StateJson $base.NextStateJson -GeneratedAtUtc $when
Assert-PerfEqual $reference $view
Check 'Reutilização da prova de todas as linhas inalteradas' ($t.Warm -and $t.ReusedOutputRows -eq $view.Metrics.Count -and $view.Metrics.Count -gt 0 -and $t.ValidatedOutputRows -eq 0)
$view.Metrics[0].SourceLineage[0].AdapterId='mutacao'
$view=& $resolve -StateJson $base.NextStateJson -GeneratedAtUtc $when
Assert-PerfEqual $reference $view
Check 'Leitura após mutação de linha devolvida' ($view.Metrics[0].SourceLineage[0].AdapterId -cne 'mutacao')
$newTime='2026-12-04T12:00:01Z'
$view=& $resolve -StateJson $base.NextStateJson -GeneratedAtUtc $newTime -Telemetry ([ref]$t)
$reference=& $oracle -StateJson $base.NextStateJson -GeneratedAtUtc $newTime
Assert-PerfEqual $reference $view
Check 'Troca do instante invalida as provas de saída' ($t.Warm -and $t.ValidatedOutputRows -eq $view.Metrics.Count -and $t.ReusedOutputRows -eq 0)
$next=& $resolve -StateJson $base.NextStateJson -MetricResults @($inputs[1]) -GeneratedAtUtc $newTime -Telemetry ([ref]$t)
$reference=& $oracle -StateJson $base.NextStateJson -MetricResults @($inputs[1]) -GeneratedAtUtc $newTime
Assert-PerfEqual $reference $next
Check 'Alteração de revisão exige validação de saída' ($t.Warm -and $t.ValidatedOutputRows -gt 0 -and $next.AcceptedCount -eq 1)
$argsMap=@{StateJson=$base.NextStateJson;MetricResults=@($inputs[1],$inputs[2]);GeneratedAtUtc=$when;MaxEnvelopes=2}
$failed=& $resolve @argsMap
$reference=& $oracle @argsMap
Assert-PerfEqual $reference $failed
Check 'Lote ultrapassa limite depois de uma admissão válida' ($failed.Error.Code -ceq 'TFI_CON_CAPACITY' -and $null -eq $failed.NextStateJson -and $failed.Metrics.Count -eq 0)
$again=& $resolve -StateJson $base.NextStateJson -MetricResults @($inputs[1]) -MaxEnvelopes 2 -GeneratedAtUtc $newTime -Telemetry ([ref]$t)
Assert-PerfEqual $next $again
Check 'Recuperação do prefixo e nova admissão até o limite' (-not $t.Warm -and $t.RebuiltEnvelopes -eq 1 -and $again.CurrentMessageCount -eq 2)
if ($passed -ne 17) { throw 'Contagem PERF-03 divergente.' }
Write-Output ('STATUS: PERF03_CASOS_OK '+$passed)
