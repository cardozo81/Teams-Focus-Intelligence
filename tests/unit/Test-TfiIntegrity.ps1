#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$paths=@(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'src/modules/TFI.Integrity/TFI.Integrity.psd1',
    'src/modules/TFI.Integrity/TFI.Integrity.psm1',
    'src/modules/TFI.Normalization/TFI.Normalization.psd1',
    'src/modules/TFI.Normalization/TFI.Normalization.psm1',
    'src/modules/TFI.Configuration/TFI.Configuration.psd1',
    'src/modules/TFI.Configuration/TFI.Configuration.psm1',
    'src/modules/TFI.Collection/TFI.Collection.psd1',
    'src/modules/TFI.Collection/TFI.Collection.psm1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1',
    'tests/unit/Test-TfiIntegrity.ps1'
)
foreach ($p in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $p),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: '+$p+' — '+(($errors | ForEach-Object {$_.ErrorId+':'+$_.Extent.StartLineNumber}) -join ';')) }
}
Write-Host ('APROVADO: sintaxe — '+$paths.Count+' arquivos.')
if (@(Get-Module -Name TFI.Integrity,TFI.Normalization,TFI.Configuration,TFI.Contracts,TFI.Collection,TFI.Source.Synthetic -All).Count -ne 0) { throw 'Execute em sessão limpa.' }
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
    return ($Result.State -ceq 'Error' -and $Result.Decisions -is [array] -and $Result.Decisions.Count -eq 0 -and $null -eq $Result.NextStateJson -and $null -ne $Result.Error -and $Result.Error.Code -ceq $Code -and (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Result.Error).IsValid)
}
function Test-Decision($Result,[string]$Decision,[string]$Reason) {
    return ($Result.State -ceq 'Available' -and $null -eq $Result.Error -and $Result.Decisions.Count -eq 1 -and
        $Result.Decisions[0].Decision.Decision -ceq $Decision -and $Result.Decisions[0].Decision.ReasonCode -ceq $Reason -and
        (TFI.Contracts\Test-TfiContract -Contract IntegrityDecision -Value $Result.Decisions[0].Decision).IsValid)
}
function Invoke-Example($Events=@($script:ev),$Prior=$null,$Limit=10000) {
    return (Resolve-TfiIntegrityBatch -CanonicalEvents $Events -StateJson $Prior -MaxTrackedDeliveries $Limit)
}
function New-Revision($Event,[int]$Revision,[string]$Kind,[string]$Delivery) {
    $v=Copy-Value $Event
    $v.EventRevision=$Revision; $v.EventKind=$Kind; $v.DeliveryId=$Delivery
    if ($Kind -ceq 'Deleted') { $v.Text=$null; $v.TextStatus='Unavailable' }
    elseif ($Kind -ceq 'Edited') { $v.Text='Revisão fictícia '+$Revision }
    return $v
}
try {
    $mod=Import-Module -Name (Join-Path $root $paths[2]) -PassThru
    Assert-Case 'Importação isolada' (@(Get-Module -Name TFI.Contracts,TFI.Normalization,TFI.Configuration,TFI.Collection,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($mod.Version -eq [version]'0.1.0' -and $mod.ExportedFunctions.Count -eq 1 -and $mod.ExportedFunctions.ContainsKey('Resolve-TfiIntegrityBatch'))
    Import-Module -Name (Join-Path $root $paths[0])
    Import-Module -Name (Join-Path $root $paths[4])
    Import-Module -Name (Join-Path $root $paths[6])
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
    $ev=$normalized.Events[0]; $before=To-Json $ev
    $r=Invoke-Example
    Assert-Case 'Primeira criação aceita com contrato v1' (Test-Decision $r 'Accepted' 'NewEvent')
    $initial=$r.NextStateJson; $s=From-Json $initial
    Assert-Case 'Estado mínimo por partição e revisão' ($s.StateVersion -ceq '1.0' -and $s.Partition.InstanceId -ceq $ev.InstanceId -and $s.Revisions.Count -eq 1 -and $s.Revisions[0].Applied -and $s.Revisions[0].DeliveryIds.Count -eq 1)
    Assert-Case 'Sem conteúdo original no estado ou decisão' ($initial -cnotmatch '"Text"\s*:' -and -not $initial.Contains($ev.Text) -and -not (To-Json $r.Decisions).Contains($ev.Text))
    Assert-Case 'Entrada preservada e execução determinística' ((To-Json $ev) -ceq $before -and (Invoke-Example).NextStateJson -ceq $initial)
    $r=Invoke-Example -Prior $initial
    Assert-Case 'Repetição de entrega idempotente' ((Test-Decision $r 'Duplicate' 'RepeatedDelivery') -and $r.NextStateJson -ceq $initial)
    $v=Copy-Value $ev; $v.DeliveryId='other-delivery'; $v.ObservedAtUtc='2026-12-02T12:00:01Z'; $v.ProcessedAtUtc='2026-12-02T12:02:00Z'
    $r=Invoke-Example -Events @($v) -Prior $initial
    Assert-Case 'Mesma revisão em nova entrega e horário de observação' ((Test-Decision $r 'Duplicate' 'RepeatedRevision') -and (From-Json $r.NextStateJson).Revisions[0].DeliveryIds.Count -eq 2)
    $v=Copy-Value $ev; $v.ProcessedAtUtc='2026-12-02T12:03:00Z'; $v.ConfigurationVersion='cfg-'+('a'*64); $v.ChannelProfileVersion='profile-next'
    $r=Invoke-Example -Events @($v) -Prior $initial
    Assert-Case 'Mudança de configuração não duplica comunicação' ((Test-Decision $r 'Duplicate' 'RepeatedDelivery') -and $r.NextStateJson -ceq $initial)
    $v=Copy-Value $ev; $v.OccurredAtUtc='2026-12-02T12:00:00.0000000Z'
    Assert-Case 'Representações UTC equivalentes não geram conflito' (Test-Decision (Invoke-Example -Events @($v) -Prior $initial) 'Duplicate' 'RepeatedDelivery')
    $v=Copy-Value $ev; $v.Text='MARCADOR_PRIVADO_FICTICIO'
    $r=Invoke-Example -Events @($v) -Prior $initial
    Assert-Case 'Mesmo ID de entrega com conteúdo diferente é conflito' ((Test-Decision $r 'Rejected' 'DeliveryConflict') -and $r.NextStateJson -ceq $initial)
    Assert-Case 'Conflito não retorna conteúdo original' ((To-Json $r) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO')
    $v.DeliveryId='conflicting-revision'
    Assert-Case 'Mesmo ID lógico e revisão com conteúdo diferente é conflito' (Test-Decision (Invoke-Example -Events @($v) -Prior $initial) 'Rejected' 'RevisionConflict')
    $v=Copy-Value $ev; $v.EventId='other-event'
    Assert-Case 'Colisão de entrega entre eventos rejeitada' (Test-Decision (Invoke-Example -Events @($v) -Prior $initial) 'Rejected' 'DeliveryConflict')
    $edit=New-Revision $ev 2 Edited 'delivery-edit'
    $edit.ConfigurationVersion='cfg-'+('b'*64)
    $r=Invoke-Example -Events @($edit) -Prior $initial
    Assert-Case 'Edição aceita como correção' (Test-Decision $r 'Correction' 'EditedRevision')
    Assert-Case 'Referência à revisão anterior e versão original' ($r.Decisions[0].Previous.EventRevision -eq 1 -and $r.Decisions[0].Previous.Applied -and $r.Decisions[0].Previous.ConfigurationVersion -ceq $ev.ConfigurationVersion)
    $edited=$r.NextStateJson
    $v=Copy-Value $ev; $v.DeliveryId='late-old'
    $r=Invoke-Example -Events @($v) -Prior $edited
    Assert-Case 'Revisão antiga já conhecida não substitui a atual' ((Test-Decision $r 'Duplicate' 'StaleRevision') -and $r.Decisions[0].Previous.EventRevision -eq 2)
    Assert-Case 'Repetição exata de entrega antiga continua duplicata' (Test-Decision (Invoke-Example -Prior $edited) 'Duplicate' 'RepeatedDelivery')
    $del=New-Revision $edit 3 Deleted 'delivery-delete'
    $r=Invoke-Example -Events @($del) -Prior $edited
    Assert-Case 'Exclusão produz correção sem apagar histórico' ((Test-Decision $r 'Correction' 'DeletedRevision') -and $r.Decisions[0].Previous.EventRevision -eq 2 -and (From-Json $r.NextStateJson).Revisions.Count -eq 3)
    $deleted=$r.NextStateJson
    $r=Invoke-Example -Events @($del) -Prior $deleted
    Assert-Case 'Repetição da exclusão idempotente' ((Test-Decision $r 'Duplicate' 'RepeatedDelivery') -and $r.NextStateJson -ceq $deleted)
    $v=New-Revision $ev 4 Edited 'after-delete'
    Assert-Case 'Revisão posterior à exclusão não ressuscita evento' (Test-Decision (Invoke-Example -Events @($v) -Prior $deleted) 'Rejected' 'AfterDeletion')
    $v=New-Revision $ev 3 Edited 'gap-edit'
    $r=Invoke-Example -Events @($v) -Prior $initial
    Assert-Case 'Lacuna de revisão explicitada' ((Test-Decision $r 'Correction' 'EditedRevisionGap') -and $r.Decisions[0].Previous.EventRevision -eq 1)
    $gap=$r.NextStateJson
    $v=New-Revision $ev 2 Edited 'gap-late'
    $r=Invoke-Example -Events @($v) -Prior $gap
    Assert-Case 'Revisão antiga inédita fica inconclusiva, sem aplicação' ((Test-Decision $r 'Inconclusive' 'UnseenStaleRevision') -and -not (From-Json $r.NextStateJson).Revisions[2].Applied)
    $v=New-Revision $ev 4 Deleted 'gap-delete'
    Assert-Case 'Lacuna de exclusão explicitada' (Test-Decision (Invoke-Example -Events @($v) -Prior $initial) 'Correction' 'DeletedRevisionGap')
    $r=Invoke-Example -Events @($edit)
    Assert-Case 'Edição órfã não cria contribuição' ((Test-Decision $r 'Inconclusive' 'MissingBaseline') -and -not (From-Json $r.NextStateJson).Revisions[0].Applied)
    $orphan=$r.NextStateJson
    Assert-Case 'Criação tardia após edição órfã não reverte marca de revisão' (Test-Decision (Invoke-Example -Prior $orphan) 'Inconclusive' 'UnseenStaleRevision')
    Assert-Case 'Exclusão órfã continua inconclusiva' (Test-Decision (Invoke-Example -Events @($del) -Prior $orphan) 'Inconclusive' 'MissingBaseline')
    $r=Invoke-Example -Events @($del)
    Assert-Case 'Exclusão como primeiro evento preserva marcador sem contribuição' ((Test-Decision $r 'Inconclusive' 'MissingBaseline') -and (From-Json $r.NextStateJson).Revisions[0].EventKind -ceq 'Deleted')
    $v=New-Revision $ev 2 Created 'invalid-kind'
    Assert-Case 'Criação em revisão superior a um rejeitada' (Test-Decision (Invoke-Example -Events @($v)) 'Rejected' 'InvalidRevisionKind')
    $v=New-Revision $ev 1 Edited 'invalid-edit'
    Assert-Case 'Edição na revisão um rejeitada' (Test-Decision (Invoke-Example -Events @($v)) 'Rejected' 'InvalidRevisionKind')
    $v=New-Revision $ev 2 Edited 'wrong-conversation'; $v.ConversationId='other-conversation'
    Assert-Case 'Conflito de conversa conhecida rejeitado' (Test-Decision (Invoke-Example -Events @($v) -Prior $initial) 'Rejected' 'IdentityConflict')
    $v=New-Revision $ev 2 Edited 'unknown-conversation'; $v.ConversationId=$null; $v.Direction='Unknown'; $v.ConversationKind='Unknown'
    $r=Invoke-Example -Events @($v) -Prior $initial
    Assert-Case 'Informação desconhecida não é conflito por si só' (Test-Decision $r 'Correction' 'EditedRevision')
    $v=New-Revision $ev 3 Edited 'wrong-direction'; $v.Direction='Sent'
    Assert-Case 'Identidade conhecida anterior preservada apesar de lacuna' (Test-Decision (Invoke-Example -Events @($v) -Prior $r.NextStateJson) 'Rejected' 'IdentityConflict')
    $v=Copy-Value $ev; $v.InstanceId='other-instance'
    Assert-Case 'Instância distinta aceita em estado separado' (Test-Decision (Invoke-Example -Events @($v)) 'Accepted' 'NewEvent')
    Assert-Case 'Estado de outra instância rejeitado' (Test-Failure (Invoke-Example -Events @($v) -Prior $initial) 'TFI_INT_LINEAGE')
    Assert-Case 'Lote com instâncias misturadas rejeitado integralmente' (Test-Failure (Invoke-Example -Events @($ev,$v)) 'TFI_INT_LINEAGE')
    $v=Copy-Value $ev; $v.SourceAdapterVersion='0.2.0'
    Assert-Case 'Troca de versão de adaptador exige migração explícita' (Test-Failure (Invoke-Example -Events @($v) -Prior $initial) 'TFI_INT_LINEAGE')
    $v=Copy-Value $ev; $v.ConfigurationVersion='cfg-'+('a'*64)
    Assert-Case 'Lote com snapshots misturados rejeitado' (Test-Failure (Invoke-Example -Events @($ev,$v)) 'TFI_INT_LINEAGE')
    $v=Copy-Value $ev; $v.SourceMode='Real'; $v.ClientSurface='WindowsDesktop'
    Assert-Case 'Evento real bloqueado' (Test-Failure (Invoke-Example -Events @($v)) 'TFI_INT_POLICY')
    $v=Copy-Value $ev; $v.PolicyVersion='other-policy'
    Assert-Case 'Política fora da PoC bloqueada' (Test-Failure (Invoke-Example -Events @($v)) 'TFI_INT_POLICY')
    $v=Copy-Value $ev; $v.ProcessedAtUtc='2026-12-02T11:59:59Z'
    Assert-Case 'Processamento anterior à observação rejeitado' (Test-Failure (Invoke-Example -Events @($v)) 'TFI_INT_TIME')
    $v=Copy-Value $ev; $v.Text=$null
    Assert-Case 'Contrato inválido impede qualquer decisão parcial' (Test-Failure (Invoke-Example -Events @($ev,$v)) 'TFI_INT_CONTRACT')
    Assert-Case 'Estado JSON inválido rejeitado' (Test-Failure (Invoke-Example -Prior '{') 'TFI_INT_STATE')
    $s=From-Json $initial; $s.Revisions[0] | Add-Member -NotePropertyName Text -NotePropertyValue 'MARCADOR_PRIVADO_FICTICIO'
    $r=Invoke-Example -Prior (To-Json $s)
    Assert-Case 'Estado com campo bruto rejeitado e erro sanitizado' ((Test-Failure $r 'TFI_INT_STATE') -and (To-Json $r) -cnotmatch 'MARCADOR_PRIVADO_FICTICIO')
    $s=From-Json $initial; $s.Revisions[0].DeliveryIds+=@($ev.DeliveryId)
    Assert-Case 'Estado com entrega duplicada rejeitado' (Test-Failure (Invoke-Example -Prior (To-Json $s)) 'TFI_INT_STATE')
    $s=From-Json $initial; $s.Revisions+=@((Copy-Value $s.Revisions[0]))
    Assert-Case 'Estado com revisão duplicada rejeitado' (Test-Failure (Invoke-Example -Prior (To-Json $s)) 'TFI_INT_STATE')
    $s=From-Json $initial; $s.Revisions[0].Fingerprint='invalid'
    Assert-Case 'Fingerprint inválido rejeitado' (Test-Failure (Invoke-Example -Prior (To-Json $s)) 'TFI_INT_STATE')
    $s=From-Json $initial; $s.Revisions[0].Applied=$false
    Assert-Case 'Marca de aplicação incompatível com a sequência rejeitada' (Test-Failure (Invoke-Example -Prior (To-Json $s)) 'TFI_INT_STATE')
    $s=From-Json $deleted; $bad=Copy-Value $s.Revisions[1]; $bad.EventRevision=4; $bad.DeliveryIds=@('invalid-after-deletion'); $s.Revisions+=@($bad)
    Assert-Case 'Estado com revisão superior após exclusão rejeitado' (Test-Failure (Invoke-Example -Prior (To-Json $s)) 'TFI_INT_STATE')
    Assert-Case 'Limite inválido rejeitado' (Test-Failure (Invoke-Example -Limit 10001) 'TFI_INT_LIMIT')
    Assert-Case 'Lote vazio rejeitado' (Test-Failure (Invoke-Example -Events @()) 'TFI_INT_LIMIT')
    $v=Copy-Value $ev; $v.EventId='event-new'; $v.DeliveryId='delivery-new'
    $r=Invoke-Example -Events @($ev,$v) -Limit 1
    Assert-Case 'Excesso de capacidade não retorna estado parcial' (Test-Failure $r 'TFI_INT_LIMIT')
    $r=Invoke-Example -Prior $initial -Limit 1
    Assert-Case 'Duplicata conhecida aceita no limite sem crescimento' ((Test-Decision $r 'Duplicate' 'RepeatedDelivery') -and $r.NextStateJson -ceq $initial)
    $v=Copy-Value $ev; $v.DeliveryId='new-same-revision'
    Assert-Case 'Nova entrega da mesma revisão respeita limite' (Test-Failure (Invoke-Example -Events @($v) -Prior $initial -Limit 1) 'TFI_INT_LIMIT')
    $v=Copy-Value $ev; $v.EventId=$ev.EventId.ToUpperInvariant(); $v.DeliveryId='case-delivery'
    $r=Invoke-Example -Events @($v) -Prior $initial
    Assert-Case 'IDs distintos por caixa não são fundidos' (Test-Decision $r 'Accepted' 'NewEvent')
    # Integração: composição explícita, mesmo snapshot e cursor somente após aceitação do lote.
    Import-Module -Name (Join-Path $root $paths[8])
    Import-Module -Name (Join-Path $root $paths[10])
    $readerCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $reader={param($cursor,$size) & $readerCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cursor=''; $ledger=$null; $decisions=[Collections.Generic.List[object]]::new(); $canonical=[Collections.Generic.List[object]]::new(); $outages=0; $complete=$false
    for ($i=0;$i -lt 100;$i++) {
        $batch=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration $snapshot.ApplicationConfiguration -ChannelProfile $snapshot.ChannelProfile -SourcePort $port -ReadBatch $reader -Cursor $cursor -RequestedBatchSize 7
        if ($null -ne $batch.Error) { throw ('Falha de coleta: '+$batch.Error.Code) }
        if ($batch.State -ceq 'Unavailable') { $outages++ }
        if ($batch.Events.Count -gt 0) {
            $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $batch.Events -SourceCapabilities $batch.Capabilities -SnapshotJson $resolved.SnapshotJson -ProcessedAtUtc $processed
            if ($null -ne $norm.Error) { throw ('Falha de normalização: '+$norm.Error.Code) }
            $r=Resolve-TfiIntegrityBatch -CanonicalEvents $norm.Events -StateJson $ledger
            if ($null -ne $r.Error) { throw ('Falha de integridade: '+$r.Error.Code) }
            foreach ($d in $r.Decisions) {
                if ($d.Decision.Decision -cin @('Rejected','Inconclusive')) { throw ('Decisão inesperada: '+$d.Decision.ReasonCode) }
                $decisions.Add($d)
            }
            foreach ($e in $norm.Events) { $canonical.Add($e) }
            $ledger=$r.NextStateJson
        }
        $cursor=$batch.NextCursor
        if ($batch.IsComplete) { $complete=$true; break }
    }
    $s=From-Json $ledger
    Assert-Case 'Integração completa com quatro motores e duas interrupções' ($complete -and $decisions.Count -eq 37 -and $outages -eq 2)
    Assert-Case 'Reconciliação: 34 aceitas, duas correções, uma duplicata' (@($decisions.ToArray() | Where-Object {$_.Decision.Decision -ceq 'Accepted'}).Count -eq 34 -and @($decisions.ToArray() | Where-Object {$_.Decision.Decision -ceq 'Correction'}).Count -eq 2 -and @($decisions.ToArray() | Where-Object {$_.Decision.Decision -ceq 'Duplicate'}).Count -eq 1)
    Assert-Case '36 revisões e 36 entregas distintas' ($s.Revisions.Count -eq 36 -and @($s.Revisions | ForEach-Object {$_.DeliveryIds}).Count -eq 36)
    $heads=@($s.Revisions | Group-Object EventId | ForEach-Object {$_.Group | Sort-Object EventRevision -Descending | Select-Object -First 1})
    Assert-Case '34 identidades lógicas, 33 não excluídas e uma excluída' ($heads.Count -eq 34 -and @($heads | Where-Object {$_.EventKind -ceq 'Deleted'}).Count -eq 1 -and @($heads | Where-Object {$_.EventKind -cne 'Deleted'}).Count -eq 33)
    $replay=Resolve-TfiIntegrityBatch -CanonicalEvents $canonical.ToArray() -StateJson $ledger
    Assert-Case 'Reexecução completa sem reaplicação ou crescimento de estado' ($null -eq $replay.Error -and $replay.Decisions.Count -eq 37 -and @($replay.Decisions | Where-Object {$_.Decision.Decision -cne 'Duplicate'}).Count -eq 0 -and $replay.NextStateJson -ceq $ledger)
    $one=Resolve-TfiIntegrityBatch -CanonicalEvents $canonical.ToArray()
    Assert-Case 'Resultado independente do particionamento em lotes' ($null -eq $one.Error -and $one.NextStateJson -ceq $ledger -and (To-Json $one.Decisions) -ceq (To-Json $decisions.ToArray()))
    Remove-Module -Name TFI.Integrity
    Import-Module -Name (Join-Path $root $paths[2])
    $replay=Resolve-TfiIntegrityBatch -CanonicalEvents $canonical.ToArray() -StateJson $ledger
    Assert-Case 'Retomada após reimportação sem estado oculto' ($null -eq $replay.Error -and $replay.NextStateJson -ceq $ledger -and @($replay.Decisions | Where-Object {$_.Decision.Decision -cne 'Duplicate'}).Count -eq 0)
    Write-Host ('STATUS: INTEGRITY APROVADA — '+$script:passed+' casos.')
} finally { Remove-Module -Name TFI.Integrity,TFI.Normalization,TFI.Configuration,TFI.Collection,TFI.Source.Synthetic,TFI.Contracts -ErrorAction SilentlyContinue }
