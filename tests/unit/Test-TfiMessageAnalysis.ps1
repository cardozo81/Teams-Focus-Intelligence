#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$modules=[ordered]@{
    'TFI.MessageAnalysis'='src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psd1'
    'TFI.Contracts'='src/modules/TFI.Contracts/TFI.Contracts.psd1'
    'TFI.Configuration'='src/modules/TFI.Configuration/TFI.Configuration.psd1'
    'TFI.Normalization'='src/modules/TFI.Normalization/TFI.Normalization.psd1'
    'TFI.Integrity'='src/modules/TFI.Integrity/TFI.Integrity.psd1'
    'TFI.Collection'='src/modules/TFI.Collection/TFI.Collection.psd1'
    'TFI.Source.Synthetic'='src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1'
}
$paths=@($modules.Values | ForEach-Object { $_; $_ -replace '\.psd1$','.psm1' })+@('tests/unit/Test-TfiMessageAnalysis.ps1')
foreach ($path in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: '+$path) }
}
Write-Host ('APROVADO: sintaxe — '+$paths.Count+' arquivos.')
if (@(Get-Module -Name ([string[]]@($modules.Keys)) -All).Count -ne 0) { throw 'Execute em sessão limpa.' }
$script:passed=0
function Assert-Case([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('REPROVADO: '+$Name) }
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
function Test-Available($Result) {
    return ($Result.State -ceq 'Available' -and $null -eq $Result.Error -and $null -ne $Result.Analysis -and (TFI.Contracts\Test-TfiContract -Contract MessageAnalysis -Value $Result.Analysis).IsValid)
}
function Test-Error($Result,[string]$Code) {
    return ($Result.State -ceq 'Error' -and $null -eq $Result.Analysis -and $null -ne $Result.Error -and $Result.Error.Code -ceq $Code -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Result.Error).IsValid)
}
function Assert-TextCase([string]$Name,$Text,[string]$Greeting,[string]$Demand,[string]$Reference,[string[]]$Codes=@(),[string]$Formal='No',[string]$Status='Known') {
    $r=Invoke-Analysis (New-Event $Text $Formal $Status)
    $ok=Test-Available $r
    if ($ok) {
        $a=$r.Analysis
        $ok=$a.ExclusiveGreeting -ceq $Greeting -and $a.DemandSignal -ceq $Demand -and $a.TextReference -ceq $Reference -and $a.FormalMention -ceq $Formal
        foreach ($c in $Codes) { if ($c -cnotin $a.EvidenceCodes) { $ok=$false } }
    }
    Assert-Case $Name $ok
}
try {
    $mod=Import-Module -Name (Join-Path $root $modules['TFI.MessageAnalysis']) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.Contracts,TFI.Configuration,TFI.Normalization,TFI.Integrity,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 1 -and $mod.ExportedFunctions.ContainsKey('Get-TfiMessageAnalysis'))
    foreach ($name in @('TFI.Contracts','TFI.Configuration','TFI.Normalization','TFI.Integrity')) { Import-Module -Name (Join-Path $root $modules[$name]) }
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
    $list=ConvertFrom-TfiTermList -Text 'bdia;bom dia;bomdia;bom dai; bom dia *;bdia;' -Category Greeting -IgnorePunctuation $true
    Assert-Case 'Lista humana deduplicada com glob' ($null -eq $list.Error -and $list.Terms.Count -eq 5 -and @($list.Terms | Where-Object {$_.Mode -ceq 'Glob'}).Count -eq 1)
    $escaped=ConvertFrom-TfiTermList -Text 'a\;b;c\\d;' -Category Technical
    Assert-Case 'Escapes da API de configuração' ($null -eq $escaped.Error -and $escaped.Terms.Count -eq 2 -and $escaped.Terms[0].Pattern -ceq 'a;b' -and $escaped.Terms[1].Pattern -ceq 'c\d')
    Assert-TextCase 'Saudação exclusiva e caixa/pontuação' 'BOM DIA!' 'Yes' 'No' 'No' @('GreetingDetected','NeutralRemainder')
    Assert-TextCase 'Complemento neutro permitido' 'bom dia, pessoal!' 'Yes' 'No' 'No' @('GreetingDetected','NeutralRemainder','NeutralComplementDetected')
    Assert-TextCase 'Variante humana bdia' 'bdia' 'Yes' 'No' 'No'
    Assert-TextCase 'Variante humana bomdia' 'bomdia' 'Yes' 'No' 'No'
    Assert-TextCase 'Variante humana bom dai' 'bom dai' 'Yes' 'No' 'No'
    Assert-TextCase 'Saudação com demanda e urgência' 'bom dia, favor verificar urgente' 'No' 'Yes' 'No' @('GreetingDetected','DemandDetected','UrgencyDetected')
    Assert-TextCase 'Glob não torna resto arbitrário neutro' 'bom dia, conteúdo diverso' 'No' 'Unknown' 'No' @('GreetingDetected')
    Assert-TextCase 'Referência coletiva textual não é menção formal' 'bom dia, @todos' 'No' 'Unknown' 'Yes' @('CollectiveReference')
    Assert-TextCase 'Alias pessoal abreviado com pontuação' 'bom dia, P. Teste' 'No' 'Unknown' 'Yes' @('PersonalAlias')
    Assert-TextCase 'Alias pessoal com arroba' '@Ana' 'No' 'Unknown' 'Yes' @('PersonalAlias')
    Assert-TextCase 'Alias não casa dentro de palavra' 'Banana' 'No' 'Unknown' 'No'
    Assert-TextCase 'E-mail não prova referência pessoal' 'ana@exemplo.invalid' 'No' 'Unknown' 'No'
    Assert-TextCase 'Referências simultâneas' 'Ana @todos' 'No' 'Unknown' 'Yes' @('PersonalAlias','CollectiveReference')
    Assert-TextCase 'Assunto de interesse preservado' 'bom dia, Projeto Alfa' 'No' 'Unknown' 'No' @('RelevantSubject')
    Assert-TextCase 'Despedida detectada' 'até amanhã' 'No' 'Unknown' 'No' @('FarewellDetected')
    Assert-TextCase 'Agradecimento detectado' 'obrigado' 'No' 'Unknown' 'No' @('ThanksDetected')
    Assert-TextCase 'Confirmação detectada' 'ok' 'No' 'Unknown' 'No' @('AcknowledgmentDetected')
    Assert-TextCase 'Demanda técnica' 'favor verificar servidor' 'No' 'Yes' 'No' @('DemandDetected','TechnicalDetected')
    Assert-TextCase 'Negação gera demanda inconclusiva' 'não favor verificar' 'No' 'Unknown' 'No' @('DemandTermMatched')
    Assert-TextCase 'Exact e caixa sensível' 'SIGLA' 'No' 'Unknown' 'No' @('RelevantSubject')
    $a=(Invoke-Analysis (New-Event 'sigla')).Analysis
    Assert-Case 'Exact respeita caixa' ('RelevantSubject' -cnotin $a.EvidenceCodes)
    $a=(Invoke-Analysis (New-Event 'antes SIGLA')).Analysis
    Assert-Case 'Exact exige mensagem inteira' ('RelevantSubject' -cnotin $a.EvidenceCodes)
    Assert-TextCase 'Acento ignorado quando configurado' 'gestao' 'No' 'Unknown' 'No' @('RelevantSubject')
    $a=(Invoke-Analysis (New-Event 'ate amanha')).Analysis
    Assert-Case 'Acento não ignorado quando desativado' ('FarewellDetected' -cnotin $a.EvidenceCodes)
    $decomposed='ate'+[char]0x0301+' amanha'+[char]0x0303
    Assert-TextCase 'Unicode combinante normalizado em NFC' $decomposed 'No' 'Unknown' 'No' @('FarewellDetected')
    Assert-TextCase 'Metacaractere regex literal' 'a+b' 'No' 'Unknown' 'No' @('TechnicalDetected')
    $a=(Invoke-Analysis (New-Event 'aaab')).Analysis
    Assert-Case 'Sem regex configurável' ('TechnicalDetected' -cnotin $a.EvidenceCodes)
    $a=(Invoke-Analysis (New-Event 'palavra desativada')).Analysis
    Assert-Case 'Termo desativado não participa' ('DemandTermMatched' -cnotin $a.EvidenceCodes)
    $a=(Invoke-Analysis (New-Event 'boa noite')).Analysis
    Assert-Case 'Termo removido pela camada superior não participa' ('GreetingDetected' -cnotin $a.EvidenceCodes)
    $a=(Invoke-Analysis (New-Event 'b.om dia')).Analysis
    Assert-Case 'Pontuação não une palavras' ('GreetingDetected' -cnotin $a.EvidenceCodes)
    Assert-TextCase 'Menção formal conhecida sem alvo não confirma destinatário' 'bom dia' 'No' 'Unknown' 'No' @('GreetingDetected') 'Yes'
    Assert-TextCase 'Menção formal desconhecida impede exclusividade' 'bom dia' 'Unknown' 'Unknown' 'No' @('GreetingDetected') 'Unknown'
    Assert-TextCase 'Texto indisponível e metadado não suportado' $null 'Unknown' 'Unknown' 'Unknown' @() 'Unsupported' 'Unavailable'
    $v=New-Event 'MARCADOR_PRIVADO_FICTICIO'
    $before=To-Json $v; $r=Invoke-Analysis $v
    Assert-Case 'Contrato v1 sem conteúdo ou snapshot no derivado' ((Test-Available $r) -and (To-Json $r) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO|"Text":|"SnapshotJson":|"Pattern":')
    Assert-Case 'Entrada preservada e repetição determinística' ((To-Json $v) -ceq $before -and (To-Json $r) -ceq (To-Json (Invoke-Analysis $v)))
    $int=Resolve-TfiIntegrityBatch -CanonicalEvents @($v)
    $initial=$int.NextStateJson
    $r=Invoke-Analysis $v $initial
    Assert-Case 'Duplicata não gera análise' ($r.State -ceq 'Duplicate' -and $null -eq $r.Analysis -and $null -eq $r.Error)
    $edit=Copy-Value $v; $edit.EventRevision=2; $edit.EventKind='Edited'; $edit.DeliveryId='test-edit'; $edit.Text='favor verificar'
    $r=Invoke-Analysis $edit $initial
    Assert-Case 'Edição aplicada analisada' ((Test-Available $r) -and $r.Analysis.EventRevision -eq 2 -and $r.Analysis.DemandSignal -ceq 'Yes')
    $intEdit=Resolve-TfiIntegrityBatch -CanonicalEvents @($edit) -StateJson $initial
    $del=Copy-Value $edit; $del.EventRevision=3; $del.EventKind='Deleted'; $del.DeliveryId='test-delete'; $del.Text=$null; $del.TextStatus='Unavailable'
    $r=Invoke-Analysis $del $intEdit.NextStateJson
    Assert-Case 'Exclusão encaminhada sem análise' ($r.State -ceq 'Deleted' -and $null -eq $r.Analysis)
    $r=Invoke-Analysis $edit
    Assert-Case 'Baseline ausente permanece inconclusivo' ($r.State -ceq 'Inconclusive' -and $null -eq $r.Analysis)
    $bad=Copy-Value $v; $bad.Text='conteúdo divergente'
    $r=Invoke-Analysis $bad $initial
    Assert-Case 'Conflito de revisão/entrega rejeitado explicitamente' ($r.State -ceq 'Rejected' -and $null -eq $r.Analysis)
    $bad=Copy-Value $int.Decisions[0]; $bad.DeliveryId='other'
    Assert-Case 'Correlação por entrega obrigatória' (Test-Error (Get-TfiMessageAnalysis $v $bad $activeJson) 'TFI_ANL_LINEAGE')
    $bad=Copy-Value $int.Decisions[0]; $bad.Decision.EventRevision=2
    Assert-Case 'Correlação por revisão obrigatória' (Test-Error (Get-TfiMessageAnalysis $v $bad $activeJson) 'TFI_ANL_LINEAGE')
    $bad=Copy-Value $int.Decisions[0]; $bad.Decision.InstanceId='other'
    Assert-Case 'Correlação por partição obrigatória' (Test-Error (Get-TfiMessageAnalysis $v $bad $activeJson) 'TFI_ANL_LINEAGE')
    Assert-Case 'Snapshot de outra versão rejeitado' (Test-Error (Get-TfiMessageAnalysis $v $int.Decisions[0] $baseJson) 'TFI_ANL_SNAPSHOT')
    Assert-Case 'Snapshot alterado rejeitado' (Test-Error (Get-TfiMessageAnalysis $v $int.Decisions[0] ($activeJson+' ')) 'TFI_ANL_SNAPSHOT')
    $bad=Copy-Value $v; $bad.SourceMode='Real'
    $record=Copy-Value $int.Decisions[0]; $record.Decision.SourceMode='Real'
    Assert-Case 'Fonte real bloqueada' (Test-Error (Get-TfiMessageAnalysis $bad $record $activeJson) 'TFI_ANL_POLICY')
    $bad=Copy-Value $v; $bad.Text=''
    Assert-Case 'Texto conhecido vazio inválido' (Test-Error (Get-TfiMessageAnalysis $bad $int.Decisions[0] $activeJson) 'TFI_ANL_CONTRACT')
    $bad=Copy-Value $v; $bad.Text='x'*16385
    Assert-Case 'Teto de texto do contrato' (Test-Error (Get-TfiMessageAnalysis $bad $int.Decisions[0] $activeJson) 'TFI_ANL_CONTRACT')
    $bad=Copy-Value $v; $bad.Text=[string][char]0xD800
    $r=Get-TfiMessageAnalysis $bad $int.Decisions[0] $activeJson
    Assert-Case 'Unicode malformado não produz análise' ($r.State -ceq 'Error' -and $null -eq $r.Analysis)
    $bad=Copy-Value $v; $bad.ProcessedAtUtc='2025-12-01T12:00:00Z'; $bad.ObservedAtUtc='2025-12-01T12:00:00Z'; $bad.OccurredAtUtc='2025-12-01T12:00:00Z'
    $record=Copy-Value $int.Decisions[0]; $record.Decision.ProcessedAtUtc=$bad.ProcessedAtUtc
    Assert-Case 'Snapshot fora da vigência rejeitado' (Test-Error (Get-TfiMessageAnalysis $bad $record $activeJson) 'TFI_ANL_VIGENCY')
    $original=Copy-Value $v; $original.ConfigurationVersion=(From-Json $baseJson).EffectiveConfiguration.ConfigurationVersion
    $original.Text='Ana'
    $r=Invoke-Analysis $original $null $baseJson
    Assert-Case 'Snapshot anterior não contém o novo alias' ((Test-Available $r) -and $r.Analysis.TextReference -ceq 'No')
    $r=Invoke-Analysis (New-Event 'Ana')
    Assert-Case 'Snapshot novo aplica alias sem alterar código' ((Test-Available $r) -and $r.Analysis.TextReference -ceq 'Yes')
    $r=Invoke-Analysis (New-Event ('x'*16384))
    Assert-Case 'Teto de texto válido e listas de códigos limitadas' ((Test-Available $r) -and $r.Analysis.EvidenceCodes.Count -le 128 -and $r.Analysis.LimitationCodes.Count -le 128)
    $r=Invoke-Analysis (New-Event '$([IO.File]::Delete("ficticio"))')
    Assert-Case 'Entrada adversarial permanece literal' ((Test-Available $r) -and $r.Analysis.DemandSignal -ceq 'Unknown')
    Assert-Case 'Limite de snapshot rejeitado antes de interpretar' (Test-Error (Get-TfiMessageAnalysis $v $int.Decisions[0] ('x'*1048577)) 'TFI_ANL_SNAPSHOT')
    # Integração ponta a ponta usando as mesmas portas e snapshot.
    Import-Module -Name (Join-Path $root $modules['TFI.Collection'])
    Import-Module -Name (Join-Path $root $modules['TFI.Source.Synthetic'])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cursor=''; $ledger=$null; $count=0; $analyzed=0; $duplicate=0; $deleted=0; $outages=0; $complete=$false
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
                $result=Get-TfiMessageAnalysis -CanonicalEvent $norm.Events[$j] -IntegrityRecord $res.Decisions[$j] -SnapshotJson $activeJson
                $count++
                if (Test-Available $result) { $analyzed++ }
                elseif ($result.State -ceq 'Duplicate') { $duplicate++ }
                elseif ($result.State -ceq 'Deleted') { $deleted++ }
                else { throw ('Falha de análise integrada: '+$result.State) }
            }
            $ledger=$res.NextStateJson
        }
        $cursor=$batch.NextCursor
        if ($batch.IsComplete) { $complete=$true; break }
    }
    Assert-Case 'Integração: 37 entregas, 35 análises, uma duplicata, uma exclusão' ($complete -and $count -eq 37 -and $analyzed -eq 35 -and $duplicate -eq 1 -and $deleted -eq 1 -and $outages -eq 2)
    Write-Host ('STATUS: MESSAGEANALYSIS APROVADA — '+$script:passed+' casos.')
} finally { Remove-Module -Name ([string[]]@($modules.Keys)) -ErrorAction SilentlyContinue }
