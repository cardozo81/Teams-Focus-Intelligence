#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$modules=[ordered]@{
    'TFI.Metrics'='src/modules/TFI.Metrics/TFI.Metrics.psd1'
    'TFI.Attention'='src/modules/TFI.Attention/TFI.Attention.psd1'
    'TFI.Classification'='src/modules/TFI.Classification/TFI.Classification.psd1'
    'TFI.MessageAnalysis'='src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psd1'
    'TFI.Contracts'='src/modules/TFI.Contracts/TFI.Contracts.psd1'
    'TFI.Configuration'='src/modules/TFI.Configuration/TFI.Configuration.psd1'
    'TFI.Normalization'='src/modules/TFI.Normalization/TFI.Normalization.psd1'
    'TFI.Integrity'='src/modules/TFI.Integrity/TFI.Integrity.psd1'
    'TFI.Collection'='src/modules/TFI.Collection/TFI.Collection.psd1'
    'TFI.Source.Synthetic'='src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1'
}
$paths=@($modules.Values | ForEach-Object { $_; $_ -replace '\.psd1$','.psm1' })+@('tests/unit/Test-TfiMetrics.ps1')
foreach ($path in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: '+$path) }
}
Write-Host ('APROVADO: sintaxe — '+$paths.Count+' arquivos.')
if (@(Get-Module -Name ([string[]]@($modules.Keys)) -All).Count -ne 0) { throw 'Execute em sessão limpa.' }
$script:passed=0
function Assert-Case([string]$Name,[bool]$Condition) {
    if (-not $Condition) { Write-Host ('REPROVADO: '+$Name); throw ('REPROVADO: '+$Name) }
    $script:passed++; Write-Host ('APROVADO: '+$Name)
}
function From-Json([string]$Text) {
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { return (ConvertFrom-Json -InputObject $Text -DateKind String) }
    return (ConvertFrom-Json -InputObject $Text)
}
function To-Json($Value) { return (ConvertTo-Json -InputObject $Value -Depth 16 -Compress) }
function Read-Fixture([string]$Path) { return (From-Json ([Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes((Join-Path $root $Path))))) }
function Copy-Value($Value) { return (From-Json (To-Json $Value)) }
function New-Term([string]$Id,[string]$Category,[string]$Pattern,[string]$Mode='Phrase',[bool]$Case=$true,[bool]$Accent=$false,[bool]$Punctuation=$false,[bool]$Enabled=$true) {
    return [pscustomobject][ordered]@{Id=$Id;Category=$Category;Mode=$Mode;Pattern=$Pattern;IgnoreCase=$Case;IgnoreAccents=$Accent;IgnorePunctuation=$Punctuation;Enabled=$Enabled}
}
function New-Event($Text,[string]$Formal='No',[string]$Status='Known') {
    $v=Copy-Value $script:ev; $v.Text=$Text; $v.TextStatus=$Status; $v.FormalMention=$Formal
    return $v
}
function Invoke-Analysis($Event,$Prior=$null,[string]$Json=$script:activeJson) {
    $int=Resolve-TfiIntegrityBatch -CanonicalEvents @($Event) -StateJson $Prior
    if ($null -ne $int.Error) { throw ('Falha de preparação de integridade: '+$int.Error.Code) }
    return (Get-TfiMessageAnalysis -CanonicalEvent $Event -IntegrityRecord $int.Decisions[0] -SnapshotJson $Json)
}
function Test-Classification($Result) {
    return ($Result.State -ceq 'Available' -and $null -eq $Result.Error -and $null -ne $Result.Classification -and (TFI.Contracts\Test-TfiContract -Contract ClassificationResult -Value $Result.Classification).IsValid)
}
function Test-Error($Result,[string]$Code) {
    return ($Result.State -ceq 'Error' -and $null -eq $Result.Classification -and $null -ne $Result.Error -and $Result.Error.Code -ceq $Code -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Result.Error).IsValid)
}
function Invoke-Classification($Event,[string]$Json=$script:activeJson) {
    $a=Invoke-Analysis $Event $null $Json
    if ($a.State -cne 'Available' -or $null -ne $a.Error) { throw 'Falha na preparação da análise.' }
    return (Get-TfiMessageClassification -MessageAnalysis $a.Analysis -CanonicalEvent $Event -SnapshotJson $Json)
}
function Assert-Primary([string]$Name,$Event,[string]$Primary,[string]$Priority,[string]$Json=$script:activeJson) {
    $r=Invoke-Classification $Event $Json
    Assert-Case $Name ((Test-Classification $r) -and $r.Classification.PrimaryCategory -ceq $Primary -and $r.Classification.Priority -ceq $Priority)
}
function New-Rule([string]$Id,[int]$Priority,[string]$Result,[string[]]$All=@(),[string[]]$Any=@(),[string[]]$None=@(),[bool]$Enabled=$true) {
    return [pscustomobject][ordered]@{Id=$Id;Enabled=$Enabled;Priority=$Priority;AllOf=@($All);AnyOf=@($Any);NoneOf=@($None);Result=$Result}
}
function New-RuleSnapshot($Rules,[double]$Threshold=0.7) {
    $layer=Copy-Value $general
    $layer.Rules=@($Rules); $layer.PriorityThreshold=$Threshold
    $resolved=Resolve-TfiConfiguration -ApplicationConfiguration $app -ChannelProfile $profile -SourcePort $port -ProductDefaults $product -ChannelDefaults $channelDefault -UserGeneral $layer -UserChannel $channel -AsOfUtc '2026-12-02T12:00:00Z'
    if ($null -ne $resolved.Error) { throw ('Configuração de teste inválida: '+$resolved.Error.Code) }
    return $resolved.SnapshotJson
}
function With-Snapshot($Event,[string]$Json) {
    $v=Copy-Value $Event; $v.ConfigurationVersion=(From-Json $Json).EffectiveConfiguration.ConfigurationVersion
    return $v
}

function New-Context([string]$Focus='Inactive',$Episode=$null) {
    return [pscustomobject]@{FocusState=$Focus;EpisodeId=$Episode}
}
function Invoke-Attention($Event,$Context=(New-Context),$Ledger=$null,$State=$null,[string]$Json=$script:activeJson) {
    $int=Resolve-TfiIntegrityBatch -CanonicalEvents @($Event) -StateJson $Ledger
    if ($null -ne $int.Error) { throw 'Falha de integridade na fixture.' }
    $a=Get-TfiMessageAnalysis -CanonicalEvent $Event -IntegrityRecord $int.Decisions[0] -SnapshotJson $Json
    $classification=$null
    if ($a.State -ceq 'Available') {
        $cr=Get-TfiMessageClassification -MessageAnalysis $a.Analysis -CanonicalEvent $Event -SnapshotJson $Json
        if (-not (Test-Classification $cr)) { throw 'Falha de classificação na fixture.' }
        $classification=$cr.Classification
    } elseif ($a.State -cnotin @('Duplicate','Deleted','Rejected','Inconclusive')) { throw 'Falha de análise na fixture.' }
    $r=Get-TfiAttentionDecision -CanonicalEvent $Event -IntegrityRecord $int.Decisions[0] -Classification $classification -SnapshotJson $Json -Context $Context -StateJson $State
    return [pscustomobject]@{Result=$r;Ledger=$int.NextStateJson;Classification=$classification;Analysis=$a.Analysis;Integrity=$int.Decisions[0]}
}
function Assert-Attention([string]$Name,$Result,[string]$Decision,[string]$Priority,[string]$Reason) {
    Assert-Case $Name ($Result.State -ceq 'Available' -and $null -eq $Result.Error -and
        (TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $Result.Attention).IsValid -and
        $Result.Attention.Decision -ceq $Decision -and $Result.Attention.Priority -ceq $Priority -and $Result.Attention.ReasonCode -ceq $Reason)
}

function Invoke-Metrics($Event,$Context=(New-Context),$Ledger=$null,$State=$null,[string]$Json=$script:activeJson) {
    $a=Invoke-Attention $Event $Context $Ledger $State $Json
    if ($null -ne $a.Result.Error) { throw ('Falha na atenção da fixture: '+$a.Result.Error.Code) }
    $m=Get-TfiMetricContributions $Event $a.Integrity $a.Analysis $a.Classification $a.Result.Attention $Json
    if ($null -ne $m.Error) { throw ('Falha na contribuição da fixture: '+$m.Error.Code) }
    return [pscustomobject]@{Metrics=$m;Attention=$a.Result;Ledger=$a.Ledger;Analysis=$a.Analysis;Classification=$a.Classification;Integrity=$a.Integrity}
}
function Get-Row($Result,[string]$Id) {
    $found=@($Result.Contributions | Where-Object { $_.MetricId -ceq $Id })
    if ($found.Count -ne 1) { throw ('Métrica ausente ou duplicada: '+$Id) }
    return $found[0]
}
function Get-Sum($Rows,[string]$Id) {
    $total=0L
    foreach ($row in $Rows) {
        if ($row.MetricId -ceq $Id -and $row.ValueStatus -ceq 'Observed') { $total+=[long]$row.MetricNumerator }
    }
    return $total
}
try {
    $mod=Import-Module -Name (Join-Path $root $modules['TFI.Metrics']) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.Attention,TFI.Classification,TFI.MessageAnalysis,TFI.Contracts,TFI.Configuration,TFI.Normalization,TFI.Integrity,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 2 -and $mod.ExportedFunctions.ContainsKey('Get-TfiMetricContributions') -and $mod.ExportedFunctions.ContainsKey('Get-TfiMetricCatalog'))
    foreach ($name in @('TFI.Attention','TFI.Classification','TFI.Contracts','TFI.Configuration','TFI.Normalization','TFI.Integrity','TFI.MessageAnalysis')) { Import-Module -Name (Join-Path $root $modules[$name]) }
    $app=Read-Fixture 'config/application.example.json'
    $profile=Read-Fixture 'config/channel-profiles/teams.synthetic.json'
    $fixtures=Read-Fixture 'contracts/v1/examples/synthetic-contracts.json'
    $cap=Copy-Value $fixtures.SourceCapabilities
    $cap.SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
    $cap.CoverageStatus='Known'
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=(Copy-Value $cap)}
    $port.Capabilities.Availability='Unknown'; $port.Capabilities.CoverageStatus='Unknown'
    $product=Read-Fixture 'config/dictionaries/product.default.json'
    $channelDefault=Read-Fixture 'config/dictionaries/teams.default.json'
    $general=Read-Fixture 'config/dictionaries/personal.general.example.json'
    $channel=Read-Fixture 'config/dictionaries/personal.teams.example.json'
    $resolved=Resolve-TfiConfiguration -ApplicationConfiguration $app -ChannelProfile $profile -SourcePort $port -ProductDefaults $product -ChannelDefaults $channelDefault -UserGeneral $general -UserChannel $channel -AsOfUtc '2026-12-02T12:00:00Z'
    if ($null -ne $resolved.Error) { throw ('Falha de configuração: '+$resolved.Error.Code) }
    $snapshot=From-Json $resolved.SnapshotJson
    $processed='2026-12-02T12:01:00Z'
    $normalized=ConvertTo-TfiCanonicalBatch -SourceEvents @($fixtures.SourceEvent) -SourceCapabilities $cap -SnapshotJson $resolved.SnapshotJson -ProcessedAtUtc $processed
    if ($null -ne $normalized.Error) { throw ('Falha de normalização: '+$normalized.Error.Code) }
    $ev=$normalized.Events[0]
    $script:activeJson=$resolved.SnapshotJson
    $baseJson=$activeJson
    $evaluationProfile=Read-Fixture 'tests/fixtures/attention/profile.v1.json'
    $general.Terms+=@($evaluationProfile.Terms)
    $resolved=Resolve-TfiConfiguration -ApplicationConfiguration $app -ChannelProfile $profile -SourcePort $port -ProductDefaults $product -ChannelDefaults $channelDefault -UserGeneral $general -UserChannel $channel -AsOfUtc '2026-12-02T12:00:00Z'
    Assert-Case 'Configuração ampliada sintética válida' ($null -eq $resolved.Error)
    $snapshot=From-Json $resolved.SnapshotJson
    $normalized=ConvertTo-TfiCanonicalBatch -SourceEvents @($fixtures.SourceEvent) -SourceCapabilities $cap -SnapshotJson $resolved.SnapshotJson -ProcessedAtUtc $processed
    Assert-Case 'Normalização com o mesmo snapshot' ($null -eq $normalized.Error)
    $script:ev=$normalized.Events[0]; $script:activeJson=$resolved.SnapshotJson


    $catalog=Get-TfiMetricCatalog
    Assert-Case 'Catálogo fechado e versionado com 76 definições' ($catalog.CatalogVersion -ceq '1.0' -and $catalog.Definitions.Count -eq 76 -and @($catalog.Definitions.Id | Sort-Object -Unique).Count -eq 76)
    Assert-Case 'Escopos e métodos de agregação declarados' (@($catalog.Definitions | Where-Object { $_.Scope -cnotin @('DeliveryHistory','RevisionHistory','Current') -or $_.TimeBasis -cne 'ObservedAtUtc' -or $_.Version -cne '1.0' -or $_.SharingScope -cne 'Personal' -or $_.Aggregation -cnotin @('Sum','RatioOfSums') }).Count -eq 0)
    $event=New-Event 'Bom dia!'
    $g=Invoke-Metrics $event
    Assert-Case 'Criação gera histórico e estoque candidato' ($g.Metrics.State -ceq 'Available' -and $g.Metrics.StockAction -ceq 'Replace' -and $null -eq $g.Metrics.PreviousRevision -and (Get-Row $g.Metrics 'CAPTURED_COUNT').MetricValue -eq 1 -and (Get-Row $g.Metrics 'CURRENT_MESSAGE_COUNT').MetricValue -eq 1)
    Assert-Case 'Saudação comprovada e supressão simulada' ((Get-Row $g.Metrics 'REV_GREETING_COUNT').MetricValue -eq 1 -and (Get-Row $g.Metrics 'REV_ATTENTION_SUPPRESS_SIM_COUNT').MetricValue -eq 1 -and (Get-Row $g.Metrics 'REV_ATTENTION_ALERT_SIM_COUNT').MetricValue -eq 0)
    Assert-Case 'Saudação comprovada entra na razão com denominador explícito' ((Get-Row $g.Metrics 'REV_EXCLUSIVE_GREETING_RATE').MetricNumerator -eq 1 -and (Get-Row $g.Metrics 'REV_EXCLUSIVE_GREETING_RATE').MetricDenominator -eq 1)
    Assert-Case 'Linhagem e UTC da janela civil' ((Get-Row $g.Metrics 'DELIVERY_COUNT').ConfigurationVersion -ceq $event.ConfigurationVersion -and (Get-Row $g.Metrics 'DELIVERY_COUNT').PeriodStartUtc -ceq '2026-12-02T03:00:00.0000000Z' -and (Get-Row $g.Metrics 'DELIVERY_COUNT').PeriodEndUtc -ceq '2026-12-03T03:00:00.0000000Z')
    Assert-Case 'Identidades de contribuição únicas e contrato v1' (@($g.Metrics.Contributions.ContributionId | Sort-Object -Unique).Count -eq $g.Metrics.Contributions.Count -and @($g.Metrics.Contributions | Where-Object { -not (TFI.Contracts\Test-TfiContract -Contract MetricContribution -Value $_).IsValid }).Count -eq 0)
    $again=Get-TfiMetricContributions $event $g.Integrity $g.Analysis $g.Classification $g.Attention.Attention $activeJson
    Assert-Case 'Determinismo das contribuições' ((To-Json $again) -ceq (To-Json $g.Metrics))
    $before=To-Json $event
    $null=Get-TfiMetricContributions $event $g.Integrity $g.Analysis $g.Classification $g.Attention.Attention $activeJson
    Assert-Case 'Entrada preservada' ((To-Json $event) -ceq $before)
    $demand=New-Event 'Ana, favor verificar urgente o exemplo'
    $d=Invoke-Metrics $demand (New-Context 'Active')
    Assert-Case 'P1 e alerta simulado sem métrica de efeito real' ((Get-Row $d.Metrics 'REV_DEMAND_COUNT').MetricValue -eq 1 -and (Get-Row $d.Metrics 'REV_PRIORITY_P1_COUNT').MetricValue -eq 1 -and (Get-Row $d.Metrics 'REV_ATTENTION_ALERT_SIM_COUNT').MetricValue -eq 1 -and 'ALERT_COUNT' -cnotin $d.Metrics.Contributions.MetricId)
    $normal=New-Event 'favor verificar'
    $f=Invoke-Metrics $normal (New-Context 'Active')
    Assert-Case 'Adiamento separado de supressão' ((Get-Row $f.Metrics 'REV_ATTENTION_DEFER_SIM_COUNT').MetricValue -eq 1 -and (Get-Row $f.Metrics 'REV_ATTENTION_SUPPRESS_SIM_COUNT').MetricValue -eq 0)
    $unknown=New-Event $null 'Unsupported' 'Unavailable'; $unknown.Direction='Unknown'; $unknown.OccurredAtUtc=$null
    $u=Invoke-Metrics $unknown
    Assert-Case 'Direção e horário desconhecidos explicitamente contados' ((Get-Row $u.Metrics 'DIRECTION_UNKNOWN_COUNT').MetricValue -eq 1 -and (Get-Row $u.Metrics 'OCCURRED_AT_UNKNOWN_COUNT').MetricValue -eq 1)
    Assert-Case 'Sinais indisponíveis não viram zero' ((Get-Row $u.Metrics 'REV_FORMAL_MENTION_COUNT').ValueStatus -ceq 'Unavailable' -and $null -eq (Get-Row $u.Metrics 'REV_FORMAL_MENTION_COUNT').MetricValue -and (Get-Row $u.Metrics 'REV_DEMAND_SIGNAL_COUNT').ValueStatus -ceq 'Unknown' -and $null -eq (Get-Row $u.Metrics 'REV_DEMAND_SIGNAL_COUNT').MetricValue)
    Assert-Case 'Inconclusivo permanece no denominador da fração comprovada' ((Get-Row $u.Metrics 'REV_EXCLUSIVE_GREETING_RATE').MetricDenominator -eq 1 -and (Get-Row $u.Metrics 'REV_EXCLUSIVE_GREETING_RATE').MetricNumerator -eq 0 -and (Get-Row $u.Metrics 'REV_INCONCLUSIVE_RATE').MetricValue -eq 1)
    $sent=Copy-Value $demand; $sent.Direction='Sent'; $sent.ConversationKind='Group'
    $s=Invoke-Metrics $sent
    Assert-Case 'Direção e conversa reconciliáveis' ((Get-Row $s.Metrics 'SENT_COUNT').MetricValue -eq 1 -and (Get-Row $s.Metrics 'RECEIVED_COUNT').MetricValue -eq 0 -and (Get-Row $s.Metrics 'GROUP_COUNT').MetricValue -eq 1 -and (Get-Row $s.Metrics 'DIRECT_COUNT').MetricValue -eq 0)
    $edge=Copy-Value $event; $edge.ObservedAtUtc='2026-12-02T02:59:59Z'; $edge.OccurredAtUtc=$edge.ObservedAtUtc
    $p=Invoke-Metrics $edge
    $edge.ObservedAtUtc='2026-12-02T03:00:00Z'; $edge.OccurredAtUtc=$edge.ObservedAtUtc
    $q=Invoke-Metrics $edge
    Assert-Case 'Fronteira semiaberta de dia civil' ((Get-Row $p.Metrics 'DELIVERY_COUNT').PeriodEndUtc -ceq (Get-Row $q.Metrics 'DELIVERY_COUNT').PeriodStartUtc -and (Get-Row $p.Metrics 'DELIVERY_COUNT').PeriodStartUtc -ceq '2026-12-01T03:00:00.0000000Z')
    $dup=Copy-Value $event; $dup.DeliveryId='m4-new-delivery'
    $du=Invoke-Metrics $dup (New-Context) $g.Ledger $g.Attention.NextStateJson
    Assert-Case 'Nova entrega da mesma revisão conta duplicata sem estoque' ($du.Metrics.StockAction -ceq 'None' -and $du.Metrics.Contributions.Count -eq 5 -and (Get-Row $du.Metrics 'DUPLICATE_COUNT').MetricValue -eq 1 -and (Get-Row $du.Metrics 'DISTINCT_REVISION_COUNT').MetricValue -eq 0)
    $rep=Invoke-Metrics $event (New-Context) $du.Ledger $du.Attention.NextStateJson
    Assert-Case 'Reentrega com o mesmo ID não reaplica métricas' ($rep.Metrics.State -ceq 'Replay' -and $rep.Metrics.Contributions.Count -eq 0 -and $rep.Metrics.StockAction -ceq 'None')
    $edit=Copy-Value $event; $edit.EventRevision=2; $edit.EventKind='Edited'; $edit.DeliveryId='m4-edit'; $edit.Text='favor verificar'
    $ed=Invoke-Metrics $edit (New-Context) $du.Ledger $du.Attention.NextStateJson
    Assert-Case 'Edição substitui estoque sem contar nova criação' ($ed.Metrics.StockAction -ceq 'Replace' -and $ed.Metrics.PreviousRevision -eq 1 -and (Get-Row $ed.Metrics 'CAPTURED_COUNT').MetricValue -eq 0 -and (Get-Row $ed.Metrics 'EDIT_COUNT').MetricValue -eq 1 -and (Get-Row $ed.Metrics 'CURRENT_DEMAND_COUNT').MetricValue -eq 1)
    Assert-Case 'Revisões possuem identidades distintas' ((Get-Row $ed.Metrics 'CURRENT_MESSAGE_COUNT').ContributionId -cne (Get-Row $g.Metrics 'CURRENT_MESSAGE_COUNT').ContributionId)
    $delete=Copy-Value $edit; $delete.EventRevision=3; $delete.EventKind='Deleted'; $delete.DeliveryId='m4-delete'; $delete.Text=$null; $delete.TextStatus='Unavailable'
    $de=Invoke-Metrics $delete (New-Context) $ed.Ledger $ed.Attention.NextStateJson
    Assert-Case 'Exclusão retrai estoque, conserva histórico' ($de.Metrics.StockAction -ceq 'Retract' -and $de.Metrics.PreviousRevision -eq 2 -and (Get-Row $de.Metrics 'DELETE_COUNT').MetricValue -eq 1 -and @($de.Metrics.Contributions | Where-Object { $_.MetricId -clike 'CURRENT_*' }).Count -eq 0)
    $orphan=Copy-Value $edit; $orphan.EventId='m4-orphan'; $orphan.DeliveryId='m4-orphan-delivery'
    $o=Invoke-Metrics $orphan
    Assert-Case 'Integridade inconclusiva não cria classificação ou estoque' ((Get-Row $o.Metrics 'INTEGRITY_INCONCLUSIVE_COUNT').MetricValue -eq 1 -and $o.Metrics.StockAction -ceq 'None' -and $o.Metrics.Contributions.Count -eq 5)
    $conflict=Copy-Value $event; $conflict.Text='outro conteúdo'
    $x=Invoke-Metrics $conflict (New-Context) $g.Ledger $g.Attention.NextStateJson
    Assert-Case 'Entrega rejeitada não cria fatos admitidos' ($x.Metrics.State -ceq 'Rejected' -and $x.Metrics.Contributions.Count -eq 0)
    $bad=Copy-Value $g.Classification; $bad.EventRevision=2
    $r=Get-TfiMetricContributions $event $g.Integrity $g.Analysis $bad $g.Attention.Attention $activeJson
    Assert-Case 'Classificação de outra revisão rejeitada' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_MET_LINEAGE' -and $r.Contributions.Count -eq 0)
    $r=Get-TfiMetricContributions $event $g.Integrity $g.Analysis $g.Classification $null $activeJson
    Assert-Case 'Ausência de decisão elegível falha sem imputar zero' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_MET_CONTRACT' -and $r.Contributions.Count -eq 0)
    $bad=Copy-Value $g.Integrity; $bad.DeliveryId='other'
    $r=Get-TfiMetricContributions $event $bad $g.Analysis $g.Classification $g.Attention.Attention $activeJson
    Assert-Case 'Envelope de outra entrega rejeitado' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_MET_LINEAGE')
    $r=Get-TfiMetricContributions $event $g.Integrity $g.Analysis $g.Classification $g.Attention.Attention ($activeJson+' ')
    Assert-Case 'Snapshot adulterado rejeitado' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_MET_SNAPSHOT')
    $bad=Copy-Value $g.Attention.Attention; $bad.Decision='Alert'; $bad.ReasonCode='DemandUrgent'
    $r=Get-TfiMetricContributions $event $g.Integrity $g.Analysis $g.Classification $bad $activeJson
    Assert-Case 'Alerta contraditório rejeitado' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_MET_METHOD')
    $private=New-Event 'MARCADOR_PRIVADO_FICTICIO favor verificar'
    $z=Invoke-Metrics $private
    Assert-Case 'Derivados sem corpo, alias, snapshot ou conteúdo original' ((To-Json $z.Metrics) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO|favor verificar|"Text":|"SnapshotJson":|"Pattern":')
    # Composição com os oito motores; asserções independentes do catálogo de métricas.
    Import-Module -Name (Join-Path $root $modules['TFI.Collection'])
    Import-Module -Name (Join-Path $root $modules['TFI.Source.Synthetic'])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cursor=''; $ledger=$null; $attentionState=$null; $delivered=@(); $allRows=[Collections.Generic.List[object]]::new()
    $total=0; $outages=0; $replayed=0; $complete=$false
    for ($i=0;$i -lt 100;$i++) {
        $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $snapshot.ApplicationConfiguration -ChannelProfile $snapshot.ChannelProfile -SourcePort $port -ReadBatch $reader -Cursor $cursor -RequestedBatchSize 7
        if ($null -ne $batch.Error) { throw 'Falha de coleta integrada.' }
        if ($batch.State -ceq 'Unavailable') { $outages++ }
        if ($batch.Events.Count -gt 0) {
            $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $activeJson -ProcessedAtUtc $processed
            if ($null -ne $norm.Error) { throw 'Falha de normalização integrada.' }
            $res=Resolve-TfiIntegrityBatch -CanonicalEvents $norm.Events -StateJson $ledger
            if ($null -ne $res.Error) { throw 'Falha de integridade integrada.' }
            $delivered+=@($norm.Events)
            for ($j=0;$j -lt $norm.Events.Count;$j++) {
                $e=$norm.Events[$j]; $total++
                $a=Get-TfiMessageAnalysis -CanonicalEvent $e -IntegrityRecord $res.Decisions[$j] -SnapshotJson $activeJson
                if ($null -ne $a.Error) { throw 'Falha de análise integrada.' }
                $c=$null
                if ($a.State -ceq 'Available') {
                    $cr=Get-TfiMessageClassification -MessageAnalysis $a.Analysis -CanonicalEvent $e -SnapshotJson $activeJson
                    if (-not (Test-Classification $cr)) { throw 'Falha de classificação integrada.' }
                    $c=$cr.Classification
                }
                $at=Get-TfiAttentionDecision $e $res.Decisions[$j] $c $activeJson (New-Context) $attentionState
                if ($null -ne $at.Error -or $at.State -cne $a.State) { throw 'Falha de atenção integrada.' }
                $m=Get-TfiMetricContributions $e $res.Decisions[$j] $a.Analysis $c $at.Attention $activeJson
                if ($null -ne $m.Error) { throw ('Falha de métricas integrada: '+$m.Error.Code) }
                if ($m.State -ceq 'Replay') { $replayed++ }
                foreach ($row in $m.Contributions) { $allRows.Add($row) }
                $attentionState=$at.NextStateJson
            }
            $ledger=$res.NextStateJson
        }
        $cursor=$batch.NextCursor
        if ($batch.IsComplete) { $complete=$true; break }
    }
    $rows=$allRows.ToArray()
    Assert-Case '37 observações, 36 entregas admitidas distintas, uma reentrega e duas interrupções' ($complete -and $total -eq 37 -and $outages -eq 2 -and $replayed -eq 1 -and (Get-Sum $rows 'DELIVERY_COUNT') -eq 36 -and (Get-Sum $rows 'DUPLICATE_COUNT') -eq 0)
    Assert-Case '34 criações, uma edição, uma exclusão, 36 revisões distintas' ((Get-Sum $rows 'CAPTURED_COUNT') -eq 34 -and (Get-Sum $rows 'CORRECTION_COUNT') -eq 2 -and (Get-Sum $rows 'EDIT_COUNT') -eq 1 -and (Get-Sum $rows 'DELETE_COUNT') -eq 1 -and (Get-Sum $rows 'DISTINCT_REVISION_COUNT') -eq 36)
    Assert-Case '35 classificações históricas e categorias reconciliadas' ((Get-Sum $rows 'REV_CLASSIFIED_COUNT') -eq 35 -and (Get-Sum $rows 'REV_GREETING_COUNT') -eq 1 -and (Get-Sum $rows 'REV_DEMAND_COUNT') -eq 0 -and (Get-Sum $rows 'REV_INCONCLUSIVE_COUNT') -eq 34)
    Assert-Case 'Direção das 34 criações reconciliada' ((Get-Sum $rows 'RECEIVED_COUNT') -eq 33 -and (Get-Sum $rows 'SENT_COUNT') -eq 1 -and (Get-Sum $rows 'DIRECTION_UNKNOWN_COUNT') -eq 0)
    $ratio=@($rows | Where-Object { $_.MetricId -ceq 'REV_EXCLUSIVE_GREETING_RATE' })
    $den=0L; foreach ($row in $ratio) { $den+=[long]$row.MetricDenominator }
    Assert-Case 'Razão histórica usa 1/35 e não média de percentuais' ($den -eq 35 -and (Get-Sum $rows 'REV_EXCLUSIVE_GREETING_RATE') -eq 1)
    Assert-Case 'Atenção simulada histórica reconciliada sem efeitos externos' ((Get-Sum $rows 'REV_ATTENTION_ALERT_SIM_COUNT') -eq 0 -and (Get-Sum $rows 'REV_ATTENTION_SUPPRESS_SIM_COUNT') -eq 2 -and (Get-Sum $rows 'REV_ATTENTION_INCONCLUSIVE_SIM_COUNT') -eq 33)
    $unique=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal); $allUnique=$true
    foreach ($row in $rows) { if (-not $unique.Add($row.ContributionId)) { $allUnique=$false } }
    Assert-Case 'Identidades de todas as contribuições integradas distintas' $allUnique
    $replay=Resolve-TfiIntegrityBatch -CanonicalEvents $delivered -StateJson $ledger
    $ok=$null -eq $replay.Error -and $replay.Decisions.Count -eq 37
    for ($j=0;$j -lt $delivered.Count;$j++) {
        $r=Get-TfiMetricContributions $delivered[$j] $replay.Decisions[$j] $null $null $null $activeJson
        if ($r.State -cne 'Replay' -or $r.Contributions.Count -ne 0 -or $null -ne $r.Error) { $ok=$false }
    }
    Assert-Case 'Replay integral sem novas contribuições' $ok
    Write-Host 'RESUMO: Observacoes=37; EntregasDistintas=36; Criacoes=34; Edicoes=1; Exclusoes=1; Classificacoes=35; Greeting=1; Demand=0; Inconclusive=34.'
    Write-Host ('STATUS: METRICS APROVADA — '+$script:passed+' casos.')
} catch {
    Write-Host ('FALHA: Metrics; linha {0}; tipo {1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.GetType().Name)
    throw
} finally { Remove-Module -Name ([string[]]@($modules.Keys)) -ErrorAction SilentlyContinue }
