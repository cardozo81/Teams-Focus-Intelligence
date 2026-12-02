#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$paths=@(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'src/modules/TFI.Normalization/TFI.Normalization.psd1',
    'src/modules/TFI.Normalization/TFI.Normalization.psm1',
    'src/modules/TFI.Configuration/TFI.Configuration.psd1',
    'src/modules/TFI.Configuration/TFI.Configuration.psm1',
    'src/modules/TFI.Collection/TFI.Collection.psd1',
    'src/modules/TFI.Collection/TFI.Collection.psm1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1',
    'tests/unit/Test-TfiNormalization.ps1'
)
foreach ($p in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $p),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: '+$p+' — '+(($errors | ForEach-Object {$_.ErrorId+':'+$_.Extent.StartLineNumber}) -join ';')) }
}
Write-Host ('APROVADO: sintaxe — '+$paths.Count+' arquivos.')
if (@(Get-Module -Name TFI.Normalization,TFI.Configuration,TFI.Contracts,TFI.Collection,TFI.Source.Synthetic -All).Count -ne 0) { throw 'Execute em sessão limpa.' }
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
function To-Json($Value) { return (ConvertTo-Json -InputObject $Value -Depth 16 -Compress) }
function Read-Fixture([string]$Path) { return (From-Json ([Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes((Join-Path $root $Path))))) }
function Copy-Value($Value) { return (From-Json (To-Json $Value)) }
function Test-Failure($Result,[string]$Code) {
    return ($Result.State -ceq 'Error' -and $Result.Events -is [array] -and $Result.Events.Count -eq 0 -and $null -ne $Result.Error -and $Result.Error.Code -ceq $Code -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Result.Error).IsValid)
}
function Normalize-Example($Events=@($script:sourceEvent),$Capabilities=$script:cap,$Json=$script:json,$At=$script:processed) {
    return (ConvertTo-TfiCanonicalBatch -SourceEvents $Events -SourceCapabilities $Capabilities -SnapshotJson $Json -ProcessedAtUtc $At)
}
function Resolve-Example($General=$script:general,$Channel=$script:channel,$Port=$script:port,$Profile=$script:profile) {
    return (Resolve-TfiConfiguration -ApplicationConfiguration $script:app -ChannelProfile $Profile -SourcePort $Port -ProductDefaults $script:product -ChannelDefaults $script:channelDefault -UserGeneral $General -UserChannel $Channel -AsOfUtc '2026-12-02T12:00:00Z')
}
function Set-TestSnapshotVersion($Snapshot) {
    $Snapshot.EffectiveConfiguration.ConfigurationVersion='pending'
    $Snapshot.ApplicationConfiguration.ConfigurationVersion='pending'
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $hash=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes((To-Json $Snapshot)))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
    $Snapshot.EffectiveConfiguration.ConfigurationVersion='cfg-'+$hash
    $Snapshot.ApplicationConfiguration.ConfigurationVersion='cfg-'+$hash
    return (To-Json $Snapshot)
}
function Test-Preserved($Source,$Canonical) {
    foreach ($p in $Source.PSObject.Properties) {
        if ($p.Value -is [string]) { if (-not [string]::Equals($p.Value,[string]$Canonical.($p.Name),[StringComparison]::Ordinal)) { return $false } }
        elseif ($p.Value -cne $Canonical.($p.Name)) { return $false }
    }
    return $true
}
try {
    $mod=Import-Module -Name (Join-Path $root $paths[2]) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.Contracts,TFI.Configuration,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 1 -and $mod.ExportedFunctions.ContainsKey('ConvertTo-TfiCanonicalBatch'))
    Import-Module -Name (Join-Path $root $paths[0])
    Import-Module -Name (Join-Path $root $paths[4])
    $app=Read-Fixture 'config/application.example.json'
    $profile=Read-Fixture 'config/channel-profiles/teams.synthetic.json'
    $fixtures=Read-Fixture 'contracts/v1/examples/synthetic-contracts.json'
    $sourceEvent=Copy-Value $fixtures.SourceEvent
    $cap=Copy-Value $fixtures.SourceCapabilities
    $cap.SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
    $cap.CoverageStatus='Known'
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=(Copy-Value $cap)}
    $port.Capabilities.Availability='Unknown'; $port.Capabilities.CoverageStatus='Unknown'
    $product=Read-Fixture 'config/dictionaries/product.default.json'
    $channelDefault=Read-Fixture 'config/dictionaries/teams.default.json'
    $general=Read-Fixture 'config/dictionaries/personal.general.example.json'
    $channel=Read-Fixture 'config/dictionaries/personal.teams.example.json'
    $resolved=Resolve-Example
    if ($null -ne $resolved.Error) { throw ('Falha na resolução de teste: '+$resolved.Error.Code) }
    $json=$resolved.SnapshotJson; $snapshot=From-Json $json
    $processed='2026-12-02T12:01:00Z'
    $before=To-Json @($sourceEvent,$cap,$port,$app,$profile)
    $r=Normalize-Example
    if ($null -ne $r.Error) { throw ('Falha na normalização inicial: '+$r.Error.Code) }
    Assert-Case 'Lote unitário aceito' ($r.State -ceq 'Available' -and $r.Events -is [array] -and $r.Events.Count -eq 1)
    $e=$r.Events[0]
    Assert-Case 'Contrato CanonicalEvent v1' ((TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $e).IsValid -and @($e.PSObject.Properties).Count -eq 23)
    Assert-Case 'Preservação integral de campos da fonte' (Test-Preserved $sourceEvent $e)
    Assert-Case 'Versões efetivas associadas ao evento' ($e.PolicyVersion -ceq $snapshot.EffectiveConfiguration.PolicyVersion -and $e.ConfigurationVersion -ceq $snapshot.EffectiveConfiguration.ConfigurationVersion -and $e.ChannelProfileVersion -ceq $snapshot.EffectiveConfiguration.ChannelProfileVersion)
    Assert-Case 'Ocorrência, observação e processamento distintos quando aplicável' ($e.OccurredAtUtc -ceq $sourceEvent.OccurredAtUtc -and $e.ObservedAtUtc -ceq $sourceEvent.ObservedAtUtc -and $e.ProcessedAtUtc -ceq '2026-12-02T12:01:00.0000000Z')
    Assert-Case 'Determinismo para entradas e relógio idênticos' ((To-Json (Normalize-Example)) -ceq (To-Json $r))
    Assert-Case 'Objetos de entrada preservados' ((To-Json @($sourceEvent,$cap,$port,$app,$profile)) -ceq $before -and $json -ceq $resolved.SnapshotJson)
    $e.Text='alteração fictícia na saída'
    Assert-Case 'Saída destacada da entrada' ($sourceEvent.Text -cne $e.Text)
    $v=Copy-Value $sourceEvent; $v.OccurredAtUtc=$null
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Ocorrência desconhecida permanece nula' ($null -eq $r.Error -and $null -eq $r.Events[0].OccurredAtUtc)
    $v=Copy-Value $sourceEvent; $v.Direction='Unknown'; $v.ConversationKind='Unknown'; $v.ConversationId=$null; $v.FormalMention='Unknown'
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Direção, conversa e menção desconhecidas preservadas' ($null -eq $r.Error -and (Test-Preserved $v $r.Events[0]))
    $v=Copy-Value $sourceEvent; $v.TextStatus='Unsupported'; $v.Text=$null; $v.FormalMention='Unsupported'
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Campos não suportados não viram ausência confirmada' ($null -eq $r.Error -and (Test-Preserved $v $r.Events[0]))
    $v=Copy-Value $sourceEvent; $v.TextStatus='Unavailable'; $v.Text=$null
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Texto indisponível permanece nulo' ($null -eq $r.Error -and $r.Events[0].TextStatus -ceq 'Unavailable' -and $null -eq $r.Events[0].Text)
    $v=Copy-Value $sourceEvent; $v.TextStatus='Unknown'; $v.Text=$null
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Texto desconhecido permanece distinto de indisponível' ($null -eq $r.Error -and $r.Events[0].TextStatus -ceq 'Unknown' -and $null -eq $r.Events[0].Text)
    $v=Copy-Value $sourceEvent; $v.Text='@PessoaTeste, Bom dia! ação — 漢字 😀 '+[char]0x0061+[char]0x0303; $v.FormalMention='No'
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Unicode, pontuação e menção textual não reinterpretados' ($null -eq $r.Error -and (Test-Preserved $v $r.Events[0]))
    $v=Copy-Value $sourceEvent; $v.EventRevision=2; $v.EventKind='Edited'; $v.DeliveryId='delivery-edit'; $v.Text='Revisão fictícia.'
    $d=Copy-Value $v; $d.EventRevision=3; $d.EventKind='Deleted'; $d.DeliveryId='delivery-delete'; $d.TextStatus='Unavailable'; $d.Text=$null
    $r=Normalize-Example -Events @($sourceEvent,$v,$d,$sourceEvent)
    Assert-Case 'Criação, edição, exclusão e duplicata preservadas em ordem' ($null -eq $r.Error -and $r.Events.Count -eq 4 -and $r.Events[1].EventRevision -eq 2 -and $r.Events[2].EventKind -ceq 'Deleted' -and $null -eq $r.Events[2].Text -and $r.Events[3].DeliveryId -ceq $sourceEvent.DeliveryId)
    $v=Copy-Value $sourceEvent; $v.OccurredAtUtc='2026-12-02T11:59:59Z'; $v.ObservedAtUtc='2026-12-02T12:00:01Z'; $v.DeliveryId='delivery-late'
    $r=Normalize-Example -Events @($sourceEvent,$v)
    Assert-Case 'Evento fora de ordem não reordenado' ($null -eq $r.Error -and $r.Events[1].OccurredAtUtc -ceq $v.OccurredAtUtc)
    $v=Copy-Value $sourceEvent; $v.OccurredAtUtc='2026-12-02T12:00:00.1234567Z'
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Precisão de data original preservada' ($null -eq $r.Error -and $r.Events[0].OccurredAtUtc -ceq $v.OccurredAtUtc)
    $v=Copy-Value $sourceEvent; $v.ObservedAtUtc=[datetime]::new(2026,12,2,12,0,0,[DateTimeKind]::Utc)
    $r=Normalize-Example -Events @($v)
    Assert-Case 'DateTime UTC representado como texto canônico' ($null -eq $r.Error -and $r.Events[0].ObservedAtUtc -ceq '2026-12-02T12:00:00.0000000Z')
    Assert-Case 'Hora de processamento anterior à observação rejeitada' (Test-Failure (Normalize-Example -At '2026-12-02T11:59:59Z') 'TFI_NRM_TIME')
    Assert-Case 'Hora sem UTC rejeitada' (Test-Failure (Normalize-Example -At '2026-12-02T12:01:00') 'TFI_NRM_TIME')
    Assert-Case 'Snapshot ainda não vigente rejeitado' (Test-Failure (Normalize-Example -At '2025-12-31T23:59:59Z') 'TFI_NRM_VIGENCY')
    $g=Copy-Value $general; $g.EffectiveUntilUtc=$processed
    $other=Resolve-Example -General $g
    if ($null -ne $other.Error) { throw 'Falha no cenário de vigência.' }
    Assert-Case 'Fim de vigência exclusivo rejeitado' (Test-Failure (Normalize-Example -Json $other.SnapshotJson) 'TFI_NRM_VIGENCY')
    Assert-Case 'Lote vazio não é evento normalizável' (Test-Failure (Normalize-Example -Events @()) 'TFI_NRM_BATCH')
    Assert-Case 'Lote acima do teto efetivo rejeitado' (Test-Failure (Normalize-Example -Events (@($sourceEvent)*8)) 'TFI_NRM_BATCH')
    Assert-Case 'JSON inválido rejeitado' (Test-Failure (Normalize-Example -Json '{') 'TFI_NRM_SNAPSHOT')
    Assert-Case 'Snapshot com alteração de conteúdo sem nova versão rejeitado' (Test-Failure (Normalize-Example -Json ($json.Replace('Projeto Alfa','Projeto Beta'))) 'TFI_NRM_SNAPSHOT')
    $bad=From-Json $json; $bad.ApplicationConfiguration.ConfigurationVersion='cfg-'+('0'*64)
    Assert-Case 'Versões divergentes rejeitadas' (Test-Failure (Normalize-Example -Json (To-Json $bad)) 'TFI_NRM_SNAPSHOT')
    $bad=From-Json $json; $bad.EffectiveConfiguration.PolicyVersion='unauthorized'
    Assert-Case 'Política não autorizada rejeitada mesmo com hash recalculado' (Test-Failure (Normalize-Example -Json (Set-TestSnapshotVersion $bad)) 'TFI_NRM_POLICY')
    $bad=From-Json $json; $bad.EffectiveConfiguration.AiEnabled=$true
    Assert-Case 'IA bloqueada mesmo com hash recalculado' (Test-Failure (Normalize-Example -Json (Set-TestSnapshotVersion $bad)) 'TFI_NRM_POLICY')
    $bad=From-Json $json; $bad.ChannelProfile.Enabled=$false
    Assert-Case 'Perfil desabilitado bloqueado mesmo com hash recalculado' (Test-Failure (Normalize-Example -Json (Set-TestSnapshotVersion $bad)) 'TFI_NRM_POLICY')
    $bad=Copy-Value $cap; $bad.InstanceId='other'
    Assert-Case 'Instância da capacidade divergente rejeitada' (Test-Failure (Normalize-Example -Capabilities $bad) 'TFI_NRM_LINEAGE')
    $bad=Copy-Value $cap; $bad.ReadOnly=$false
    Assert-Case 'Capacidade com escrita rejeitada' (Test-Failure (Normalize-Example -Capabilities $bad) 'TFI_NRM_CONTRACT')
    $bad=Copy-Value $cap; $bad.Availability='Unavailable'; $bad.CoverageStatus='Unavailable'
    Assert-Case 'Indisponibilidade não produz eventos' (Test-Failure (Normalize-Example -Capabilities $bad) 'TFI_NRM_POLICY')
    $bad=Copy-Value $cap; $bad.SupportedFields+=@('UnexpectedField')
    Assert-Case 'Ampliação de capacidades não declarada rejeitada' (Test-Failure (Normalize-Example -Capabilities $bad) 'TFI_NRM_CAPABILITY')
    $bad=Copy-Value $cap; $bad.SupportedFields=@($bad.SupportedFields | Where-Object {$_ -cne 'FormalMention'})
    Assert-Case 'Menção confirmada sem capacidade rejeitada' (Test-Failure (Normalize-Example -Capabilities $bad) 'TFI_NRM_CAPABILITY')
    $v=Copy-Value $sourceEvent; $v.FormalMention='Unsupported'
    $r=Normalize-Example -Events @($v) -Capabilities $bad
    Assert-Case 'Menção não suportada sem capacidade aceita' ($null -eq $r.Error -and $r.Events[0].FormalMention -ceq 'Unsupported')
    $bad=Copy-Value $cap; $bad.ObservableEventKinds=@('Created')
    $v=Copy-Value $sourceEvent; $v.EventRevision=2; $v.EventKind='Edited'
    Assert-Case 'Tipo de evento não observável rejeitado' (Test-Failure (Normalize-Example -Events @($v) -Capabilities $bad) 'TFI_NRM_CAPABILITY')
    $v=Copy-Value $sourceEvent; $v.SourceMode='Real'; $v.ClientSurface='WindowsDesktop'
    Assert-Case 'Evento real não atravessa fronteira sintética' (Test-Failure (Normalize-Example -Events @($v)) 'TFI_NRM_LINEAGE')
    $v=Copy-Value $sourceEvent; $v.SourceAdapterVersion='9.0'
    Assert-Case 'Versão do adaptador divergente rejeitada' (Test-Failure (Normalize-Example -Events @($v)) 'TFI_NRM_LINEAGE')
    $v=Copy-Value $sourceEvent; $v.InstanceId='other'
    Assert-Case 'Falha em segundo evento rejeita lote integral' (Test-Failure (Normalize-Example -Events @($sourceEvent,$v)) 'TFI_NRM_LINEAGE')
    $v=Copy-Value $sourceEvent; $v.Text=$null
    Assert-Case 'Inconsistência entre conteúdo e estado rejeitada' (Test-Failure (Normalize-Example -Events @($v)) 'TFI_NRM_CONTRACT')
    $v=Copy-Value $sourceEvent; $v.Text='MARCADOR_PRIVADO_FICTICIO'; $v | Add-Member -NotePropertyName Unexpected -NotePropertyValue 'MARCADOR_PRIVADO_FICTICIO'
    $r=Normalize-Example -Events @($v)
    Assert-Case 'Campo extra rejeitado e erro sanitizado' ((Test-Failure $r 'TFI_NRM_CONTRACT') -and (To-Json $r) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO')
    $p=Copy-Value $profile; $p.SupportedConversationKinds=@('Group')
    $other=Resolve-Example -Profile $p
    if ($null -ne $other.Error) { throw 'Falha no cenário de perfil limitado.' }
    Assert-Case 'Conversa fora do perfil rejeitada' (Test-Failure (Normalize-Example -Json $other.SnapshotJson) 'TFI_NRM_CAPABILITY')
    $g=Copy-Value $general; $g.Terms[0].Pattern='Outra Pessoa Fictícia'
    $other=Resolve-Example -General $g
    if ($null -ne $other.Error) { throw 'Falha no cenário de nova versão.' }
    $r=Normalize-Example -Json $other.SnapshotJson
    Assert-Case 'Nova configuração altera versão, não conteúdo da fonte' ($null -eq $r.Error -and $r.Events[0].ConfigurationVersion -cne $snapshot.EffectiveConfiguration.ConfigurationVersion -and (Test-Preserved $sourceEvent $r.Events[0]))
    Import-Module -Name (Join-Path $root $paths[6])
    Import-Module -Name (Join-Path $root $paths[8])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cursor=''; $events=[Collections.Generic.List[object]]::new(); $outages=0; $complete=$false; $preserved=$true
    for ($i=0;$i -lt 100;$i++) {
        $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $snapshot.ApplicationConfiguration -ChannelProfile $snapshot.ChannelProfile -SourcePort $port -ReadBatch $reader -Cursor $cursor -RequestedBatchSize 7
        if ($null -ne $batch.Error) { throw ('Falha de coleta: '+$batch.Error.Code) }
        if ($batch.State -ceq 'Unavailable') { $outages++ }
        if ($batch.Events.Count -gt 0) {
            $r=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $json -ProcessedAtUtc $processed
            if ($null -ne $r.Error) { throw ('Falha de normalização integrada: '+$r.Error.Code) }
            if ($r.Events.Count -ne $batch.Events.Count) { throw 'Contagem divergente no lote.' }
            for ($j=0;$j -lt $r.Events.Count;$j++) {
                $v=$r.Events[$j]
                if (-not (Test-Preserved $batch.Events[$j] $v) -or $v.ConfigurationVersion -cne $snapshot.EffectiveConfiguration.ConfigurationVersion -or -not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $v).IsValid) { $preserved=$false }
                $events.Add($v)
            }
        }
        $cursor=$batch.NextCursor
        if ($batch.IsComplete) { $complete=$true; break }
    }
    Assert-Case 'Integração ENG-04, ENG-01 e ENG-02 com 37 entregas e duas interrupções' ($complete -and $events.Count -eq 37 -and $outages -eq 2)
    Assert-Case 'Todos os eventos canônicos integrados preservam campos e versões' $preserved
    Assert-Case '36 entregas distintas e 34 eventos lógicos sem deduplicação' (@($events.ToArray().DeliveryId | Select-Object -Unique).Count -eq 36 -and @($events.ToArray().EventId | Select-Object -Unique).Count -eq 34)
    Assert-Case 'Revisões de nível 2 e exclusão preservadas' (@($events.ToArray() | Where-Object {$_.EventRevision -eq 2}).Count -eq 2 -and @($events.ToArray() | Where-Object {$_.EventKind -ceq 'Deleted' -and $null -eq $_.Text}).Count -eq 1)
    Assert-Case 'Desconhecido e indisponível preservados na sequência' (@($events.ToArray() | Where-Object {$null -eq $_.OccurredAtUtc}).Count -eq 1 -and @($events.ToArray() | Where-Object {$_.TextStatus -ceq 'Unavailable'}).Count -eq 2)
    Write-Host ('STATUS: NORMALIZATION APROVADA — '+$script:passed+' casos.')
} finally { Remove-Module -Name TFI.Normalization,TFI.Configuration,TFI.Collection,TFI.Source.Synthetic,TFI.Contracts -ErrorAction SilentlyContinue }
