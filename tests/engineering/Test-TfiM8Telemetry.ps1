#requires -Version 5.1
[CmdletBinding()]
param([ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run=[guid]::NewGuid().ToString('N').Substring(0,16))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'src/MonitorTelemetry.ps1')
$count=0
function Check([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw ('TFI_M8_TELEMETRY '+$Label) }
    $script:count++
    Write-Host ('APROVADO: '+$Label)
}
$frequency=[Diagnostics.Stopwatch]::Frequency
$sample1=[pscustomobject]@{Tick=0L;CpuTicks=0L;WorkingSetBytes=64MB;LogicalProcessors=4}
$sample2=[pscustomobject]@{Tick=[long](2*$frequency);CpuTicks=20000000L;WorkingSetBytes=80MB;LogicalProcessors=4}
$first=New-TfiMonitorTelemetry -Previous $null -Current $sample1 -StepMs 7.5 -Poll 1 -StepState Available
Check ($null -eq $first.CpuPercent -and $null -eq $first.CpuWindowMs -and $first.WorkingSetMiB -eq 64 -and $first.StepMs -eq 7.5) 'primeira amostra sem CPU, memória e duração independentes'
$second=New-TfiMonitorTelemetry -Previous $sample1 -Current $sample2 -StepMs 15.5 -Poll 2 -StepState Available
Check ($second.CpuPercent -eq 25 -and $second.CpuWindowMs -eq 2000 -and $second.WorkingSetMiB -eq 80 -and $second.LogicalProcessors -eq 4) '2 s CPU / 2 s parede / 4 lógicos = 25%'
$zero=$sample2.PSObject.Copy();$zero.CpuTicks=0L
$result=New-TfiMonitorTelemetry $sample1 $zero 0 2 Completed
Check ($result.CpuPercent -eq 0 -and $result.CpuWindowMs -eq 2000 -and $result.StepMs -eq 0 -and $result.StepState -ceq 'Completed') 'zero observado não é indisponível'
$regression=$sample2.PSObject.Copy();$regression.CpuTicks=-1L
$invalid=New-TfiMonitorTelemetry $sample1 $regression 1 2 Available
Check ($null -eq $invalid.CpuPercent -and $null -eq $invalid.CpuWindowMs -and $invalid.WorkingSetMiB -eq 80) 'regressão do contador de CPU não afeta memória'
$invalid=New-TfiMonitorTelemetry $sample2 $sample2 1 2 Available
Check ($null -eq $invalid.CpuPercent) 'janela nula não vira zero'
$changed=$sample2.PSObject.Copy();$changed.LogicalProcessors=8
$invalid=New-TfiMonitorTelemetry $sample1 $changed 1 2 Available
Check ($null -eq $invalid.CpuPercent -and $invalid.LogicalProcessors -eq 8) 'mudança de denominador invalida apenas CPU'
$invalid=New-TfiMonitorTelemetry $sample1 $null 4 2 Available
Check ($null -eq $invalid.CpuPercent -and $null -eq $invalid.WorkingSetMiB -and $null -eq $invalid.LogicalProcessors -and $invalid.StepMs -eq 4) 'falha de amostragem preserva duração'
$over=$sample2.PSObject.Copy();$over.CpuTicks=90000000L
$invalid=New-TfiMonitorTelemetry $sample1 $over 1 2 Available
Check ($null -eq $invalid.CpuPercent -and $null -eq $invalid.CpuWindowMs) 'CPU acima de 100% não é truncada nem publicada'

# Teste focal nativo: um laboratório novo, duas rodadas e uma geração avulsa.
function Read-Model([string]$Html) {
    $m=[regex]::Match($Html,'<script type="application/json" id="model">([^<]*)</script>')
    if (-not $m.Success) { throw 'TFI_M8_TELEMETRY_MODEL' }
    ConvertFrom-Json -InputObject $m.Groups[1].Value
}
function Read-Report([string]$Path) {
    Read-Model ([IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true)))
}
$name='m8-obs-'+$Run
$start=Join-Path $root 'Start-TFI.ps1'
Import-Module (Join-Path $root 'src/modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
$initial=& $start -Name $name -MaxPolls 1
$firstModel=Read-Report $initial.ReportPath
Check ($initial.Critical -eq 7 -and $initial.Analytical -eq 7 -and $initial.Backlog -eq 0 -and $initial.ReportState -ceq 'Available') 'fronteira reconciliada com telemetria'
Check ($firstModel.MonitorTelemetry.Poll -eq 1 -and $null -eq $firstModel.MonitorTelemetry.CpuPercent -and
    $firstModel.MonitorTelemetry.StepMs -ge 0 -and $firstModel.MonitorTelemetry.WorkingSetMiB -gt 0) 'primeira amostra nativa publicada'
$next=& $start -Name $name -MaxPolls 2
$nextModel=Read-Report $next.ReportPath
$native=$nextModel.MonitorTelemetry
Check ($next.Critical -eq 21 -and $next.Analytical -eq 21 -and $next.Backlog -eq 0 -and $next.ReportState -ceq 'Available') 'retomada sem duplicação com instrumentação'
Check ($native.Poll -eq 2 -and $native.StepState -ceq 'Available' -and $native.StepMs -ge 0 -and $native.WorkingSetMiB -gt 0 -and
    $null -ne $native.CpuPercent -and $native.CpuPercent -ge 0 -and $native.CpuPercent -le 100 -and $native.CpuWindowMs -gt 0 -and $native.LogicalProcessors -gt 0) 'segunda amostra nativa com janela e denominador CPU'
Check ($native.SampleUtc -cmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{7}Z\z') 'instante canônico da amostra'
. (Join-Path $root 'src/ReportingSynthetic.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Reporting/TFI.Reporting.psd1') -ErrorAction Stop
$store=Open-TfiPersistence -Name $name -ReadOnly
try { $snapshot=Get-TfiSyntheticInsights $store 'demo-01' } finally { Close-TfiPersistence $store }
$bad=$second.PSObject.Copy();$bad | Add-Member -NotePropertyName 'RawText' -NotePropertyValue 'TFI_EXCLUIR_TELEMETRIA'
$html=ConvertTo-TfiReportHtml $snapshot -MonitorTelemetry $bad
$parsed=Read-Model $html
Check ($null -eq $parsed.MonitorTelemetry -and $parsed.Frontier.Analytical -eq 21 -and -not $html.Contains('TFI_EXCLUIR_TELEMETRIA')) 'payload estranho descartado sem invalidar relatório'
$bad=$second.PSObject.Copy();$bad.CpuPercent=[double]::NaN;$bad.WorkingSetMiB=-1.0
$parsed=Read-Model (ConvertTo-TfiReportHtml $snapshot -MonitorTelemetry $bad)
Check ($null -eq $parsed.MonitorTelemetry.CpuPercent -and $null -eq $parsed.MonitorTelemetry.CpuWindowMs -and
    $null -eq $parsed.MonitorTelemetry.WorkingSetMiB -and $parsed.MonitorTelemetry.StepMs -eq 15.5) 'campos numéricos inválidos isolados'
$manual=& (Join-Path $root 'src/New-TfiSyntheticReport.ps1') -Name $name
$manualModel=Read-Report $manual.Path
Check ($manual.State -ceq 'Available' -and $manualModel.Frontier.Analytical -eq 21 -and $null -eq $manualModel.MonitorTelemetry) 'geração avulsa não inventa amostra de monitor'
# Executar somente testes puros adicionados em #10A/B, não as suítes históricas.
$node=Get-Command node.exe -CommandType Application -ErrorAction Stop
& $node.Source (Join-Path $PSScriptRoot 'Test-TfiReportPeriod.js')
if ($LASTEXITCODE -ne 0) { throw 'TFI_M8_TELEMETRY_JS' }
Write-Host "TFI_M8_TELEMETRY_OK casos=$count"
