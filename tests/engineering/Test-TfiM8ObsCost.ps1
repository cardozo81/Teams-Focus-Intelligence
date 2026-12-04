#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\Am8-[A-Za-z0-9][A-Za-z0-9_-]{0,59}\z')][string]$Lab)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'src/MonitorTelemetry.ps1')
. (Join-Path $root 'src/ReportingSynthetic.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Reporting/TFI.Reporting.psd1') -ErrorAction Stop

# Somente leitura de um corpus sintético previamente aprovado, sem monitor ativo.
$store=Open-TfiPersistence -Name $Lab -ReadOnly
try {
    $snapshot=Get-TfiSyntheticInsights $store 'demo-01'
    if ($snapshot.State -cne 'Available' -or $snapshot.Origin.Mode -cne 'Synthetic' -or
        $snapshot.Frontier.Critical -ne 37 -or $snapshot.Frontier.Analytical -ne 37 -or
        $snapshot.Frontier.Backlog -ne 0) { throw 'TFI_OBS_COST_CORPUS' }
} finally { Close-TfiPersistence $store }

function Get-Stats([double[]]$Values) {
    if ($Values.Count -lt 1) { throw 'TFI_OBS_COST_EMPTY' }
    $ordered=@($Values | Sort-Object)
    $n=$ordered.Count
    $p95=[int][Math]::Ceiling(.95*$n)-1
    $middle=[int][Math]::Floor($n/2)
    $median=if ($n%2 -eq 0) { ($ordered[$middle-1]+$ordered[$middle])/2.0 } else { $ordered[$middle] }
    [ordered]@{N=$n;MedianMs=[Math]::Round($median,4);P95Ms=[Math]::Round($ordered[$p95],4);MaxMs=[Math]::Round($ordered[-1],4)}
}
function Read-Model([string]$Html) {
    $match=[regex]::Match($Html,'<script type="application/json" id="model">([^<]*)</script>')
    if (-not $match.Success) { throw 'TFI_OBS_COST_MODEL' }
    ConvertFrom-Json -InputObject $match.Groups[1].Value
}

# Medir só o delta de amostragem e criação do envelope. StepMs=0 é fixture de
# benchmark, não medição de mensagens; nenhum resultado é publicado no HTML.
$previous=Get-TfiMonitorResourceSample
$telemetry=$null
$samples=New-Object 'System.Collections.Generic.List[double]'
$validMemory=0
$validCpu=0
for ($i=1;$i -le 130;$i++) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $current=Get-TfiMonitorResourceSample
    $sample=New-TfiMonitorTelemetry -Previous $previous -Current $current -StepMs 0 -Poll $i -StepState Completed
    $previous=$current
    $clock.Stop()
    if ($i -gt 10) {
        $samples.Add($clock.Elapsed.TotalMilliseconds)
        if ($null -ne $sample.WorkingSetMiB -and $sample.WorkingSetMiB -gt 0) { $validMemory++ }
        if ($null -ne $sample.CpuPercent) { $validCpu++;$telemetry=$sample }
    }
}
if ($validMemory -lt 1) { throw 'TFI_OBS_COST_SAMPLE' }
# Contadores de CPU podem ficar indisponíveis em janelas muito curtas.
# Obter uma janela independente, fora da cronometragem, se necessário.
if ($null -eq $telemetry) {
    $previous=Get-TfiMonitorResourceSample
    Start-Sleep -Milliseconds 150
    $current=Get-TfiMonitorResourceSample
    $telemetry=New-TfiMonitorTelemetry -Previous $previous -Current $current -StepMs 0 -Poll 1 -StepState Completed
}
if ($null -eq $telemetry.WorkingSetMiB -or $null -eq $telemetry.CpuPercent) { throw 'TFI_OBS_COST_VALID_SAMPLE' }

# Mesmo snapshot, mesma versão e mesmo refresh: comparar custo de conversão
# com envelope ausente/presente. NÃO é comparação integral do runtime antigo.
$without=$null;$with=$null
$plain=New-Object 'System.Collections.Generic.List[double]'
$instrumented=New-Object 'System.Collections.Generic.List[double]'
$deltas=New-Object 'System.Collections.Generic.List[double]'
for ($i=0;$i -lt 33;$i++) {
    $a=0.0;$b=0.0
    # Alternar AB/BA para reduzir viés de ordem; descartar 3 pares de aquecimento.
    $order=if ($i%2 -eq 0) { @('without','with') } else { @('with','without') }
    foreach ($mode in $order) {
        $clock=[Diagnostics.Stopwatch]::StartNew()
        if ($mode -ceq 'with') {
            $with=ConvertTo-TfiReportHtml $snapshot -RefreshSeconds 15 -MonitorTelemetry $telemetry
            $clock.Stop();$b=$clock.Elapsed.TotalMilliseconds
        } else {
            $without=ConvertTo-TfiReportHtml $snapshot -RefreshSeconds 15
            $clock.Stop();$a=$clock.Elapsed.TotalMilliseconds
        }
    }
    if ($i -ge 3) { $plain.Add($a);$instrumented.Add($b);$deltas.Add($b-$a) }
}
$modelA=Read-Model $without
$modelB=Read-Model $with
if ($null -ne $modelA.MonitorTelemetry -or $null -eq $modelB.MonitorTelemetry -or
    $null -eq $modelB.MonitorTelemetry.CpuPercent -or $modelB.Frontier.Analytical -ne 37) { throw 'TFI_OBS_COST_PORT' }
$modelA.PSObject.Properties.Remove('MonitorTelemetry')
$modelB.PSObject.Properties.Remove('MonitorTelemetry')
if ((ConvertTo-Json -InputObject $modelA -Depth 9 -Compress) -cne (ConvertTo-Json -InputObject $modelB -Depth 9 -Compress)) {
    throw 'TFI_OBS_COST_EQUIVALENCE'
}
$utf8=[Text.UTF8Encoding]::new($false,$true)
$sampleStats=Get-Stats ($samples.ToArray())
$plainStats=Get-Stats ($plain.ToArray())
$withStats=Get-Stats ($instrumented.ToArray())
$deltaStats=Get-Stats ($deltas.ToArray())
$result=[ordered]@{
    Schema='TFI.ObsCost/1.0';Scope='SyntheticReadOnly37';Critical=37;Analytical=37;Backlog=0
    Sampling=$sampleStats;ValidMemorySamples=$validMemory;ValidCpuSamples=$validCpu
    RenderWithout=$plainStats;RenderWith=$withStats;PairedDelta=$deltaStats
    AdditionalHtmlBytes=($utf8.GetByteCount($with)-$utf8.GetByteCount($without))
    ModelEquivalentExceptTelemetry=$true
    # Limites de triagem propostos, não SLA nem gate de desempenho real.
    SamplingReview=($sampleStats.P95Ms -gt 10)
    RenderReview=($deltaStats.MedianMs -gt [Math]::Max(10,0.1*$plainStats.MedianMs))
}
Write-Host ('TFI_OBS_COST_RESULT '+(ConvertTo-Json -InputObject $result -Depth 5 -Compress))
Write-Host 'TFI_OBS_COST_OK; medir custo focal, sem afirmar SLA; sem reprocessamento ou gravacao de relatorio'
