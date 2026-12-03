#requires -Version 5.1
[CmdletBinding()]
param([ValidateSet('All','Integration')][string]$Phase='All')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$modules=[ordered]@{
    'TFI.Consolidation'='src/modules/TFI.Consolidation/TFI.Consolidation.psd1'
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
$paths=@($modules.Values | ForEach-Object { $_; $_ -replace '\.psd1$','.psm1' })+@('tests/unit/Test-TfiConsolidation.ps1')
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
$script:generated='2026-12-04T12:00:00Z'
function Apply-Con([object[]]$Items=@(),$Prior=$null) {
    $v=Resolve-TfiConsolidationBatch -MetricResults $Items -StateJson $Prior -GeneratedAtUtc $script:generated
    if ($null -ne $v.Error) { throw ('Consolidação inesperadamente rejeitada: '+$v.Error.Code) }
    return $v
}
function Test-ConFailure($Value) {
    return ($Value.State -ceq 'Error' -and $null -eq $Value.NextStateJson -and $Value.Metrics.Count -eq 0 -and
        $null -ne $Value.Error -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Value.Error).IsValid)
}
function Find-Con($Value,[string]$Id,[string]$Config='', [string]$Start='') {
    $found=@($Value.Metrics | Where-Object { $_.MetricId -ceq $Id -and
        ($Config -ceq '' -or $_.ConfigurationVersion -ceq $Config) -and ($Start -ceq '' -or $_.PeriodStartUtc -ceq $Start) })
    if ($found.Count -ne 1) { throw ('Esperada uma linha consolidada: '+$Id) }
    return $found[0]
}
function Sum-Con($Value,[string]$Id) {
    $sum=0L
    foreach ($r in $Value.Metrics) {
        if ($r.MetricId -ceq $Id -and $r.ValueStatus -ceq 'Observed') { $sum+=[long]$r.MetricNumerator }
    }
    return $sum
}
function New-UniqueEvent([string]$Id,$Text,[string]$Formal='No',[string]$Status='Known') {
    $v=New-Event $Text $Formal $Status
    $v.EventId=$Id; $v.DeliveryId=($Id+'-d1')
    return $v
}
function Set-OtherPartition($Envelope) {
    $v=Copy-Value $Envelope
    $defs=@{}; foreach ($d in (Get-TfiMetricCatalog).Definitions) { $defs[$d.Id]=$d }
    foreach ($r in $v.Contributions) {
        $r.InstanceId='other-demo'
        $parts=@($r.CommunicationChannel,$r.SourceMode,$r.InstanceId,$r.SourceAdapterId,$r.SourceAdapterVersion,$r.ClientSurface,
            $r.PolicyVersion,$r.ConfigurationVersion,$r.ChannelProfileVersion,$r.EventId,[string]$r.EventRevision,$defs[$r.MetricId].Scope,$r.MetricId,$r.MetricVersion,$r.PeriodStartUtc,$r.PeriodEndUtc,$r.BusinessTimeZone)
        if ($defs[$r.MetricId].Scope -ceq 'DeliveryHistory') { $parts+=@($v.DeliveryId) }
        $sha=[Security.Cryptography.SHA256]::Create()
        try { $r.ContributionId='mc-'+([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $parts -Compress)))).Replace('-','').ToLowerInvariant()) }
        finally { $sha.Dispose() }
    }
    return $v
}
function Invoke-Integrated([int]$BatchSize) {
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cursor=''; $ledger=$null; $attentionState=$null; $delivered=@(); $acc=$null; $last=$null
    $total=0; $outages=0; $replayed=0; $complete=$false
    for ($i=0;$i -lt 100;$i++) {
        $batchClock=[Diagnostics.Stopwatch]::StartNew()
        Write-Host ('PROGRESSO: lote {0}; tamanho {1}; observações acumuladas {2}' -f ($i+1),$BatchSize,$total)
        $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $snapshot.ApplicationConfiguration -ChannelProfile $snapshot.ChannelProfile -SourcePort $port -ReadBatch $reader -Cursor $cursor -RequestedBatchSize $BatchSize
        if ($null -ne $batch.Error) { throw 'Falha de coleta integrada.' }
        if ($batch.State -ceq 'Unavailable') { $outages++ }
        if ($batch.Events.Count -gt 0) {
            $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $activeJson -ProcessedAtUtc $processed
            if ($null -ne $norm.Error) { throw 'Falha de normalização integrada.' }
            $res=Resolve-TfiIntegrityBatch -CanonicalEvents $norm.Events -StateJson $ledger
            if ($null -ne $res.Error) { throw 'Falha de integridade integrada.' }
            $delivered+=@($norm.Events)
            $items=[Collections.Generic.List[object]]::new()
            for ($j=0;$j -lt $norm.Events.Count;$j++) {
                $e=$norm.Events[$j]; $total++
                $eventClock=[Diagnostics.Stopwatch]::StartNew()
                Write-Host ('PROGRESSO: observação {0}/37; análise/classificação/atenção/métricas' -f $total)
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
                $items.Add($m)
                $attentionState=$at.NextStateJson
                Write-Host ('TEMPO: observação {0}; motores_ms={1}' -f $total,$eventClock.ElapsedMilliseconds)
            }
            Write-Host ('PROGRESSO: consolidação; observações={0}' -f $total)
            $conClock=[Diagnostics.Stopwatch]::StartNew()
            $last=Apply-Con ($items.ToArray()) $acc
            Write-Host ('TEMPO: consolidação; tamanho_lote={0}; observações={1}; ms={2}' -f $BatchSize,$total,$conClock.ElapsedMilliseconds)
            $acc=$last.NextStateJson
            $ledger=$res.NextStateJson
        }
        Write-Host ('TEMPO: lote {0}; tamanho={1}; ms={2}' -f ($i+1),$BatchSize,$batchClock.ElapsedMilliseconds)
        $cursor=$batch.NextCursor
        if ($batch.IsComplete) { $complete=$true; break }
    }
    if (-not $complete -or $null -eq $last) { throw 'Integração incompleta.' }
    Write-Host ('PROGRESSO: replay; tamanho_lote={0}' -f $BatchSize)
    $replayClock=[Diagnostics.Stopwatch]::StartNew()
    $replay=Resolve-TfiIntegrityBatch -CanonicalEvents $delivered -StateJson $ledger
    if ($null -ne $replay.Error -or $replay.Decisions.Count -ne 37 -or @($replay.Decisions | Where-Object { $_.Decision.Decision -cne 'Duplicate' }).Count -ne 0) { throw 'Ledger de replay inválido.' }
    $replayItems=[Collections.Generic.List[object]]::new()
    for ($j=0;$j -lt $delivered.Count;$j++) {
        $m=Get-TfiMetricContributions $delivered[$j] $replay.Decisions[$j] $null $null $null $activeJson
        if ($m.State -cne 'Replay' -or $m.Contributions.Count -ne 0 -or $null -ne $m.Error) { throw 'Replay de contribuição inválido.' }
        $replayItems.Add($m)
    }
    $replayConClock=[Diagnostics.Stopwatch]::StartNew()
    Write-Host 'PROGRESSO: consolidação do replay integral.'
    $after=Apply-Con ($replayItems.ToArray()) $acc
    Write-Host ('TEMPO: replay; tamanho_lote={0}; total_ms={1}; consolidação_ms={2}' -f $BatchSize,$replayClock.ElapsedMilliseconds,$replayConClock.ElapsedMilliseconds)
    return [pscustomobject]@{Result=$last;AfterReplay=$after;Observations=$total;Outages=$outages;Replayed=$replayed}
}
try {
    $mod=Import-Module -Name (Join-Path $root $modules['TFI.Consolidation']) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name @($modules.Keys | Where-Object { $_ -cne 'TFI.Consolidation' }) -All).Count -eq 0)
    Assert-Case 'Versão e exportações explícitas' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 4 -and $mod.ExportedFunctions.ContainsKey('Resolve-TfiConsolidationBatch') -and $mod.ExportedFunctions.ContainsKey('Get-TfiConsolidatedMetrics') -and $mod.ExportedFunctions.ContainsKey('New-TfiConProjectionPlan') -and $mod.ExportedFunctions.ContainsKey('ConvertTo-TfiConsolidationProjection'))
    foreach ($name in @('TFI.Metrics','TFI.Attention','TFI.Classification','TFI.Contracts','TFI.Configuration','TFI.Normalization','TFI.Integrity','TFI.MessageAnalysis')) { Import-Module -Name (Join-Path $root $modules[$name]) }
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


    if ($Phase -ceq 'All') {
    $empty=Apply-Con
    Assert-Case 'Estado vazio não inventa métricas' ($empty.Metrics.Count -eq 0 -and $empty.CurrentMessageCount -eq 0 -and $empty.LogicalIdentityCount -eq 0)
    $event=New-UniqueEvent 'm5-greeting' 'Bom dia!'
    $g=Invoke-Metrics $event
    $before=To-Json $g.Metrics
    $one=Apply-Con @($g.Metrics)
    Assert-Case 'Criação: estoque e histórico separados' ($one.CurrentMessageCount -eq 1 -and (Find-Con $one 'CURRENT_MESSAGE_COUNT').MetricValue -eq 1 -and (Find-Con $one 'CAPTURED_COUNT').MetricValue -eq 1)
    Assert-Case 'Contrato de saída v1' ($one.Metrics.Count -eq 76 -and @($one.Metrics | Where-Object { -not (TFI.Contracts\Test-TfiContract -Contract ConsolidatedMetric -Value $_).IsValid }).Count -eq 0)
    Assert-Case 'Entradas preservadas e determinismo' ((To-Json $g.Metrics) -ceq $before -and (To-Json (Apply-Con @($g.Metrics))) -ceq (To-Json $one))
    $view=Get-TfiConsolidatedMetrics -StateJson $one.NextStateJson -GeneratedAtUtc $script:generated
    Assert-Case 'Consulta reproduz o candidato' ($view.NextStateJson -ceq $one.NextStateJson -and (To-Json $view.Metrics) -ceq (To-Json $one.Metrics))
    Assert-Case 'Cobertura não inferida e período provisório' (@($one.Metrics | Where-Object { $_.CoverageStatus -cne 'Unknown' -or $null -ne $_.CoverageRate -or $null -ne $_.CoverageReferenceId -or $_.PeriodStatus -cne 'Provisional' -or $_.AiStatus -cne 'Disabled' }).Count -eq 0)
    $same=Apply-Con @($g.Metrics) $one.NextStateJson
    Assert-Case 'Reenvio do envelope íntegro é idempotente' ($same.AcceptedCount -eq 0 -and $same.ReplayCount -eq 1 -and $same.NextStateJson -ceq $one.NextStateJson)
    $duplicate=Copy-Value $event; $duplicate.DeliveryId='m5-greeting-d2'
    $du=Invoke-Metrics $duplicate (New-Context) $g.Ledger $g.Attention.NextStateJson
    $two=Apply-Con @($du.Metrics) $one.NextStateJson
    Assert-Case 'Nova entrega da mesma revisão não duplica estoque' ((Find-Con $two 'DELIVERY_COUNT').MetricValue -eq 2 -and (Find-Con $two 'DUPLICATE_COUNT').MetricValue -eq 1 -and $two.DistinctRevisionCount -eq 1 -and $two.CurrentMessageCount -eq 1)
    $rep=Invoke-Metrics $event (New-Context) $du.Ledger $du.Attention.NextStateJson
    $again=Apply-Con @($rep.Metrics) $two.NextStateJson
    Assert-Case 'Replay ENG-08 não altera estado ou métricas' ($again.ReplayCount -eq 1 -and $again.NextStateJson -ceq $two.NextStateJson -and (To-Json $again.Metrics) -ceq (To-Json $two.Metrics))
    Assert-Case 'Replay sem baseline é rejeitado' (Test-ConFailure (Resolve-TfiConsolidationBatch @($rep.Metrics) -GeneratedAtUtc $script:generated))
    $edit=Copy-Value $event; $edit.EventRevision=2; $edit.EventKind='Edited'; $edit.DeliveryId='m5-greeting-edit'; $edit.Text='favor verificar'
    $ed=Invoke-Metrics $edit (New-Context) $du.Ledger $du.Attention.NextStateJson
    $three=Apply-Con @($ed.Metrics) $two.NextStateJson
    Assert-Case 'Edição substitui classificação vigente' ((Find-Con $three 'CURRENT_GREETING_COUNT').MetricValue -eq 0 -and (Find-Con $three 'CURRENT_DEMAND_COUNT').MetricValue -eq 1 -and (Find-Con $three 'CURRENT_MESSAGE_COUNT').MetricValue -eq 1)
    Assert-Case 'Histórico preserva saudação e demanda' ((Find-Con $three 'REV_GREETING_COUNT').MetricValue -eq 1 -and (Find-Con $three 'REV_DEMAND_COUNT').MetricValue -eq 1 -and (Find-Con $three 'REV_CLASSIFIED_COUNT').MetricValue -eq 2)
    Assert-Case 'Razão das somas em revisão' ((Find-Con $three 'REV_EXCLUSIVE_GREETING_RATE').MetricNumerator -eq 1 -and (Find-Con $three 'REV_EXCLUSIVE_GREETING_RATE').MetricDenominator -eq 2 -and (Find-Con $three 'REV_EXCLUSIVE_GREETING_RATE').MetricValue -eq 0.5)
    Assert-Case 'Correção fora de ordem sem baseline é rejeitada' (Test-ConFailure (Resolve-TfiConsolidationBatch @($ed.Metrics) -GeneratedAtUtc $script:generated))
    $delete=Copy-Value $edit; $delete.EventRevision=3; $delete.EventKind='Deleted'; $delete.DeliveryId='m5-greeting-delete'; $delete.Text=$null; $delete.TextStatus='Unavailable'
    $de=Invoke-Metrics $delete (New-Context) $ed.Ledger $ed.Attention.NextStateJson
    $four=Apply-Con @($de.Metrics) $three.NextStateJson
    Assert-Case 'Exclusão retrai estoque e conserva revisões' ($four.CurrentMessageCount -eq 0 -and (Find-Con $four 'CURRENT_MESSAGE_COUNT').MetricValue -eq 0 -and (Find-Con $four 'REV_CLASSIFIED_COUNT').MetricValue -eq 2 -and (Find-Con $four 'DELETE_COUNT').MetricValue -eq 1)
    $ratio=Find-Con $four 'CURRENT_EXCLUSIVE_GREETING_RATE'
    Assert-Case 'Denominador vazio não vira zero observado' ($ratio.ValueStatus -ceq 'NotApplicable' -and $null -eq $ratio.MetricValue -and $null -eq $ratio.MetricDenominator -and 'EmptyDenominator' -cin $ratio.LimitationCodes)
    $stale=Copy-Value $event; $stale.DeliveryId='m5-stale-new-delivery'
    $st=Invoke-Metrics $stale (New-Context) $de.Ledger $de.Attention.NextStateJson
    $five=Apply-Con @($st.Metrics) $four.NextStateJson
    Assert-Case 'Revisão histórica reentregue não ressuscita tombstone' ($five.CurrentMessageCount -eq 0 -and $five.DistinctRevisionCount -eq 3 -and (Find-Con $five 'DUPLICATE_COUNT').MetricValue -eq 2)
    $bad=Copy-Value $ed.Metrics; $bad.DeliveryId='m5-invalid-correction'; $bad.PreviousRevision=3
    Assert-Case 'Correção contraditória não confirma estado' (Test-ConFailure (Resolve-TfiConsolidationBatch @($bad) -StateJson $five.NextStateJson -GeneratedAtUtc $script:generated))
    $orphan=Copy-Value $edit; $orphan.EventId='m5-orphan'; $orphan.DeliveryId='m5-orphan-d2'
    $o=Invoke-Metrics $orphan
    $or=Apply-Con @($o.Metrics)
    Assert-Case 'Revisão inconclusiva não cria estoque' ($or.CurrentMessageCount -eq 0 -and $or.LogicalIdentityCount -eq 1 -and $or.DistinctRevisionCount -eq 1 -and (Find-Con $or 'INTEGRITY_INCONCLUSIVE_COUNT').MetricValue -eq 1)
    $conflict=Copy-Value $event; $conflict.Text='outro conteúdo'
    $x=Invoke-Metrics $conflict (New-Context) $g.Ledger $g.Attention.NextStateJson
    $rej=Apply-Con @($x.Metrics) $one.NextStateJson
    Assert-Case 'Rejeição de integridade não altera métricas' ($rej.RejectedCount -eq 1 -and $rej.NextStateJson -ceq $one.NextStateJson)
    $bad=Copy-Value $g.Metrics; $bad.Contributions[0].MetricVersion='2.0'
    Assert-Case 'Versão de métrica incompatível' (Test-ConFailure (Resolve-TfiConsolidationBatch @($bad) -GeneratedAtUtc $script:generated))
    $bad=Copy-Value $g.Metrics; $bad.Contributions[0].ContributionId='invalid-id'
    Assert-Case 'Identidade criptográfica da contribuição conferida' (Test-ConFailure (Resolve-TfiConsolidationBatch @($bad) -GeneratedAtUtc $script:generated))
    $bad=Copy-Value $g.Metrics; $bad.Contributions[0].ConfigurationVersion=('cfg-'+('a'*64))
    Assert-Case 'Linhagem de configuração contraditória' (Test-ConFailure (Resolve-TfiConsolidationBatch @($bad) -GeneratedAtUtc $script:generated))
    $bad=Copy-Value $g.Metrics; $bad.Contributions=@($bad.Contributions | Where-Object { $_.MetricId -cne 'CURRENT_GREETING_COUNT' })
    Assert-Case 'Conjunto incompleto de estoque rejeitado' (Test-ConFailure (Resolve-TfiConsolidationBatch @($bad) -GeneratedAtUtc $script:generated))
    $otherEvent=New-UniqueEvent 'm5-other' 'favor verificar'
    $other=Invoke-Metrics $otherEvent
    $otherPart=Set-OtherPartition $other.Metrics
    Assert-Case 'Partição incompatível rejeitada' (Test-ConFailure (Resolve-TfiConsolidationBatch @($otherPart) -StateJson $one.NextStateJson -GeneratedAtUtc $script:generated))
    Assert-Case 'Capacidade excedida sem estado parcial' (Test-ConFailure (Resolve-TfiConsolidationBatch @($g.Metrics,$other.Metrics) -GeneratedAtUtc $script:generated -MaxEnvelopes 1))
    Assert-Case 'Falha atômica após primeira aplicação válida' (Test-ConFailure (Resolve-TfiConsolidationBatch @($other.Metrics,$bad) -StateJson $one.NextStateJson -GeneratedAtUtc $script:generated))
    $badState=From-Json $one.NextStateJson; $badState.StateVersion='2.0'
    Assert-Case 'Estado candidato incompatível rejeitado' (Test-ConFailure (Resolve-TfiConsolidationBatch -StateJson (To-Json $badState) -GeneratedAtUtc $script:generated))
    $badState=From-Json $one.NextStateJson; $badState.Envelopes[0].Contributions[0].MetricValue=0
    Assert-Case 'Estado contraditório revalidado na leitura' (Test-ConFailure (Resolve-TfiConsolidationBatch -StateJson (To-Json $badState) -GeneratedAtUtc $script:generated))
    $unknown=New-UniqueEvent 'm5-unknown' $null 'Unsupported' 'Unavailable'
    $unknown.Direction='Unknown'; $unknown.OccurredAtUtc=$null
    $u=Invoke-Metrics $unknown
    $onlyUnknown=Apply-Con @($u.Metrics)
    Assert-Case 'Indisponível e desconhecido permanecem nulos' ((Find-Con $onlyUnknown 'REV_FORMAL_MENTION_COUNT').ValueStatus -ceq 'Unavailable' -and $null -eq (Find-Con $onlyUnknown 'REV_FORMAL_MENTION_COUNT').MetricValue -and (Find-Con $onlyUnknown 'REV_DEMAND_SIGNAL_COUNT').ValueStatus -ceq 'Unknown')
    $mixed=Apply-Con @($g.Metrics,$u.Metrics)
    Assert-Case 'Mistura observada e indisponível não é zero' ((Find-Con $mixed 'REV_FORMAL_MENTION_COUNT').CompletenessStatus -ceq 'Partial' -and $null -eq (Find-Con $mixed 'REV_FORMAL_MENTION_COUNT').MetricValue)
    $breakdown=(Find-Con $mixed 'REV_CLASSIFIED_COUNT').ClassificationMethodBreakdown
    Assert-Case 'Método primário exclusivo sem ponderação' ($breakdown.RulesOnly -eq 1 -and $breakdown.Inconclusive -eq 1 -and $breakdown.AiAssisted -eq 0 -and $breakdown.HumanReviewed -eq 0)
    # Alteração de janela e configuração, sem manter saldo residual na partição antiga.
    $cross=With-Snapshot (New-UniqueEvent 'm5-cross' 'Bom dia!') $baseJson
    $cross.ObservedAtUtc='2026-12-02T02:59:59Z'; $cross.OccurredAtUtc=$cross.ObservedAtUtc
    $oldMetric=Invoke-Metrics $cross (New-Context) $null $null $baseJson
    $cross1=Apply-Con @($oldMetric.Metrics)
    $crossEdit=With-Snapshot (Copy-Value $cross) $activeJson
    $crossEdit.EventRevision=2; $crossEdit.EventKind='Edited'; $crossEdit.DeliveryId='m5-cross-edit'; $crossEdit.Text='favor verificar'
    $crossEdit.ObservedAtUtc='2026-12-02T03:00:00Z'; $crossEdit.OccurredAtUtc=$crossEdit.ObservedAtUtc
    $crossMetric=Invoke-Metrics $crossEdit (New-Context) $oldMetric.Ledger $oldMetric.Attention.NextStateJson $activeJson
    $cross2=Apply-Con @($crossMetric.Metrics) $cross1.NextStateJson
    $oldRow=Find-Con $cross2 'CURRENT_MESSAGE_COUNT' $cross.ConfigurationVersion '2026-12-01T03:00:00.0000000Z'
    $newRow=Find-Con $cross2 'CURRENT_MESSAGE_COUNT' $crossEdit.ConfigurationVersion '2026-12-02T03:00:00.0000000Z'
    Assert-Case 'Substituição entre janelas e configurações' ($oldRow.MetricValue -eq 0 -and $oldRow.Revision -eq 2 -and $newRow.MetricValue -eq 1 -and $newRow.Revision -eq 1 -and $cross2.CurrentMessageCount -eq 1 -and $oldRow.PeriodEndUtc -ceq $newRow.PeriodStartUtc -and $oldRow.ConfigurationVersion -cne $newRow.ConfigurationVersion)
    $crossDelete=With-Snapshot (Copy-Value $crossEdit) $baseJson
    $crossDelete.EventRevision=3; $crossDelete.EventKind='Deleted'; $crossDelete.DeliveryId='m5-cross-delete'; $crossDelete.Text=$null; $crossDelete.TextStatus='Unavailable'
    $crossDelete.ObservedAtUtc='2026-12-03T03:00:00Z'; $crossDelete.ProcessedAtUtc='2026-12-03T12:01:00Z'; $crossDelete.OccurredAtUtc=$crossDelete.ObservedAtUtc
    $crossDeleted=Invoke-Metrics $crossDelete (New-Context) $crossMetric.Ledger $crossMetric.Attention.NextStateJson $baseJson
    $cross3=Apply-Con @($crossDeleted.Metrics) $cross2.NextStateJson
    Assert-Case 'Retração entre janelas e configurações' ($cross3.CurrentMessageCount -eq 0 -and (Sum-Con $cross3 'CURRENT_MESSAGE_COUNT') -eq 0 -and (Sum-Con $cross3 'REV_CLASSIFIED_COUNT') -eq 2 -and (Sum-Con $cross3 'DELETE_COUNT') -eq 1)
    # Corpus complementar independente: cada caso recebe identidade sintética própria.
    $cases=(Read-Fixture 'tests/fixtures/attention/scenarios.v1.json').Cases
    $positive=[Collections.Generic.List[object]]::new(); $match=$true
    foreach ($case in $cases) {
        $e=New-UniqueEvent $case.Id $case.Text $case.FormalMention $case.TextStatus; $e.Direction=$case.Direction
        $c=Invoke-Metrics $e (New-Context $case.FocusState)
        if ($c.Classification.PrimaryCategory -cne $case.ExpectedCategory -or $c.Classification.Priority -cne $case.ExpectedPriority -or $c.Attention.Attention.Decision -cne $case.ExpectedDecision -or $c.Attention.Attention.ReasonCode -cne $case.ExpectedReason) { $match=$false }
        $positive.Add($c.Metrics)
    }
    $evaluation=Apply-Con ($positive.ToArray())
    Assert-Case 'Corpus complementar: 13 expectativas humanas preservadas' ($match -and $cases.Count -eq 13 -and $evaluation.CurrentMessageCount -eq 13 -and (Sum-Con $evaluation 'REV_GREETING_COUNT') -eq 1 -and (Sum-Con $evaluation 'REV_DEMAND_COUNT') -eq 7 -and (Sum-Con $evaluation 'REV_INCONCLUSIVE_COUNT') -eq 5)
    Assert-Case 'Corpus complementar: atenção simulada reconciliada' ((Sum-Con $evaluation 'REV_ATTENTION_ALERT_SIM_COUNT') -eq 3 -and (Sum-Con $evaluation 'REV_ATTENTION_DEFER_SIM_COUNT') -eq 2 -and (Sum-Con $evaluation 'REV_ATTENTION_SUPPRESS_SIM_COUNT') -eq 2 -and (Sum-Con $evaluation 'REV_ATTENTION_INCONCLUSIVE_SIM_COUNT') -eq 6)
    $private=Invoke-Metrics (New-UniqueEvent 'm5-private' 'MARCADOR_PRIVADO_FICTICIO favor verificar')
    $privateResult=Apply-Con @($private.Metrics)
    Assert-Case 'Estado e consolidado sem conteúdo original' (($privateResult.NextStateJson+(To-Json $privateResult.Metrics)) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO|favor verificar|"Text":|"SnapshotJson":|"Pattern":')
    }
    Import-Module -Name (Join-Path $root $modules['TFI.Collection'])
    Import-Module -Name (Join-Path $root $modules['TFI.Source.Synthetic'])
    $integrationClock=[Diagnostics.Stopwatch]::StartNew()
    Write-Host 'ETAPA: integração com lotes de 7.'
    $batch7=Invoke-Integrated 7
    Write-Host 'ETAPA: integração com lotes de 3.'
    $batch3=Invoke-Integrated 3
    Write-Host ('TEMPO: integração comparável; ms={0}' -f $integrationClock.ElapsedMilliseconds)
    $r=$batch7.Result
    Assert-Case '37 observações, 36 entregas distintas, uma reentrega, duas interrupções' ($batch7.Observations -eq 37 -and $batch7.Outages -eq 2 -and $batch7.Replayed -eq 1 -and (Sum-Con $r 'DELIVERY_COUNT') -eq 36 -and (Sum-Con $r 'DUPLICATE_COUNT') -eq 0)
    Assert-Case '34 identidades, 36 revisões, 34 criações, 2 correções' ($r.LogicalIdentityCount -eq 34 -and $r.DistinctRevisionCount -eq 36 -and (Sum-Con $r 'DISTINCT_REVISION_COUNT') -eq 36 -and (Sum-Con $r 'CAPTURED_COUNT') -eq 34 -and (Sum-Con $r 'CORRECTION_COUNT') -eq 2)
    Assert-Case 'Uma edição, uma exclusão e 33 mensagens vigentes' ((Sum-Con $r 'EDIT_COUNT') -eq 1 -and (Sum-Con $r 'DELETE_COUNT') -eq 1 -and $r.CurrentMessageCount -eq 33 -and (Sum-Con $r 'CURRENT_MESSAGE_COUNT') -eq 33 -and (Sum-Con $r 'CURRENT_CLASSIFIED_COUNT') -eq 33)
    Assert-Case '35 classificações históricas e distribuição original preservada' ((Sum-Con $r 'REV_CLASSIFIED_COUNT') -eq 35 -and (Sum-Con $r 'REV_GREETING_COUNT') -eq 1 -and (Sum-Con $r 'REV_DEMAND_COUNT') -eq 0 -and (Sum-Con $r 'REV_INCONCLUSIVE_COUNT') -eq 34)
    $num=0L; $den=0L; foreach ($row in $r.Metrics | Where-Object { $_.MetricId -ceq 'REV_EXCLUSIVE_GREETING_RATE' }) { $num+=$row.MetricNumerator; $den+=$row.MetricDenominator }
    Assert-Case 'Fração comprovada 1/35 com denominadores preservados' ($num -eq 1 -and $den -eq 35)
    Assert-Case 'Integração dos nove motores independente dos lotes 7 e 3' ($batch3.Observations -eq 37 -and $batch3.Outages -eq 2 -and $batch3.Replayed -eq 1 -and $batch3.Result.NextStateJson -ceq $r.NextStateJson -and (To-Json $batch3.Result.Metrics) -ceq (To-Json $r.Metrics))
    Assert-Case 'Replay integral: 37 duplicatas, zero novas contribuições, estoque e totais idênticos' ($batch7.AfterReplay.ReplayCount -eq 37 -and $batch7.AfterReplay.AcceptedCount -eq 0 -and $batch7.AfterReplay.CurrentMessageCount -eq 33 -and $batch7.AfterReplay.NextStateJson -ceq $r.NextStateJson -and (To-Json $batch7.AfterReplay.Metrics) -ceq (To-Json $r.Metrics) -and $batch3.AfterReplay.NextStateJson -ceq $r.NextStateJson)
    Write-Host 'RESUMO: Observacoes=37; EntregasDistintas=36; Identidades=34; Revisoes=36; Criacoes=34; Correcoes=2; Edicoes=1; Exclusoes=1; Classificacoes=35; Vigentes=33; Greeting=1; Demand=0; Inconclusive=34; Interrupcoes=2; Replay=37.'
    $expected=if ($Phase -ceq 'All') {48} else {11}
    if ($script:passed -ne $expected) { throw 'Contagem de asserções divergente do escopo.' }
    Write-Host ('STATUS: CONSOLIDATION APROVADA — '+$script:passed+' casos.')
} catch {
    Write-Host ('FALHA: Consolidation; linha {0}; tipo {1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.GetType().Name)
    throw
} finally { Remove-Module -Name ([string[]]@($modules.Keys)) -ErrorAction SilentlyContinue }
