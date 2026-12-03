#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateRange(0,512)][int]$History=30,
    [ValidateSet(1,3,7)][int]$BatchSize=1,
    [ValidateRange(20,100)][int]$Samples=20,
    [ValidateSet('Hot','Recovery','Capacity','Equivalence')][string]$Scenario='Hot',
    [switch]$Producer
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $PSScriptRoot 'Perf02.Corpus.ps1')
$count=$History+$Samples*$BatchSize
$utf8=[Text.UTF8Encoding]::new($false,$true)

function Get-Distribution([double[]]$Values) {
    $sorted=[double[]]$Values.Clone()
    [array]::Sort($sorted)
    $n=$sorted.Length
    if (-not $n) { throw 'Sem amostras.' }
    [ordered]@{N=$n;P50Ms=$sorted[[int][Math]::Ceiling(0.50*$n)-1]
        P95Ms=$sorted[[int][Math]::Ceiling(0.95*$n)-1];MaxMs=$sorted[-1]}
}

# Contabilidade do JSON v1 compacto já confirmado. Cada família mede chave,
# dois-pontos e valor escalar; vírgulas, delimitadores e cabeçalho ficam no resíduo.
function Get-StateComposition([string]$Json) {
    $total=$utf8.GetByteCount($Json)
    $parts=[ordered]@{TotalBytes=$total}
    $families=[ordered]@{
        Source='CommunicationChannel|SourceMode|InstanceId|SourceAdapterId|SourceAdapterVersion|ClientSurface'
        Window='PeriodStartUtc|PeriodEndUtc|BusinessTimeZone|TimeBasis'
        Versions='SchemaVersion|PolicyVersion|ConfigurationVersion|ChannelProfileVersion|MetricVersion'
        Identity='EventId|EventRevision|ContributionId'
        Metric='MetricId|Unit|MetricNumerator|MetricDenominator|MetricValue|ValueStatus|Method'
        Envelope='State|StockAction|DeliveryId|PreviousRevision|Error'
    }
    $remaining=$total
    foreach ($entry in $families.GetEnumerator()) {
        $pattern='(?<=[{,])"(?:'+$entry.Value+')":(?:"(?:[^"\\]|\\.)*"|null|true|false|-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)'
        $stripped=[regex]::Replace($Json,$pattern,'')
        $bytes=$total-$utf8.GetByteCount($stripped)
        $parts[$entry.Key]=$bytes
        $remaining-=$bytes
    }
    $parts['StructureBytes']=$remaining
    if ($remaining -lt 0) { throw 'Contabilidade de bytes inconsistente.' }
    return $parts
}

if ($Producer) {
    $corpus=New-PerfCorpus $count
    Write-Output ('ANALISE_ATENCAO '+(ConvertTo-Json (Get-Distribution $corpus.AnalysisAttentionMs) -Compress))
    foreach ($m in $corpus.Items) {
        $envelope=[ordered]@{State=$m.State;Contributions=$m.Contributions;StockAction=$m.StockAction
            DeliveryId=$m.DeliveryId;PreviousRevision=$m.PreviousRevision;Error=$m.Error}
        $json=ConvertTo-Json -InputObject $envelope -Compress -Depth 16
        # Transporte ASCII entre processos PS5.1, sem arquivo temporário ou texto original.
        [Console]::Out.WriteLine(('ENVELOPE '+$m.State+' '+[Convert]::ToBase64String($utf8.GetBytes($json))))
    }
    return
}

$prefix=[Text.StringBuilder]::new()
$null=$prefix.Append('{"StateVersion":"1.0","CatalogVersion":"1.0","Envelopes":[')
$prefixCount=0
$arrivals=[Collections.Generic.List[string]]::new()
$received=0
& (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -NonInteractive -File $PSCommandPath -Producer -History $History -BatchSize $BatchSize -Samples $Samples | ForEach-Object {
    if ($_ -cmatch '^ENVELOPE (Available|Replay|Rejected) ([A-Za-z0-9+/=]+)$') {
        $kind=$Matches[1]
        $json=$utf8.GetString([Convert]::FromBase64String($Matches[2]))
        if ($received -ge $History) { $arrivals.Add($json) }
        elseif ($kind -ceq 'Available') {
            if ($prefixCount) { $null=$prefix.Append(',') }
            $null=$prefix.Append($json)
            $prefixCount++
        }
        $received++
    } elseif ($_ -match '^(CORPUS |ANALISE_ATENCAO )') { Write-Host $_ }
    else { throw 'Resposta inesperada do gerador sintético.' }
}
if ($LASTEXITCODE -ne 0 -or $received -ne $count) { throw 'Corpus incompleto.' }
$null=$prefix.Append(']}')
$prior=$prefix.ToString()
$prefix=$null
$modulePath=Join-Path $root 'src/modules/TFI.Consolidation/TFI.Consolidation.psd1'
Import-Module $modulePath -Scope Local
$epoch=[datetimeoffset]::Parse('2026-12-04T12:00:00Z')
$when='2026-12-04T12:00:00Z'
function Invoke-Measurement($Boundary,$State,[object[]]$Items,$Timestamp,$Offset) {
    $info=$null
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $r=TFI.Consolidation\Resolve-TfiConsolidationBatch -StateJson $State -MetricResults $Items -GeneratedAtUtc $Timestamp -Telemetry ([ref]$info)
    $clock.Stop()
    if ($info.ProcessStatus -cne 'Available') { throw 'Amostra sem medidas de processo.' }
    $log=[ordered]@{Boundary=$Boundary;Offset=$Offset;InputCount=$Items.Count;State=$r.State
        WallMs=$clock.Elapsed.TotalMilliseconds;CpuMs=$info.ProcessCpuMs;WorkingSetBytes=$info.WorkingSetBytes
        PeakWorkingSetBytes=$info.PeakWorkingSetBytes;StateBytes=$info.StateBytes;Warm=$info.Warm
        Rebuilt=$info.RebuiltEnvelopes;ValidatedRows=$info.ValidatedOutputRows;ReusedRows=$info.ReusedOutputRows;Phases=$info.WallMs}
    if ($r.Error) { $log['Code']=$r.Error.Code }
    Write-Host ('AMOSTRA '+(ConvertTo-Json $log -Depth 5 -Compress))
    [pscustomobject]@{Result=$r;Info=$info;WallMs=$clock.Elapsed.TotalMilliseconds}
}
function Assert-Recovered($Last,$Read) {
    if ($Read.Result.State -cne 'Available' -or $Read.Info.Warm -or
        -not [string]::Equals($Last.NextStateJson,$Read.Result.NextStateJson,[StringComparison]::Ordinal)) { throw 'Falha na recuperação do estado confirmado.' }
    foreach ($field in 'CurrentMessageCount','LogicalIdentityCount','DistinctRevisionCount') {
        if ($Last.$field -ne $Read.Result.$field) { throw 'Divergência de população após recuperação.' }
    }
    $before=ConvertTo-Json -InputObject $Last.Metrics -Compress -Depth 16
    $after=ConvertTo-Json -InputObject $Read.Result.Metrics -Compress -Depth 16
    if (-not [string]::Equals($before,$after,[StringComparison]::Ordinal)) { throw 'Divergência nos consolidados recuperados.' }
}
$cold=Invoke-Measurement 'Fria' $prior @() $when $History
if ($cold.Result.State -cne 'Available' -or $cold.Info.Warm -or $cold.Info.RebuiltEnvelopes -ne $prefixCount) { throw 'Prefixo inicial rejeitado ou reconstrução incompleta.' }
$firstBytes=$cold.Info.StateBytes
$latest=$cold.Result
$prior=$latest.NextStateJson
$cold=$null
$times=[Collections.Generic.List[double]]::new()
$admitted=$prefixCount
$capacity=$false
for ($n=0;$n -lt $Samples;$n++) {
    $offset=$History+$n*$BatchSize
    $items=@(for ($i=0;$i -lt $BatchSize;$i++) { ConvertFrom-Json -InputObject $arrivals[$n*$BatchSize+$i] })
    $timestamp=$epoch.AddSeconds($n+1).UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture)
    $sample=Invoke-Measurement 'Quente' $prior $items $timestamp $offset
    if (-not $sample.Info.Warm -or $sample.Info.RebuiltEnvelopes -ne 0) { throw 'Perda de contexto numa chegada ordinária.' }
    if ($sample.Result.State -ne 'Available') {
        if ($Scenario -cne 'Capacity' -or $sample.Result.Error.Code -cne 'TFI_CON_CAPACITY' -or
            $null -ne $sample.Result.NextStateJson -or $sample.Result.AcceptedCount -ne 0 -or $sample.Result.Metrics.Count -ne 0) { throw 'Falha na chegada ordinária.' }
        $read=Invoke-Measurement 'Recuperacao' $prior @() $when $offset
        Assert-Recovered $latest $read
        $again=TFI.Consolidation\Resolve-TfiConsolidationBatch -StateJson $prior -MetricResults $items -GeneratedAtUtc $timestamp
        if ($again.Error.Code -cne 'TFI_CON_CAPACITY' -or $null -ne $again.NextStateJson -or $again.Metrics.Count) { throw 'Retentativa na capacidade divergente.' }
        Write-Host ('CAPACIDADE prefixo={0} admitidos={1} bytes={2} lote={3} recuperação=íntegra' -f $offset,$admitted,$read.Info.StateBytes,$BatchSize)
        $capacity=$true
        break
    }
    if ($Scenario -ceq 'Equivalence' -and $n -eq $Samples-1) {
        # A referência só entra depois da última medição de CPU e memória.
        $pair=Import-PerfEngines
        $ref=$pair.Oracle
        $expected=& $ref -StateJson $prior -MetricResults $items -GeneratedAtUtc $timestamp
        Assert-PerfEqual $expected $sample.Result
        Write-Host 'ORACULO equivalência focal conferida.'
    }
    $times.Add($sample.WallMs)
    $admitted+=$sample.Result.AcceptedCount
    $latest=$sample.Result; $prior=$latest.NextStateJson; $when=$timestamp
}
if ($Scenario -ceq 'Capacity' -and -not $capacity) { throw 'Janela escolhida não alcançou o limite. Conservar esta medição como evidência parcial.' }
if ($Scenario -ceq 'Recovery') {
    Import-Module $modulePath -Force -Scope Local
    $read=Invoke-Measurement 'Recuperacao' $prior @() $when ($History+$Samples*$BatchSize)
    Assert-Recovered $latest $read
}
if ($times.Count) {
    $summary=Get-Distribution $times.ToArray()
    $summary['History']=$History; $summary['Batch']=$BatchSize; $summary['InitialBytes']=$firstBytes
    $summary['FinalBytes']=$utf8.GetByteCount($prior); $summary['FinalEnvelopes']=$admitted
    Write-Host ('DISTRIBUICAO '+(ConvertTo-Json $summary -Compress))
}
Write-Host ('COMPOSICAO '+(ConvertTo-Json (Get-StateComposition $prior) -Compress))
Write-Output ('STATUS: PERF03_MEDICAO_OK '+$Scenario)
