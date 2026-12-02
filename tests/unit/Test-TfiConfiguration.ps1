#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$paths=@(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'src/modules/TFI.Configuration/TFI.Configuration.psd1',
    'src/modules/TFI.Configuration/TFI.Configuration.psm1',
    'src/modules/TFI.Collection/TFI.Collection.psd1',
    'src/modules/TFI.Collection/TFI.Collection.psm1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1',
    'tests/unit/Test-TfiConfiguration.ps1'
)
foreach ($p in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $p),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: '+$p+' — '+(($errors | ForEach-Object {$_.ErrorId+':'+$_.Extent.StartLineNumber}) -join ';')) }
}
Write-Host ('APROVADO: sintaxe — '+$paths.Count+' arquivos.')
if (@(Get-Module -Name TFI.Configuration,TFI.Contracts,TFI.Collection,TFI.Source.Synthetic -All).Count -ne 0) { throw 'Execute em sessão limpa.' }
$script:passed=0
function Assert-Case([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('REPROVADO: '+$Name) }
    $script:passed++
    Write-Host ('APROVADO: '+$Name)
}
function From-Json([string]$Text) {
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { return (ConvertFrom-Json -InputObject $Text -DateKind String) }
    return (ConvertFrom-Json -InputObject $Text)
}
function Read-Fixture([string]$Path) { return (From-Json ([Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes((Join-Path $root $Path))))) }
function To-Json($Value) { return (ConvertTo-Json -InputObject $Value -Depth 16 -Compress) }
function Copy-Value($Value) { return (From-Json (To-Json $Value)) }
function Test-Failure($Result,[string]$Code) {
    return ($Result.State -ceq 'Error' -and $null -eq $Result.SnapshotJson -and $null -ne $Result.Error -and $Result.Error.Code -ceq $Code -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Result.Error).IsValid)
}
function Resolve-Example($General=$null,$Channel=$null,$Application=$script:app,$Profile=$script:profile,$Port=$script:port,$Product=$script:product,$ChannelDefault=$script:channelDefault,$At=$script:at) {
    return (Resolve-TfiConfiguration -ApplicationConfiguration $Application -ChannelProfile $Profile -SourcePort $Port -ProductDefaults $Product -ChannelDefaults $ChannelDefault -UserGeneral $General -UserChannel $Channel -AsOfUtc $At)
}
try {
    $mod=Import-Module -Name (Join-Path $root $paths[2]) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.Contracts,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exports' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 2 -and $mod.ExportedFunctions.ContainsKey('Resolve-TfiConfiguration') -and $mod.ExportedFunctions.ContainsKey('ConvertFrom-TfiTermList'))
    Import-Module -Name (Join-Path $root $paths[0])
    $app=Read-Fixture 'config/application.example.json'
    $profile=Read-Fixture 'config/channel-profiles/teams.synthetic.json'
    $fixtures=Read-Fixture 'contracts/v1/examples/synthetic-contracts.json'
    $cap=Copy-Value $fixtures.SourceCapabilities
    $cap.Availability='Unknown'; $cap.CoverageStatus='Unknown'
    $cap.SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$cap}
    $product=Read-Fixture 'config/dictionaries/product.default.json'
    $channelDefault=Read-Fixture 'config/dictionaries/teams.default.json'
    $general=Read-Fixture 'config/dictionaries/personal.general.example.json'
    $channel=Read-Fixture 'config/dictionaries/personal.teams.example.json'
    $at='2026-12-02T12:00:00Z'
    $before=To-Json @($app,$profile,$port,$product,$channelDefault,$general,$channel)
    $base=Resolve-Example
    if ($null -ne $base.Error) { throw ('Erro na configuração padrão: '+$base.Error.Code) }
    $b=From-Json $base.SnapshotJson
    Assert-Case 'Padrões de produto e canal resolvidos' ($b.Terms.Count -eq 12 -and $b.Rules.Count -eq 2 -and $b.EffectiveConfiguration.Origin -ceq 'ChannelProfile')
    Assert-Case 'Contratos v1 da saída' ((TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $b.EffectiveConfiguration).IsValid -and (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $b.ApplicationConfiguration).IsValid)
    Assert-Case 'Política fixa de Teams sintético' ($b.EffectiveConfiguration.CommunicationChannel -ceq 'Teams' -and $b.EffectiveConfiguration.SourceMode -ceq 'Synthetic' -and -not $b.EffectiveConfiguration.RealCollectionEnabled -and -not $b.EffectiveConfiguration.AiEnabled)
    $r=Resolve-Example $general $channel
    if ($null -ne $r.Error) { throw ('Erro na configuração personalizada: '+$r.Error.Code) }
    $s=From-Json $r.SnapshotJson
    Assert-Case 'Precedência pessoal específica sobre geral' ($s.ApplicationConfiguration.MaxBatchSize -eq 7 -and $s.EffectiveConfiguration.PriorityThreshold -eq 0.7 -and $s.EffectiveConfiguration.Origin -ceq 'User')
    Assert-Case 'Variantes e aliases fictícios preservados' (@($s.Terms | Where-Object {$_.Definition.Category -ceq 'PersonalAlias'}).Count -eq 3 -and 'bdia' -cin $s.EffectiveConfiguration.GreetingTerms -and 'bom dai' -cin $s.EffectiveConfiguration.GreetingTerms -and 'bom dia *' -cin $s.EffectiveConfiguration.GreetingTerms)
    Assert-Case 'Remoção por ID de padrão' ('boa noite' -cnotin $s.EffectiveConfiguration.GreetingTerms)
    Assert-Case 'Retirada da camada restaura padrão' ('boa noite' -cin $b.EffectiveConfiguration.GreetingTerms)
    Assert-Case 'Versões de camadas e origem por termo' ($s.LayerVersions.UserChannel -ceq $channel.Version -and @($s.Terms | Where-Object {$_.Definition.Id -ceq 'alias-demo-03' -and $_.Origin -ceq 'UserChannel'}).Count -eq 1)
    Assert-Case 'Hash de versão muda com configuração efetiva' ($s.EffectiveConfiguration.ConfigurationVersion -cne $b.EffectiveConfiguration.ConfigurationVersion -and $s.DictionaryDigest -cne $b.DictionaryDigest -and $s.ApplicationConfiguration.ConfigurationVersion -ceq $s.EffectiveConfiguration.ConfigurationVersion)
    $same=Resolve-Example $general $channel
    Assert-Case 'Snapshot determinístico com entradas idênticas' ($same.SnapshotJson -ceq $r.SnapshotJson)
    $same=Resolve-Example -General $general -Channel $channel -At '2026-12-03T12:00:00Z'
    Assert-Case 'Relógio injetado não altera versão dentro da vigência' ($same.SnapshotJson -ceq $r.SnapshotJson)
    Assert-Case 'Entradas não modificadas' ((To-Json @($app,$profile,$port,$product,$channelDefault,$general,$channel)) -ceq $before)
    $changed=Copy-Value $general; $changed.Terms[0].Pattern='Pessoa Fictícia'
    $new=Resolve-Example $changed $channel
    Assert-Case 'Alteração de termo muda versão sem alterar snapshot anterior' ($null -eq $new.Error -and $new.SnapshotJson -cne $r.SnapshotJson -and $r.SnapshotJson -cnotmatch 'Pessoa Fictícia')
    $changed=Copy-Value $general; $changed.MaxBatchSize=1000
    $small=Copy-Value $port; $small.MaxBatchSize=5
    $new=Resolve-Example -General $changed -Port $small
    Assert-Case 'Preferência não excede teto da fonte' ($null -eq $new.Error -and (From-Json $new.SnapshotJson).ApplicationConfiguration.MaxBatchSize -eq 5)
    $smallApp=Copy-Value $app; $smallApp.MaxBatchSize=3
    $new=Resolve-Example -General $changed -Application $smallApp
    Assert-Case 'Preferência não excede teto da aplicação' ($null -eq $new.Error -and (From-Json $new.SnapshotJson).ApplicationConfiguration.MaxBatchSize -eq 3)
    $changed=Copy-Value $general; $changed.EffectiveFromUtc='2027-01-01T00:00:00Z'
    Assert-Case 'Camada futura rejeitada' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $changed.EffectiveUntilUtc=$at
    Assert-Case 'Fim de vigência exclusivo' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $changed.EffectiveUntilUtc='2026-12-05T00:00:00Z'
    $new=Resolve-Example $changed
    Assert-Case 'Interseção da vigência' ($null -eq $new.Error -and (From-Json $new.SnapshotJson).EffectiveConfiguration.EffectiveUntilUtc -ceq '2026-12-05T00:00:00.0000000Z')
    Assert-Case 'Data local não aceita como referência' (Test-Failure (Resolve-Example -At '2026-12-02T12:00:00') 'TFI_CFG_INPUT')
    $bad=Copy-Value $app; $bad.AiEnabled=$true
    Assert-Case 'IA não habilitável' (Test-Failure (Resolve-Example -Application $bad) 'TFI_CFG_INPUT')
    $bad=Copy-Value $app; $bad.RealCollectionEnabled=$true
    Assert-Case 'Coleta real não habilitável' (Test-Failure (Resolve-Example -Application $bad) 'TFI_CFG_INPUT')
    $bad=Copy-Value $profile; $bad.Enabled=$false
    Assert-Case 'Perfil desabilitado bloqueado' (Test-Failure (Resolve-Example -Profile $bad) 'TFI_CFG_POLICY')
    $bad=Copy-Value $profile; $bad.ChannelProfileVersion='different'
    Assert-Case 'Versão de perfil incompatível' (Test-Failure (Resolve-Example -Profile $bad) 'TFI_CFG_POLICY')
    $bad=Copy-Value $port; $bad.Capabilities.ReadOnly=$false
    Assert-Case 'Fonte com escrita bloqueada' (Test-Failure (Resolve-Example -Port $bad) 'TFI_CFG_PORT')
    $bad=Copy-Value $port; $bad.Capabilities.SourceMode='Real'; $bad.Capabilities.RequiresAuthorization=$true
    Assert-Case 'Fonte real bloqueada' (Test-Failure (Resolve-Example -Port $bad) 'TFI_CFG_POLICY')
    $bad=Copy-Value $general; $bad | Add-Member -NotePropertyName AiEnabled -NotePropertyValue $true
    Assert-Case 'Camada não pode incluir chave de política' (Test-Failure (Resolve-Example $bad) 'TFI_CFG_LAYER')
    $parsed=ConvertFrom-TfiTermList 'bdia;bom dia;bomdia;bom dai; bom dia *; BDIA; ' Greeting -IgnorePunctuation $true
    Assert-Case 'Lista delimitada, variantes, curinga e duplicata' ($null -eq $parsed.Error -and $parsed.Terms.Count -eq 5 -and $parsed.Terms[4].Mode -ceq 'Glob')
    $parsed2=ConvertFrom-TfiTermList 'bdia;BDIA' Greeting
    Assert-Case 'ID determinístico de termo' ($null -eq $parsed2.Error -and $parsed2.Terms.Count -eq 1 -and $parsed2.Terms[0].Id -ceq (ConvertFrom-TfiTermList 'BDIA' Greeting).Terms[0].Id)
    $parsed2=ConvertFrom-TfiTermList 'abc;ABC' Interest -IgnoreCase $false
    Assert-Case 'Distinção de caixa quando solicitada' ($null -eq $parsed2.Error -and $parsed2.Terms.Count -eq 2)
    $parsed2=ConvertFrom-TfiTermList ('ação;ACAO;a'+[char]0x0063+[char]0x0327+[char]0x0061+[char]0x0303+'o') Interest -IgnoreAccents $true
    Assert-Case 'Normalização Unicode e acentos na lista' ($null -eq $parsed2.Error -and $parsed2.Terms.Count -eq 1)
    $parsed2=ConvertFrom-TfiTermList 'Projeto\; Alfa; caminho\\teste;' Interest
    Assert-Case 'Escapes de ponto e vírgula e barra' ($null -eq $parsed2.Error -and $parsed2.Terms.Count -eq 2 -and $parsed2.Terms[0].Pattern -ceq 'Projeto; Alfa' -and $parsed2.Terms[1].Pattern -ceq 'caminho\teste')
    $parsed2=ConvertFrom-TfiTermList '*;' Greeting
    Assert-Case 'Curinga universal rejeitado' ($parsed2.State -ceq 'Error' -and $parsed2.Terms.Count -eq 0)
    $parsed2=ConvertFrom-TfiTermList 'bom * dia' Greeting
    Assert-Case 'Curinga interno rejeitado' ($parsed2.State -ceq 'Error')
    $parsed2=ConvertFrom-TfiTermList '*pteste*' PersonalAlias
    Assert-Case 'Alias não aceita curinga amplo' ($parsed2.State -ceq 'Error')
    $parsed2=ConvertFrom-TfiTermList '@todos' CollectiveAlias -IgnorePunctuation $true
    Assert-Case 'Pontuação de alias protegida' ($parsed2.State -ceq 'Error')
    $parsed2=ConvertFrom-TfiTermList ('x'*129) Interest
    Assert-Case 'Comprimento de termo limitado' ($parsed2.State -ceq 'Error')
    $changed=Copy-Value $general; $changed.Terms=$parsed.Terms
    $new=Resolve-Example $changed
    Assert-Case 'Lista humana sobrepõe equivalente padrão sem duplicar' ($null -eq $new.Error -and @((From-Json $new.SnapshotJson).EffectiveConfiguration.GreetingTerms | Where-Object {$_ -ceq 'bom dia'}).Count -eq 1)
    $changed=Copy-Value $general; $disabled=Copy-Value $product.Terms[0]; $disabled.Enabled=$false; $changed.Terms=@($disabled)
    $new=Resolve-Example $changed
    Assert-Case 'Desativação por ID de termo padrão' ($null -eq $new.Error -and 'bom dia' -cnotin (From-Json $new.SnapshotJson).EffectiveConfiguration.GreetingTerms)
    $changed=Copy-Value $general; $changed.Terms=@($changed.Terms[0],$changed.Terms[0])
    Assert-Case 'ID duplicado na mesma camada rejeitado' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $changed.Terms[0].Mode='Regex'
    Assert-Case 'Regex arbitrária não habilitada nesta versão' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $badRule=Copy-Value $product.Rules[0]; $badRule.NoneOf=@('DemandDetected')
    $changed.Rules=@($badRule)
    Assert-Case 'Saudação sem proteções de referência rejeitada' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $badRule=Copy-Value $product.Rules[1]; $badRule.NoneOf=@('DemandDetected'); $changed.Rules=@($badRule)
    Assert-Case 'Condições contraditórias rejeitadas' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $badRule=Copy-Value $product.Rules[1]; $badRule.Result='Suppress'; $changed.Rules=@($badRule)
    Assert-Case 'Regra de supressão direta não aceita' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_LAYER')
    $changed=Copy-Value $general; $rule=Copy-Value $product.Rules[1]; $rule.Id='other-rule'; $changed.Rules=@($rule)
    Assert-Case 'Prioridade conflitante rejeitada' (Test-Failure (Resolve-Example $changed) 'TFI_CFG_CONFLICT')
    $changed=Copy-Value $general; $rule=Copy-Value $product.Rules[1]; $rule.AllOf=@(); $rule.AnyOf=@('DemandDetected','UrgencyDetected'); $changed.Rules=@($rule)
    $new=Resolve-Example $changed
    Assert-Case 'Condições alternativas e versão de regras' ($null -eq $new.Error -and (From-Json $new.SnapshotJson).RuleDigest -cne $s.RuleDigest)
    $changed=Copy-Value $general; $changed.RemoveRuleIds=@('greeting-unaddressed')
    $new=Resolve-Example $changed
    Assert-Case 'Remoção de regra por ID' ($null -eq $new.Error -and @((From-Json $new.SnapshotJson).Rules | Where-Object {$_.Definition.Id -ceq 'greeting-unaddressed'}).Count -eq 0)
    $changed=Copy-Value $general; $changed.Terms[0].Pattern='MARCADOR_PRIVADO_FICTICIO'; $changed.Terms[0].Mode='Invalid'
    $new=Resolve-Example $changed
    Assert-Case 'Falha sanitizada e sem snapshot parcial' ((Test-Failure $new 'TFI_CFG_LAYER') -and (To-Json $new) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO')
    $otherPort=Copy-Value $port; $otherPort.Capabilities.InstanceId='demo-02'
    $new=Resolve-Example -Port $otherPort
    Assert-Case 'Snapshot segregado por instância' ($null -eq $new.Error -and (From-Json $new.SnapshotJson).EffectiveConfiguration.ConfigurationVersion -cne $b.EffectiveConfiguration.ConfigurationVersion)
    $otherPort=Copy-Value $port; $otherPort.Capabilities.Availability='Unavailable'; $otherPort.Capabilities.CoverageStatus='Unavailable'
    $new=Resolve-Example -Port $otherPort
    Assert-Case 'Disponibilidade observada não altera configuração' ($new.SnapshotJson -ceq $base.SnapshotJson)
    Import-Module -Name (Join-Path $root $paths[4])
    Import-Module -Name (Join-Path $root $paths[6])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $s.ApplicationConfiguration -ChannelProfile $s.ChannelProfile -SourcePort $port -ReadBatch $reader -RequestedBatchSize 100
    Assert-Case 'Snapshot efetivo consumível por ENG-01 sem alteração do módulo' ($null -eq $batch.Error -and $batch.EffectiveBatchSize -eq 7 -and $batch.Events.Count -eq 7 -and $batch.Capabilities.InstanceId -ceq $s.EffectiveConfiguration.InstanceId)
    Write-Host ('STATUS: CONFIGURATION APROVADA — '+$script:passed+' casos.')
} finally { Remove-Module -Name TFI.Configuration,TFI.Collection,TFI.Source.Synthetic,TFI.Contracts -ErrorAction SilentlyContinue }
