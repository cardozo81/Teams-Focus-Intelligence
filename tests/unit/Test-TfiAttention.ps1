#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$modules=[ordered]@{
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
$paths=@($modules.Values | ForEach-Object { $_; $_ -replace '\.psd1$','.psm1' })+@('tests/unit/Test-TfiAttention.ps1')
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
    return [pscustomobject]@{Result=$r;Ledger=$int.NextStateJson;Classification=$classification;Integrity=$int.Decisions[0]}
}
function Assert-Attention([string]$Name,$Result,[string]$Decision,[string]$Priority,[string]$Reason) {
    Assert-Case $Name ($Result.State -ceq 'Available' -and $null -eq $Result.Error -and
        (TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $Result.Attention).IsValid -and
        $Result.Attention.Decision -ceq $Decision -and $Result.Attention.Priority -ceq $Priority -and $Result.Attention.ReasonCode -ceq $Reason)
}
try {
    $mod=Import-Module -Name (Join-Path $root $modules['TFI.Attention']) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.Classification,TFI.MessageAnalysis,TFI.Contracts,TFI.Configuration,TFI.Normalization,TFI.Integrity,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 1 -and $mod.ExportedFunctions.ContainsKey('Get-TfiAttentionDecision'))
    foreach ($name in @('TFI.Classification','TFI.Contracts','TFI.Configuration','TFI.Normalization','TFI.Integrity','TFI.MessageAnalysis')) { Import-Module -Name (Join-Path $root $modules[$name]) }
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

    # Corpus de avaliação separado das definições de termos; expectativas independentes.
    $greet=New-Event 'Bom dia!'
    $demand=New-Event 'Por gentileza, favor verificar o exemplo'
    $urgent=New-Event 'Ana, favor verificar urgente o exemplo'
    $corpus=Read-Fixture 'tests/fixtures/attention/scenarios.v1.json'
    Assert-Case 'Corpus e perfil sintético complementares versionados' ($corpus.Version -ceq 'attention-scenarios-1.0' -and $corpus.Profile -ceq $evaluationProfile.Version -and $corpus.Cases.Count -eq 13)
    foreach ($scenario in $corpus.Cases) {
        $event=New-Event $scenario.Text $scenario.FormalMention $scenario.TextStatus
        $event.Direction=$scenario.Direction
        $r=Invoke-Attention $event (New-Context $scenario.FocusState)
        Assert-Case ($scenario.Id+' categoria, prioridade e decisão de referência') ($null -eq $r.Result.Error -and $r.Result.State -ceq 'Available' -and
            (TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $r.Result.Attention).IsValid -and $r.Classification.PrimaryCategory -ceq $scenario.ExpectedCategory -and
            $r.Result.Attention.Priority -ceq $scenario.ExpectedPriority -and $r.Result.Attention.Decision -ceq $scenario.ExpectedDecision -and $r.Result.Attention.ReasonCode -ceq $scenario.ExpectedReason)
    }
    $r=Invoke-Attention $urgent (New-Context 'Active')
    Assert-Case 'Responsabilidade permanece desconhecida' ($r.Classification.Responsibility -ceq 'Unknown' -and $r.Classification.ActionRequired -ceq 'Recommended')
    $lowJson=New-RuleSnapshot @() 0.95
    $r=Invoke-Attention (With-Snapshot $urgent $lowJson) (New-Context) $null $null $lowJson
    Assert-Attention 'Prioridade P3 abaixo do limiar adiada' $r.Result 'Defer' 'P3' 'LowPriority'
    $demand.ConversationId='synthetic-conversation-m3'
    $episode=New-Context 'Inactive' 'episode-test-m3'
    $first=Invoke-Attention $demand $episode
    Assert-Case 'Episódio explícito minimizado' ($first.Result.Attention.EpisodeId -cmatch '^ep-[a-f0-9]{64}$' -and (To-Json $first.Result) -cnotmatch 'episode-test-m3|favor verificar')
    $another=Copy-Value $demand; $another.EventId='m3-second'; $another.DeliveryId='m3-second-delivery'
    $second=Invoke-Attention $another $episode $first.Ledger $first.Result.NextStateJson
    Assert-Attention 'Episódio repetido suprimido' $second.Result 'Suppress' 'P2' 'RepeatedAttention'
    $anotherUrgent=Copy-Value $another; $anotherUrgent.EventId='m3-third'; $anotherUrgent.DeliveryId='m3-third-delivery'; $anotherUrgent.Text=$urgent.Text
    $third=Invoke-Attention $anotherUrgent $episode $second.Ledger $second.Result.NextStateJson
    Assert-Attention 'Escalonamento P1 não é suprimido' $third.Result 'Alert' 'P1' 'DemandUrgent'
    $edit=Copy-Value $demand; $edit.EventRevision=2; $edit.EventKind='Edited'; $edit.DeliveryId='m3-edit'; $edit.Text='favor verificar outro exemplo'
    $edited=Invoke-Attention $edit (New-Context) $third.Ledger $third.Result.NextStateJson
    Assert-Attention 'Edição da mesma mensagem não repete alerta' $edited.Result 'Suppress' 'P2' 'RepeatedAttention'
    $delete=Copy-Value $edit; $delete.EventRevision=3; $delete.EventKind='Deleted'; $delete.DeliveryId='m3-delete'; $delete.Text=$null; $delete.TextStatus='Unavailable'
    $deleted=Invoke-Attention $delete (New-Context) $edited.Ledger $edited.Result.NextStateJson
    Assert-Case 'Exclusão sem novo alerta e com tombstone' ($deleted.Result.State -ceq 'Deleted' -and $null -eq $deleted.Result.Attention -and $null -eq $deleted.Result.Error -and (From-Json $deleted.Result.NextStateJson).Records.Count -eq 5)
    $repeat=Invoke-Attention $demand $episode $deleted.Ledger $deleted.Result.NextStateJson
    Assert-Case 'Replay sem alteração de estado' ($repeat.Result.State -ceq 'Duplicate' -and $null -eq $repeat.Result.Attention -and $repeat.Result.NextStateJson -ceq $deleted.Result.NextStateJson)
    $r=Get-TfiAttentionDecision $demand $repeat.Integrity $null $activeJson $episode
    Assert-Case 'Replay com estado de atenção perdido bloqueado' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_STATE')
    $orphan=Copy-Value $edit; $orphan.EventId='m3-orphan'; $orphan.DeliveryId='m3-orphan-delivery'
    $r=Invoke-Attention $orphan (New-Context)
    Assert-Case 'Integridade inconclusiva não produz decisão de atenção' ($r.Result.State -ceq 'Inconclusive' -and $null -eq $r.Result.Error -and $null -eq $r.Result.Attention -and $null -eq $r.Result.NextStateJson)
    $conflict=Copy-Value $demand; $conflict.Text='outro conteúdo sintético'
    $r=Invoke-Attention $conflict $episode $first.Ledger $first.Result.NextStateJson
    Assert-Case 'Integridade rejeitada preserva estado sem decisão' ($r.Result.State -ceq 'Rejected' -and $null -eq $r.Result.Error -and $null -eq $r.Result.Attention -and $r.Result.NextStateJson -ceq $first.Result.NextStateJson)
    $badState=From-Json $first.Result.NextStateJson
    $badState.Records[0].ReasonCode='DeletedRevision'
    $r=Get-TfiAttentionDecision $another $second.Integrity $second.Classification $activeJson $episode (To-Json $badState)
    Assert-Case 'Estado contraditório rejeitado sem candidato' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_STATE' -and $null -eq $r.NextStateJson)
    $r=Invoke-Attention $another (New-Context) $first.Ledger $first.Result.NextStateJson
    Assert-Attention 'Mesma conversa sem episódio explícito não agrupa' $r.Result 'Alert' 'P2' 'DemandRecommended'
    $r=Get-TfiAttentionDecision $demand $first.Integrity $first.Classification $activeJson $episode
    Assert-Case 'Determinismo' ((To-Json $r) -ceq (To-Json $first.Result))
    $r=Get-TfiAttentionDecision $demand $first.Integrity $first.Classification ($activeJson+' ') $episode
    Assert-Case 'Snapshot adulterado rejeitado' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_SNAPSHOT' -and $null -eq $r.NextStateJson)
    $r=Get-TfiAttentionDecision $demand $first.Integrity $first.Classification $activeJson $episode $first.Result.NextStateJson
    Assert-Case 'Reaplicação indevida com decisão antiga bloqueada' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_STATE')
    $bad=Copy-Value $first.Classification; $bad.EventRevision=2
    $r=Get-TfiAttentionDecision $demand $first.Integrity $bad $activeJson $episode
    Assert-Case 'Classificação de outra revisão rejeitada' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_LINEAGE')
    $bad=Copy-Value $first.Classification; $bad.Priority='P0'
    $r=Get-TfiAttentionDecision $demand $first.Integrity $bad $activeJson $episode
    Assert-Attention 'P0 não sustentado pelo método atual' $r 'Inconclusive' 'P0' 'UnsupportedPriority'
    $r=Get-TfiAttentionDecision $demand $first.Integrity $first.Classification $activeJson (New-Context 'invalid')
    Assert-Case 'Contexto inválido rejeitado' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_CONTEXT')
    $r=Get-TfiAttentionDecision $another $second.Integrity $second.Classification $activeJson $episode $first.Result.NextStateJson 1
    Assert-Case 'Capacidade excedida falha sem candidato' ($r.State -ceq 'Error' -and $r.Error.Code -ceq 'TFI_ATN_LIMIT' -and $null -eq $r.NextStateJson)
    # Composição completa no catálogo sintético.
    Import-Module -Name (Join-Path $root $modules['TFI.Collection'])
    Import-Module -Name (Join-Path $root $modules['TFI.Source.Synthetic'])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    function Invoke-IntegratedAttention([int]$batchSize) {
        $cursor=''; $ledger=$null; $attentionState=$null; $attentionCount=0; $delivered=@(); $count=0; $classified=0; $duplicate=0; $deleted=0; $outages=0; $complete=$false
        $totals=@{ExclusiveGreeting=0;OperationalDemand=0;Inconclusive=0}
        for ($i=0;$i -lt 100;$i++) {
            $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $snapshot.ApplicationConfiguration -ChannelProfile $snapshot.ChannelProfile -SourcePort $port -ReadBatch $reader -Cursor $cursor -RequestedBatchSize $batchSize
            if ($null -ne $batch.Error) { throw ('Falha de coleta: '+$batch.Error.Code) }
            if ($batch.State -ceq 'Unavailable') { $outages++ }
            if ($batch.Events.Count -gt 0) {
                $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $activeJson -ProcessedAtUtc $processed
                if ($null -ne $norm.Error) { throw ('Falha de normalização: '+$norm.Error.Code) }
                $res=Resolve-TfiIntegrityBatch -CanonicalEvents $norm.Events -StateJson $ledger
                if ($null -ne $res.Error) { throw ('Falha de integridade: '+$res.Error.Code) }
                $delivered+=@($norm.Events)
                $candidateAttention=$attentionState
                for ($j=0;$j -lt $norm.Events.Count;$j++) {
                    $event=$norm.Events[$j]
                    $result=Get-TfiMessageAnalysis -CanonicalEvent $event -IntegrityRecord $res.Decisions[$j] -SnapshotJson $activeJson
                    $count++; $classification=$null
                    if ($result.State -ceq 'Available') {
                        $c=Get-TfiMessageClassification -MessageAnalysis $result.Analysis -CanonicalEvent $event -SnapshotJson $activeJson
                        if (-not (Test-Classification $c)) { throw 'Classificação integrada inválida.' }
                        $classification=$c.Classification
                        $classified++; $totals[$c.Classification.PrimaryCategory]++
                    } elseif ($result.State -ceq 'Duplicate') { $duplicate++ }
                    elseif ($result.State -ceq 'Deleted') { $deleted++ }
                    else { throw 'Falha de análise integrada.' }
                    $attention=Get-TfiAttentionDecision $event $res.Decisions[$j] $classification $activeJson (New-Context 'Inactive') $candidateAttention
                    if ($null -ne $attention.Error -or $attention.State -cne $result.State) { throw ('Falha de atenção integrada: '+$attention.State) }
                    if ($attention.State -ceq 'Available') { $attentionCount++ }
                    $candidateAttention=$attention.NextStateJson
                }
                $attentionState=$candidateAttention
                $ledger=$res.NextStateJson
            }
            $cursor=$batch.NextCursor
            if ($batch.IsComplete) { $complete=$true; break }
        }
        return [pscustomobject]@{Complete=$complete;Count=$count;Classified=$classified;AttentionCount=$attentionCount;Duplicate=$duplicate;Deleted=$deleted;Outages=$outages;Totals=$totals;Ledger=$ledger;State=$attentionState;Delivered=$delivered}
    }
    $baseline=Invoke-IntegratedAttention 7
    $alternate=Invoke-IntegratedAttention 3
    $complete=$baseline.Complete; $count=$baseline.Count; $classified=$baseline.Classified; $attentionCount=$baseline.AttentionCount
    $duplicate=$baseline.Duplicate; $deleted=$baseline.Deleted; $outages=$baseline.Outages; $totals=$baseline.Totals
    $ledger=$baseline.Ledger; $attentionState=$baseline.State; $delivered=$baseline.Delivered
    Assert-Case 'Independência do tamanho do lote 7 versus 3' ($alternate.Complete -and $alternate.Count -eq $count -and $alternate.Classified -eq $classified -and $alternate.AttentionCount -eq $attentionCount -and $alternate.Outages -eq $outages -and $alternate.Duplicate -eq $duplicate -and $alternate.Deleted -eq $deleted -and $alternate.State -ceq $attentionState -and $alternate.Ledger -ceq $ledger)
    Assert-Case 'Integração: 37 entregas, 35 decisões, uma duplicata, uma exclusão' ($complete -and $count -eq 37 -and $classified -eq 35 -and $attentionCount -eq 35 -and $duplicate -eq 1 -and $deleted -eq 1 -and $outages -eq 2)
    Assert-Case 'Categorias primárias reconciliadas' (($totals.ExclusiveGreeting+$totals.OperationalDemand+$totals.Inconclusive) -eq 35)
    Assert-Case 'Distribuição histórica M2 preservada no mesmo perfil' ($totals.ExclusiveGreeting -eq 1 -and $totals.OperationalDemand -eq 0 -and $totals.Inconclusive -eq 34)
    Write-Host ('RESUMO: Greeting={0}; Demand={1}; Inconclusive={2}' -f $totals.ExclusiveGreeting,$totals.OperationalDemand,$totals.Inconclusive)

    $replay=Resolve-TfiIntegrityBatch -CanonicalEvents $delivered -StateJson $ledger
    $replayOk=$null -eq $replay.Error -and $replay.Decisions.Count -eq 37
    for ($j=0;$j -lt $delivered.Count;$j++) {
        $a=Get-TfiAttentionDecision $delivered[$j] $replay.Decisions[$j] $null $activeJson (New-Context) $attentionState
        if ($a.State -cne 'Duplicate' -or $a.NextStateJson -cne $attentionState -or $null -ne $a.Attention) { $replayOk=$false }
    }
    Assert-Case 'Replay integral: 37 duplicatas, estado de atenção idêntico' $replayOk
    Write-Host ('STATUS: ATTENTION APROVADA — '+$script:passed+' casos.')
} catch {
    Write-Host ('FALHA: Attention; linha {0}; tipo {1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.GetType().Name)
    throw
} finally { Remove-Module -Name ([string[]]@($modules.Keys)) -ErrorAction SilentlyContinue }
