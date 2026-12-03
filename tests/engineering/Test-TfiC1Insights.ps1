#requires -Version 5.1
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'src/PersistentSynthetic.ps1')
. (Join-Path $root 'src/ReportingSynthetic.ps1')
$script:checks=0
$instance='demo-01'
$time='2026-12-02T13:00:00Z'

function Check([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw ('TFI_C1_M6 '+$Label) }
    $script:checks++
}
function Metric($Model,[string]$Code) {
    Measure-TfiInsightMetric -Rows @($Model.Rows | Where-Object Metric -CEQ $Code)
}

$store=Open-TfiPersistence -Name "$Run-c1" -Create
try {
    $terms=(Read-TfiSyntheticFixture 'tests/fixtures/attention/profile.v1.json').Terms
    $session=New-TfiSyntheticPersistenceSession $store -AdditionalTerms $terms
    $empty=Get-TfiSyntheticInsights $store $instance
    Check ($empty.State -ceq 'Empty' -and $empty.Rows.Count -eq 0 -and (Metric $empty 'DELIVERY_COUNT').State -ceq 'Unavailable') 'vazio sem zeros inventados'
    $null=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $time -BatchSize 7
    $partial=Get-TfiSyntheticInsights $store $instance
    Check ($partial.Frontier.Backlog -eq 7 -and $partial.Summary.Observations -eq 0 -and $partial.Rows.Count -eq 0) 'indicadores acompanham só a fronteira analítica'
    $null=Invoke-TfiPersistenceProjection $store $instance
    for ($i=0;$i -lt 30;$i++) {
        $batch=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $time -BatchSize 7 -AcknowledgeSyntheticGap
        $null=Invoke-TfiPersistenceProjection $store $instance
        if ($batch.Complete) { break }
    }
    $model=Get-TfiSyntheticInsights $store $instance 7
    Check ($batch.Complete -and $model.Frontier.Critical -eq 37 -and $model.Frontier.Analytical -eq 37) 'fronteiras reconciliadas'
    Check ($model.Summary.Observations -eq 37 -and $model.Summary.Deliveries -eq 36 -and $model.Summary.Identities -eq 34 -and $model.Summary.Revisions -eq 36) 'unidades da reconciliação'
    Check ((Metric $model 'CURRENT_MESSAGE_COUNT').Value -eq 33 -and (Metric $model 'DELIVERY_COUNT').Value -eq 36 -and (Metric $model 'DELETE_COUNT').Value -eq 1 -and (Metric $model 'EDIT_COUNT').Value -eq 1) 'fluxo, estoque e alterações'
    $ratio=Metric $model 'CURRENT_EXCLUSIVE_GREETING_RATE'
    Check ($ratio.Value -eq (1.0/33) -and $ratio.Numerator -eq 1 -and $ratio.Denominator -eq 33) 'taxa usa numerador e denominador'
    Check ($model.Quality.AcknowledgedGaps -eq 2 -and -not $model.Quality.ComparisonAllowed -and $model.Quality.Ai -ceq 'Disabled') 'lacuna, comparação e IA'
    Check ((Metric $model 'CURRENT_DEMAND_COUNT').State -ceq 'Observed' -and (Metric $model 'CURRENT_DEMAND_COUNT').Value -eq 0) 'zero observado'
    Check (@($model.Rows | Where-Object Status -CEQ 'Unknown').Count -gt 0 -and @($model.Detail | Where-Object Group).Count -gt 0) 'qualidade e grupos conhecidos'
    Check ($model.Rows[0].Day -ceq '2026-12-02' -and $model.DisplayZone -ceq 'America/Sao_Paulo') 'janela civil e apresentação'
    $before=Get-TfiPersistenceState $store $instance
    $again=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $time -BatchSize 7
    $after=Get-TfiPersistenceState $store $instance
    Check ($again.Complete -and $again.Observations -eq 0 -and $before.confirmed -eq $after.confirmed) 'reabertura do fluxo completo não duplica'

    $catalog=Get-TfiMetricCatalog
    $page=Get-TfiPersistenceIndicators $store $instance -PageSize 500 -SnapshotSummary
    $detailPage=Get-TfiPersistenceIndicators $store $instance -PageSize 500 -Detail
    $good=Get-TfiPersistenceDiagnostics $store
    $calls=[pscustomobject]@{Reads=0}
    $restart={
        param($q)
        $calls.Reads++
        $answer=if ($q.Detail) { $detailPage.PSObject.Copy() } else { $page.PSObject.Copy() }
        if ($calls.Reads -eq 2) { $answer.Generation++ }
        $answer
    }.GetNewClosure()
    $diag={ $good }.GetNewClosure()
    $retried=Get-TfiInsightsSnapshot $restart $diag $catalog $instance -PageSize 500
    Check ($retried.State -ceq 'Available' -and $calls.Reads -gt 3) 'mudança de geração força reinício'
    $unstable={
        param($q)
        $answer=$page.PSObject.Copy()
        if ($q.Detail) { $answer.Generation++ }
        $answer
    }.GetNewClosure()
    Check ((Get-TfiInsightsSnapshot $unstable $diag $catalog $instance -Attempts 2).State -ceq 'Unavailable') 'mutação contínua termina indisponível'
    $m=@($model.Rows | Where-Object Metric -CEQ 'CURRENT_EXCLUSIVE_GREETING_RATE')[0]
    $other=$m.PSObject.Copy(); $other.Configuration='unsupported'
    Check ((Measure-TfiInsightMetric @($m,$other)).State -ceq 'Incompatible') 'versões incompatíveis recusadas'
    $other=$m.PSObject.Copy(); $other.Status='NotApplicable'; $other.Numerator=$null; $other.Denominator=$null
    Check ((Measure-TfiInsightMetric @($other)).State -ceq 'NotApplicable') 'denominador nulo não produz percentual'
} finally { Close-TfiPersistence $store }

$store=Open-TfiPersistence -Name "$Run-c1-p2" -Create
try {
    $config=Read-TfiSyntheticFixture 'config/synthetic.example.json'
    $config.ScenarioIds=@('SIM-001')
    $sample=(Read-TfiSyntheticFixture 'tests/fixtures/attention/scenarios.v1.json').Cases | Where-Object Id -CEQ 'M3-A02'
    $source=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={
        param($cursor,$size)
        $response=& $source -Configuration $config -Cursor $cursor -BatchSize $size
        foreach ($event in $response.Events) {
            foreach ($field in @('Text','FormalMention','TextStatus','Direction')) { $event.$field=$sample.$field }
        }
        $response
    }.GetNewClosure()
    $session=New-TfiSyntheticPersistenceSession $store -SourceConfiguration $config -AdditionalTerms $terms -SourceReader $reader
    $null=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $time -BatchSize 1
    $null=Invoke-TfiPersistenceProjection $store $instance
    $m=Get-TfiSyntheticInsights $store $instance 13
    Check ($m.Summary.SimulatedIntents -eq 1 -and (Metric $m 'CURRENT_DEMAND_COUNT').Value -eq 1 -and
        (Metric $m 'CURRENT_PRIORITY_P2_COUNT').Value -eq 1) 'caso complementar P2 e intenção simulada'
} finally { Close-TfiPersistence $store }
Write-Host "M6_OK verificações=$script:checks laboratório=$Run-c1"
