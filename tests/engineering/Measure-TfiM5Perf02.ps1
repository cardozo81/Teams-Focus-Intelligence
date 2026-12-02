#requires -Version 5.1
[CmdletBinding()]
param([switch]$Extended)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $PSScriptRoot 'Perf02.Corpus.ps1')
$engines=Import-PerfEngines
$when='2026-12-04T12:00:00Z'
$perfSamples=[Collections.Generic.List[object]]::new()
$process=[Diagnostics.Process]::GetCurrentProcess()

function Get-Distribution([double[]]$Values) {
    $sorted=[double[]]$Values.Clone()
    [array]::Sort($sorted)
    $n=$sorted.Length
    if ($n -lt 1) { throw 'Amostra vazia.' }
    $p50=$sorted[[int][Math]::Ceiling(0.50*$n)-1]
    $p95=$sorted[[int][Math]::Ceiling(0.95*$n)-1]
    $iqr=$sorted[[int][Math]::Ceiling(0.75*$n)-1]-$sorted[[int][Math]::Ceiling(0.25*$n)-1]
    return [ordered]@{N=$n;P50Ms=$p50;P95Ms=$p95;MaxMs=$sorted[-1];IqrMs=$iqr}
}

function Measure-Engine($Engine,[string]$Name,$Parameters,$Boundary,$Volume,$BatchSize,$Offset) {
    $telemetry=$null
    $process.Refresh()
    $cpu=$process.TotalProcessorTime
    $clock=[Diagnostics.Stopwatch]::StartNew()
    if ($Name -ceq 'Incremental') { $result=& $Engine @Parameters -Telemetry ([ref]$telemetry) }
    else { $result=& $Engine @Parameters }
    $clock.Stop()
    $process.Refresh()
    $cpuMs=($process.TotalProcessorTime-$cpu).TotalMilliseconds
    $bytes=if ($result.State -ceq 'Available') { [Text.Encoding]::UTF8.GetByteCount($result.NextStateJson) }
    $record=[ordered]@{Engine=$Name;Boundary=$Boundary;Volume=$Volume;Batch=$BatchSize;Offset=$Offset
        InputCount=$Parameters.MetricResults.Count;ElapsedMs=$clock.Elapsed.TotalMilliseconds;CpuMs=$cpuMs
        WorkingSetBytes=$process.WorkingSet64;PeakWorkingSetBytes=$process.PeakWorkingSet64;StateBytes=$bytes
        Accepted=$result.AcceptedCount;Replay=$result.ReplayCount;Status=$result.State}
    # Somente escalares técnicos no console. O resultado de domínio fica em memória.
    Write-Host ('AMOSTRA '+(ConvertTo-Json $record -Compress))
    if ($null -ne $telemetry) { Write-Host ('FASES '+(ConvertTo-Json $telemetry -Depth 4 -Compress)) }
    $perfSamples.Add([pscustomobject]$record)
    return [pscustomobject]@{Result=$result;Telemetry=$telemetry}
}

function Compare-Sample($Prior,[object[]]$Items,$Boundary,$Volume,$BatchSize,$Offset,[bool]$Reverse) {
    $parameters=@{StateJson=$Prior;MetricResults=$Items;GeneratedAtUtc=$when}
    $order=if ($Reverse) { @('Incremental','Integral') } else { @('Integral','Incremental') }
    $pair=@{}
    foreach ($name in $order) {
        $engine=if ($name -ceq 'Integral') { $engines.Oracle } else { $engines.Candidate }
        $pair[$name]=Measure-Engine $engine $name $parameters $Boundary $Volume $BatchSize $Offset
    }
    Assert-PerfEqual $pair.Integral.Result $pair.Incremental.Result
    $t=$pair.Incremental.Telemetry
    if ($Boundary -cin @('Ordinaria','Replay') -and (-not $t.Warm -or $t.RebuiltEnvelopes -ne 0)) { throw 'Reconstrução inesperada no caminho quente.' }
    if ($Boundary -ceq 'Recuperacao' -and ($t.Warm -or $t.RebuiltEnvelopes -lt 1)) { throw 'Reconstrução fria esperada.' }
    return $pair.Incremental.Result
}
function Require-Available($Result) {
    if ($Result.State -cne 'Available') { throw ('Falha na comparação: '+$Result.Error.Code) }
}

function Measure-Focused($Corpus) {
    foreach ($size in 1,3,7) {
        $prior=$null
        for ($offset=0;$offset -lt 37;$offset+=$size) {
            $end=[Math]::Min(36,$offset+$size-1)
            $boundary=if ($offset -eq 0) { 'Fria' } else { 'Ordinaria' }
            $r=Compare-Sample $prior $Corpus.Items[$offset..$end] $boundary 37 $size $offset ([bool]($offset%2))
            Require-Available $r
            $prior=$r.NextStateJson
        }
        if ($r.CurrentMessageCount -ne 33 -or $r.DistinctRevisionCount -ne 36) { throw 'População sintética divergente.' }
        $replays=@(foreach ($m in $Corpus.Items) {
            [pscustomobject]@{State='Replay';Contributions=@();StockAction='None';DeliveryId=$m.DeliveryId;PreviousRevision=$null;Error=$null}
        })
        $after=Compare-Sample $prior $replays 'Replay' 37 $size 37 $true
        Require-Available $after
        if ($after.ReplayCount -ne 37 -or $after.AcceptedCount -ne 0 -or $after.NextStateJson -cne $prior) { throw 'Replay divergente.' }
        $rebuilt=Compare-Sample (' '+$prior) @() 'Recuperacao' 37 $size 37 $false
        Require-Available $rebuilt
        if ($rebuilt.NextStateJson -cne $prior) { throw 'Recuperação divergente.' }
    }
}

function Measure-Growth($Corpus) {
    $candidate=$engines.Candidate
    $prior=$null
    $offset=0
    foreach ($volume in 37,100,250,500) {
        # Um prefixo por patamar. A preparação não integra os tempos de comparação.
        $target=$volume-7
        while ($offset -lt $target) {
            $end=[Math]::Min($target-1,$offset+6)
            $argsMap=@{StateJson=$prior;MetricResults=$Corpus.Items[$offset..$end];GeneratedAtUtc=$when}
            $r=& $candidate @argsMap
            if ($r.State -ne 'Available') {
                $oracle=$engines.Oracle
                $reference=& $oracle @argsMap
                Assert-PerfEqual $reference $r
                if ($r.Error.Code -cne 'TFI_CON_CAPACITY') { throw ('Preparação rejeitada: '+$r.Error.Code) }
                $recover=Compare-Sample $prior @() 'Recuperacao' $volume 0 $offset $false
                Require-Available $recover
                if ($recover.NextStateJson -cne $prior) { throw 'Perda do prefixo na capacidade.' }
                Write-Host ('CAPACIDADE último prefixo confirmado={0}; lote recusado={1}; patamar solicitado={2}' -f $offset,$argsMap.MetricResults.Count,$volume)
                return
            }
            $offset=$end+1
            $prior=$r.NextStateJson
            Write-Host ('PREFIXO observações={0}; patamar={1}' -f $offset,$volume)
        }
        foreach ($size in 1,3,7) {
            $end=$offset+$size-1
            foreach ($rep in 1..3) {
                $ready=& $candidate -StateJson $prior -GeneratedAtUtc $when
                Require-Available $ready
                $r=Compare-Sample $prior $Corpus.Items[$offset..$end] 'Ordinaria' $volume $size $offset ([bool]($rep%2))
                if ($r.State -ne 'Available') {
                    if ($r.Error.Code -cne 'TFI_CON_CAPACITY') { throw ('Ensaio rejeitado: '+$r.Error.Code) }
                    $recover=Compare-Sample $prior @() 'Recuperacao' $volume $size $offset $false
                    Require-Available $recover
                    if ($recover.NextStateJson -cne $prior) { throw 'Perda do prefixo na capacidade.' }
                    Write-Host ('CAPACIDADE último prefixo confirmado={0}; lote recusado={1}; patamar solicitado={2}' -f $offset,$size,$volume)
                    return
                }
            }
        }
        $prior=$r.NextStateJson
        $offset=$volume
    }
}

try {
    $count=if ($Extended) {500} else {37}
    $corpus=New-PerfCorpus $count
    Write-Host ('ANALISE_ATENCAO '+(ConvertTo-Json (Get-Distribution $corpus.AnalysisAttentionMs) -Compress))
    if ($Extended) { Measure-Growth $corpus } else { Measure-Focused $corpus }
    foreach ($group in ($perfSamples | Group-Object Engine,Boundary,Volume,Batch,Status)) {
        $rows=$group.Group
        $summary=Get-Distribution ([double[]]@($rows | ForEach-Object ElapsedMs))
        $summary['Grupo']=$group.Name
        $summary['CpuTotalMs']=($rows | Measure-Object CpuMs -Sum).Sum
        $summary['MaiorWorkingSetBytes']=($rows | Measure-Object WorkingSetBytes -Maximum).Maximum
        Write-Host ('DISTRIBUICAO '+(ConvertTo-Json $summary -Compress))
    }
    $stage=if ($Extended) {'ExtendedBenchmark'} else {'Benchmark'}
    Write-Output ('STATUS: PERF02_BENCH_OK '+$stage)
} finally { $process.Dispose() }
