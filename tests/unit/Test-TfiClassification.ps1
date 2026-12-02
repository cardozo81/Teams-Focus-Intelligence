#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$modules=[ordered]@{
    'TFI.Classification'='src/modules/TFI.Classification/TFI.Classification.psd1'
    'TFI.MessageAnalysis'='src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psd1'
    'TFI.Contracts'='src/modules/TFI.Contracts/TFI.Contracts.psd1'
    'TFI.Configuration'='src/modules/TFI.Configuration/TFI.Configuration.psd1'
    'TFI.Normalization'='src/modules/TFI.Normalization/TFI.Normalization.psd1'
    'TFI.Integrity'='src/modules/TFI.Integrity/TFI.Integrity.psd1'
    'TFI.Collection'='src/modules/TFI.Collection/TFI.Collection.psd1'
    'TFI.Source.Synthetic'='src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1'
}
$paths=@($modules.Values | ForEach-Object { $_; $_ -replace '\.psd1$','.psm1' })+@('tests/unit/Test-TfiClassification.ps1')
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
try {
    $mod=Import-Module -Name (Join-Path $root $modules['TFI.Classification']) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.MessageAnalysis,TFI.Contracts,TFI.Configuration,TFI.Normalization,TFI.Integrity,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 1 -and $mod.ExportedFunctions.ContainsKey('Get-TfiMessageClassification'))
    foreach ($name in @('TFI.Contracts','TFI.Configuration','TFI.Normalization','TFI.Integrity','TFI.MessageAnalysis')) { Import-Module -Name (Join-Path $root $modules[$name]) }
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
    $general.Terms+=@(
        (New-Term 'test-alias-ana' 'PersonalAlias' 'Ana'),
        (New-Term 'test-tech' 'Technical' 'servidor'),
        (New-Term 'test-case' 'Interest' 'SIGLA' 'Exact' $false),
        (New-Term 'test-accent' 'Interest' 'gestão' 'Phrase' $true $true),
        (New-Term 'test-literal' 'Technical' 'a+b'),
        (New-Term 'test-disabled' 'Demand' 'palavra desativada' 'Phrase' $true $false $false $false)
    )
    $resolved=Resolve-TfiConfiguration -ApplicationConfiguration $app -ChannelProfile $profile -SourcePort $port -ProductDefaults $product -ChannelDefaults $channelDefault -UserGeneral $general -UserChannel $channel -AsOfUtc '2026-12-02T12:00:00Z'
    Assert-Case 'Configuração ampliada sintética válida' ($null -eq $resolved.Error)
    $snapshot=From-Json $resolved.SnapshotJson
    $normalized=ConvertTo-TfiCanonicalBatch -SourceEvents @($fixtures.SourceEvent) -SourceCapabilities $cap -SnapshotJson $resolved.SnapshotJson -ProcessedAtUtc $processed
    Assert-Case 'Normalização com o mesmo snapshot' ($null -eq $normalized.Error)
    $script:ev=$normalized.Events[0]; $script:activeJson=$resolved.SnapshotJson
    Assert-Primary 'Saudação exclusiva P4' (New-Event 'Bom dia!') 'ExclusiveGreeting' 'P4'
    Assert-Primary 'Complemento neutro P4' (New-Event 'Bom dia, pessoal!') 'ExclusiveGreeting' 'P4'
    Assert-Primary 'Demanda com saudação não é saudação exclusiva' (New-Event 'Bom dia, favor verificar') 'OperationalDemand' 'P2'
    $v=New-Event 'Bom dia, Ana, favor verificar urgente'
    $r=Invoke-Classification $v; $c=$r.Classification
    Assert-Case 'Demanda urgente e referência pessoal P1' ((Test-Classification $r) -and $c.PrimaryCategory -ceq 'OperationalDemand' -and $c.Priority -ceq 'P1' -and $c.Relevance -ceq 'High' -and $c.Urgency -ceq 'High')
    Assert-Case 'Sinais coexistentes preservados' ('GreetingDetected' -cin $c.SecondaryCategories -and 'PersonalAlias' -cin $c.SecondaryCategories -and 'UrgencyDetected' -cin $c.SecondaryCategories -and 'DemandTermMatched' -cin $c.SecondaryCategories)
    Assert-Case 'Referência não prova responsabilidade ou atuação mandatória' ($c.Responsibility -ceq 'Unknown' -and $c.Involvement -ceq 'Potential' -and $c.ActionRequired -ceq 'Recommended')
    Assert-Case 'Confiança heurística e IA desabilitada' ($c.HeuristicConfidence -eq 0.8 -and $c.Method -ceq 'RulesOnly' -and $c.AiStatus -ceq 'Disabled' -and $c.EvidenceType -ceq 'Inferred' -and 'NoEmpiricalConfidence' -cin $c.LimitationCodes)
    Assert-Primary 'Urgência sem referência relevante não implica P1' (New-Event 'favor verificar urgente') 'OperationalDemand' 'P2'
    Assert-Primary 'Menção formal sem demanda não implica ação' (New-Event 'Bom dia' 'Yes') 'Inconclusive' 'PX'
    Assert-Primary 'Referência coletiva não é responsabilidade' (New-Event 'bom dia @todos') 'Inconclusive' 'PX'
    Assert-Primary 'Demanda negada permanece inconclusiva' (New-Event 'não favor verificar') 'Inconclusive' 'PX'
    Assert-Primary 'Texto indisponível permanece inconclusivo' (New-Event $null 'Unsupported' 'Unavailable') 'Inconclusive' 'PX'
    Assert-Primary 'Despedida não prova exclusividade' (New-Event 'até amanhã') 'Inconclusive' 'PX'
    Assert-Primary 'Agradecimento não prova exclusividade' (New-Event 'obrigado') 'Inconclusive' 'PX'
    Assert-Primary 'Técnica não prova natureza integral' (New-Event 'servidor') 'Inconclusive' 'PX'
    Assert-Primary 'Assunto de interesse sem demanda fica explícito' (New-Event 'Projeto Alfa') 'Inconclusive' 'PX'
    $sent=Copy-Value $v; $sent.Direction='Sent'
    Assert-Primary 'Demanda enviada não gera prioridade pessoal alta' $sent 'OperationalDemand' 'P3'
    $unknown=Copy-Value $v; $unknown.Direction='Unknown'
    Assert-Primary 'Direção desconhecida não recebe prioridade inferida' $unknown 'OperationalDemand' 'PX'
    $r=Invoke-Classification $unknown
    Assert-Case 'Direção desconhecida explícita e ação desconhecida' ($r.Classification.ActionRequired -ceq 'Unknown' -and 'DirectionUnknown' -cin $r.Classification.LimitationCodes)
    $a=(Invoke-Analysis $v).Analysis; $before=To-Json $v; $abefore=To-Json $a
    $r=Get-TfiMessageClassification $a $v $activeJson
    Assert-Case 'Contrato v1, classificação versionada e identidade preservada' ((Test-Classification $r) -and $r.Classification.ClassificationVersion -ceq '1.0' -and $r.Classification.EventId -ceq $v.EventId -and $r.Classification.ConfigurationVersion -ceq $v.ConfigurationVersion)
    Assert-Case 'Entradas imutáveis e determinismo' ((To-Json $v) -ceq $before -and (To-Json $a) -ceq $abefore -and (To-Json $r) -ceq (To-Json (Get-TfiMessageClassification $a $v $activeJson)))
    $private=New-Event 'MARCADOR_PRIVADO_FICTICIO favor verificar'
    $r=Invoke-Classification $private
    Assert-Case 'Derivado sem corpo, termos ou snapshot' ((Test-Classification $r) -and (To-Json $r) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO|"Text":|"SnapshotJson":|"Pattern":')
    $bad=Copy-Value $a; $bad.EventRevision=2
    Assert-Case 'Revisão divergente rejeitada' (Test-Error (Get-TfiMessageClassification $bad $v $activeJson) 'TFI_CLS_LINEAGE')
    $bad=Copy-Value $a; $bad.InstanceId='other'
    Assert-Case 'Partição divergente rejeitada' (Test-Error (Get-TfiMessageClassification $bad $v $activeJson) 'TFI_CLS_LINEAGE')
    $bad=Copy-Value $a; $bad.ProcessedAtUtc='2026-12-02T12:05:00Z'
    Assert-Case 'Relógio divergente rejeitado' (Test-Error (Get-TfiMessageClassification $bad $v $activeJson) 'TFI_CLS_LINEAGE')
    $bad=Copy-Value $a; $bad.FormalMention='Yes'
    Assert-Case 'Menção formal divergente rejeitada' (Test-Error (Get-TfiMessageClassification $bad $v $activeJson) 'TFI_CLS_LINEAGE')
    Assert-Case 'Snapshot de outra versão rejeitado' (Test-Error (Get-TfiMessageClassification $a $v $baseJson) 'TFI_CLS_SNAPSHOT')
    Assert-Case 'Snapshot alterado rejeitado' (Test-Error (Get-TfiMessageClassification $a $v ($activeJson+' ')) 'TFI_CLS_SNAPSHOT')
    $bad=Copy-Value $a; $bad.EvidenceCodes+=@('MARCADOR_PRIVADO_FICTICIO')
    $r=Get-TfiMessageClassification $bad $v $activeJson
    Assert-Case 'Código desconhecido rejeitado sem vazamento' ((Test-Error $r 'TFI_CLS_METHOD') -and (To-Json $r) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO')
    $bad=Copy-Value $a; $bad.DemandSignal='No'
    $r=Get-TfiMessageClassification $bad $v $activeJson
    Assert-Case 'Contradição produz abstenção' ((Test-Classification $r) -and $r.Classification.PrimaryCategory -ceq 'Inconclusive' -and 'EvidenceConflict' -cin $r.Classification.LimitationCodes)
    $bad=Copy-Value $a; $bad.SourceMode='Real'; $real=Copy-Value $v; $real.SourceMode='Real'
    Assert-Case 'Fonte real bloqueada' (Test-Error (Get-TfiMessageClassification $bad $real $activeJson) 'TFI_CLS_POLICY')
    $greet=New-Event 'bom dia'
    $demand=New-Event 'favor verificar'
    # Regras com resultado Inconclusive tornam a seleção observável sem modificar o motor.
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @('DemandDetected','GreetingDetected')
    $json=New-RuleSnapshot @($rule)
    Assert-Primary 'AllOf falso domina: demanda sem saudação' (With-Snapshot $demand $json) 'OperationalDemand' 'P2' $json
    $both=New-Event 'bom dia favor verificar'
    $r=Invoke-Classification (With-Snapshot $both $json) $json
    Assert-Case 'AllOf verdadeiro seleciona regra superior' ((Test-Classification $r) -and 'RuleInconclusive' -cin $r.Classification.ReasonCodes)
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @('GreetingDetected','DemandDetected')
    $json=New-RuleSnapshot @($rule)
    $r=Invoke-Classification (With-Snapshot (New-Event 'bom dia conteúdo diverso') $json) $json
    Assert-Case 'AllOf desconhecido bloqueia regra inferior' ((Test-Classification $r) -and 'HigherRuleUnknown' -cin $r.Classification.LimitationCodes)
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @() @('DemandDetected','GreetingDetected')
    $json=New-RuleSnapshot @($rule)
    $r=Invoke-Classification (With-Snapshot (New-Event 'bom dia conteúdo diverso') $json) $json
    Assert-Case 'AnyOf verdadeiro domina desconhecido' ((Test-Classification $r) -and 'RuleInconclusive' -cin $r.Classification.ReasonCodes)
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @() @('GreetingDetected','UrgencyDetected')
    $json=New-RuleSnapshot @($rule)
    Assert-Primary 'AnyOf todos falsos permite próxima regra' (With-Snapshot $demand $json) 'OperationalDemand' 'P2' $json
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @('DemandDetected') @() @('PersonalMention')
    $json=New-RuleSnapshot @($rule)
    $r=Invoke-Classification (With-Snapshot (New-Event 'favor verificar' 'Yes') $json) $json
    Assert-Case 'NoneOf desconhecido impede negação' ((Test-Classification $r) -and 'HigherRuleUnknown' -cin $r.Classification.LimitationCodes)
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @('DemandDetected') @() @('PersonalAlias')
    $json=New-RuleSnapshot @($rule)
    Assert-Primary 'NoneOf verdadeiro veta regra' (With-Snapshot (New-Event 'Ana favor verificar') $json) 'OperationalDemand' 'P2' $json
    $r=Invoke-Classification (With-Snapshot $demand $json) $json
    Assert-Case 'NoneOf falso satisfaz regra' ((Test-Classification $r) -and 'RuleInconclusive' -cin $r.Classification.ReasonCodes)
    $rule=New-Rule 'test-rule' 1 'Inconclusive' @('DemandDetected') @() @() $false
    $json=New-RuleSnapshot @($rule)
    Assert-Primary 'Regra desativada não participa' (With-Snapshot $demand $json) 'OperationalDemand' 'P2' $json
    # ENG-04 homologado exige GreetingDetected/NeutralRemainder e os seis vetos.
    # Esta regra adversarial deve falhar na resolução, antes de existir snapshot.
    $rule=New-Rule 'test-rule' 1 'ExclusiveGreeting' @('DemandDetected')
    $invalidLayer=Copy-Value $general; $invalidLayer.Rules=@($rule)
    $invalid=Resolve-TfiConfiguration -ApplicationConfiguration $app -ChannelProfile $profile -SourcePort $port -ProductDefaults $product -ChannelDefaults $channelDefault -UserGeneral $invalidLayer -UserChannel $channel -AsOfUtc '2026-12-02T12:00:00Z'
    Assert-Case 'ENG-04 bloqueia regra que converteria demanda em saudação antes do snapshot' ($invalid.State -ceq 'Error' -and $null -eq $invalid.SnapshotJson -and $null -ne $invalid.Error -and $invalid.Error.Code -ceq 'TFI_CFG_LAYER' -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $invalid.Error).IsValid)
    # A mesma demanda com configuração válida continua sendo classificada corretamente.
    Assert-Primary 'Demanda preservada sob configuração válida após rejeição da regra' $demand 'OperationalDemand' 'P2'
    $rule=New-Rule 'test-rule' 1 'OperationalDemand' @('GreetingDetected')
    $json=New-RuleSnapshot @($rule)
    $r=Invoke-Classification (With-Snapshot $greet $json) $json
    Assert-Case 'Regra não inventa demanda' ((Test-Classification $r) -and 'DemandNotProven' -cin $r.Classification.LimitationCodes)
    $json=New-RuleSnapshot @() 0.95
    Assert-Primary 'Limiar configurável reduz prioridade sem alterar código' (With-Snapshot $v $json) 'OperationalDemand' 'P3' $json
    Assert-Primary 'Snapshot original mantém prioridade' $v 'OperationalDemand' 'P1'
    # Composição completa no catálogo sintético.
    Import-Module -Name (Join-Path $root $modules['TFI.Collection'])
    Import-Module -Name (Join-Path $root $modules['TFI.Source.Synthetic'])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cursor=''; $ledger=$null; $count=0; $classified=0; $duplicate=0; $deleted=0; $outages=0; $complete=$false
    $totals=@{ExclusiveGreeting=0;OperationalDemand=0;Inconclusive=0}
    for ($i=0;$i -lt 100;$i++) {
        $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $snapshot.ApplicationConfiguration -ChannelProfile $snapshot.ChannelProfile -SourcePort $port -ReadBatch $reader -Cursor $cursor -RequestedBatchSize 7
        if ($null -ne $batch.Error) { throw ('Falha de coleta: '+$batch.Error.Code) }
        if ($batch.State -ceq 'Unavailable') { $outages++ }
        if ($batch.Events.Count -gt 0) {
            $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $activeJson -ProcessedAtUtc $processed
            if ($null -ne $norm.Error) { throw ('Falha de normalização: '+$norm.Error.Code) }
            $res=Resolve-TfiIntegrityBatch -CanonicalEvents $norm.Events -StateJson $ledger
            if ($null -ne $res.Error) { throw ('Falha de integridade: '+$res.Error.Code) }
            for ($j=0;$j -lt $norm.Events.Count;$j++) {
                $event=$norm.Events[$j]
                $result=Get-TfiMessageAnalysis -CanonicalEvent $event -IntegrityRecord $res.Decisions[$j] -SnapshotJson $activeJson
                $count++
                if ($result.State -ceq 'Available') {
                    $c=Get-TfiMessageClassification -MessageAnalysis $result.Analysis -CanonicalEvent $event -SnapshotJson $activeJson
                    if (-not (Test-Classification $c)) { throw 'Classificação integrada inválida.' }
                    $classified++; $totals[$c.Classification.PrimaryCategory]++
                } elseif ($result.State -ceq 'Duplicate') { $duplicate++ }
                elseif ($result.State -ceq 'Deleted') { $deleted++ }
                else { throw 'Falha de análise integrada.' }
            }
            $ledger=$res.NextStateJson
        }
        $cursor=$batch.NextCursor
        if ($batch.IsComplete) { $complete=$true; break }
    }
    Assert-Case 'Integração: 37 entregas, 35 classificações, uma duplicata, uma exclusão' ($complete -and $count -eq 37 -and $classified -eq 35 -and $duplicate -eq 1 -and $deleted -eq 1 -and $outages -eq 2)
    Assert-Case 'Categorias primárias reconciliadas' (($totals.ExclusiveGreeting+$totals.OperationalDemand+$totals.Inconclusive) -eq 35)
    Write-Host ('RESUMO: Greeting={0}; Demand={1}; Inconclusive={2}' -f $totals.ExclusiveGreeting,$totals.OperationalDemand,$totals.Inconclusive)
    Write-Host ('STATUS: CLASSIFICATION APROVADA — '+$script:passed+' casos.')
 } catch {
    # Diagnóstico sem valores de entrada, caminho pessoal ou mensagem livre de exceção.
    Write-Host ('FALHA: Classification; linha {0}; tipo {1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.GetType().Name)
    throw
} finally { Remove-Module -Name ([string[]]@($modules.Keys)) -ErrorAction SilentlyContinue }
