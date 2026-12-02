#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$paths=@(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'src/modules/TFI.Collection/TFI.Collection.psd1',
    'src/modules/TFI.Collection/TFI.Collection.psm1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1',
    'tests/unit/Test-TfiCollection.ps1'
)
foreach ($path in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: ' + $path + ' — ' + (($errors | ForEach-Object {$_.ErrorId + ':' + $_.Extent.StartLineNumber}) -join ';')) }
}
Write-Host ('APROVADO: sintaxe — ' + $paths.Count + ' arquivos.')
if (@(Get-Module -Name TFI.Collection,TFI.Contracts,TFI.Source.Synthetic -All).Count -ne 0) { throw 'Execute em uma sessão PowerShell limpa.' }
$script:passed=0
function Assert-Case([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('REPROVADO: ' + $Name) }
    $script:passed++
    Write-Host ('APROVADO: ' + $Name)
}
function Read-Json([string]$Path) {
    $s=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes((Join-Path $root $Path)))
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { return (ConvertFrom-Json -InputObject $s -DateKind String) }
    return (ConvertFrom-Json -InputObject $s)
}
function Get-Json($Value) { return (ConvertTo-Json -InputObject $Value -Depth 16 -Compress) }
function Copy-Value($Value) {
    $s=Get-Json $Value
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { return (ConvertFrom-Json -InputObject $s -DateKind String) }
    return (ConvertFrom-Json -InputObject $s)
}
function New-Port($Capability,[int]$Max=100) {
    return [pscustomobject]@{PortVersion='1.0';MaxBatchSize=$Max;Capabilities=(Copy-Value $Capability)}
}
function New-MockBatch($Capability,$Event) {
    $cap=Copy-Value $Capability
    $cap.Availability='Available'; $cap.CoverageStatus='Known'
    return [pscustomobject]@{State='Completed';Capabilities=$cap;Events=@((Copy-Value $Event));NextCursor='mock-next';IsComplete=$true;Error=$null}
}
function Test-Error($Result,[string]$Code) {
    return ($Result.State -ceq 'Error' -and $Result.Events.Count -eq 0 -and $null -eq $Result.Capabilities -and
        $null -eq $Result.NextCursor -and -not $Result.IsComplete -and $null -eq $Result.EffectiveBatchSize -and
        $null -ne $Result.Error -and $Result.Error.Code -ceq $Code -and
        (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $Result.Error).IsValid)
}
try {
    $collection=Import-Module -Name (Join-Path $root $paths[2]) -PassThru
    Assert-Case 'Importação isolada, sem adaptador ou contrato carregado' (@(Get-Module -Name TFI.Contracts,TFI.Source.Synthetic -All).Count -eq 0)
    Assert-Case 'Versão e exportação explícita' ($collection.Version -eq [version]'0.1.0' -and $collection.ExportedFunctions.Count -eq 1 -and $collection.ExportedFunctions.ContainsKey('Get-TfiCollectionBatch'))
    Import-Module -Name (Join-Path $root $paths[0])
    $app=Read-Json 'config/application.example.json'
    $profile=Read-Json 'config/channel-profiles/teams.synthetic.json'
    $fixtures=Read-Json 'contracts/v1/examples/synthetic-contracts.json'
    $cap=Copy-Value $fixtures.SourceCapabilities
    $cap.SourceAdapterId='MockPort'; $cap.InstanceId='mock-01'
    $cap.Availability='Unknown'; $cap.CoverageStatus='Unknown'
    $event=Copy-Value $fixtures.SourceEvent
    $event.SourceAdapterId='MockPort'; $event.InstanceId='mock-01'
    $port=New-Port $cap 8
    $tracker=[pscustomobject]@{Calls=0;Size=0;Cursor='';Batch=(New-MockBatch $cap $event)}
    $reader={
        param($cursor,$size)
        $tracker.Calls++; $tracker.Size=$size; $tracker.Cursor=$cursor
        return $tracker.Batch
    }.GetNewClosure()
    $before=Get-Json @($app,$profile,$port)
    $b=Get-TfiCollectionBatch $app $profile $port $reader 'opaque-start' 20
    Assert-Case 'Porta fictícia injetada, uma chamada e cursor opaco' ($null -eq $b.Error -and $tracker.Calls -eq 1 -and $tracker.Cursor -ceq 'opaque-start' -and $b.NextCursor -ceq 'mock-next')
    Assert-Case 'Limite declarado pelo adaptador' ($tracker.Size -eq 8 -and $b.EffectiveBatchSize -eq 8)
    Assert-Case 'Evento recebido sem transformação' ($b.Events.Count -eq 1 -and (Get-Json $b.Events[0]) -ceq (Get-Json $event))
    Assert-Case 'Entradas de configuração preservadas' ((Get-Json @($app,$profile,$port)) -ceq $before)
    $small=Copy-Value $app; $small.MaxBatchSize=3
    $b=Get-TfiCollectionBatch $small $profile $port $reader '' 20
    Assert-Case 'Limite da aplicação' ($null -eq $b.Error -and $tracker.Size -eq 3)
    $b=Get-TfiCollectionBatch $app $profile $port $reader '' 2
    Assert-Case 'Limite solicitado' ($null -eq $b.Error -and $tracker.Size -eq 2)
    $calls=$tracker.Calls
    $bad=Copy-Value $app; $bad.RealCollectionEnabled=$true
    Assert-Case 'Coleta real bloqueada antes da chamada' ((Test-Error (Get-TfiCollectionBatch $bad $profile $port $reader) 'TFI_COL_CONFIG') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $app; $bad.AiEnabled=$true
    Assert-Case 'IA bloqueada antes da chamada' ((Test-Error (Get-TfiCollectionBatch $bad $profile $port $reader) 'TFI_COL_CONFIG') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $profile; $bad.ChannelProfileVersion='different'
    Assert-Case 'Perfil incompatível bloqueado' ((Test-Error (Get-TfiCollectionBatch $app $bad $port $reader) 'TFI_COL_POLICY') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $profile; $bad.Enabled=$false
    Assert-Case 'Perfil desabilitado bloqueado' ((Test-Error (Get-TfiCollectionBatch $app $bad $port $reader) 'TFI_COL_POLICY') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $port; $bad.Capabilities.SourceMode='Real'; $bad.Capabilities.RequiresAuthorization=$true
    Assert-Case 'Porta real bloqueada antes da chamada' ((Test-Error (Get-TfiCollectionBatch $app $profile $bad $reader) 'TFI_COL_POLICY') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $port; $bad.Capabilities.CommunicationChannel='Outlook'
    Assert-Case 'Canal fora da PoC bloqueado' ((Test-Error (Get-TfiCollectionBatch $app $profile $bad $reader) 'TFI_COL_POLICY') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $port; $bad.Capabilities.ReadOnly=$false
    Assert-Case 'Porta com escrita rejeitada' ((Test-Error (Get-TfiCollectionBatch $app $profile $bad $reader) 'TFI_COL_PORT') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $port; $bad.Capabilities.SupportsResume=$false
    Assert-Case 'Porta sem retomada rejeitada nesta versão' ((Test-Error (Get-TfiCollectionBatch $app $profile $bad $reader) 'TFI_COL_POLICY') -and $tracker.Calls -eq $calls)
    $bad=Copy-Value $port; $bad.PortVersion='2.0'
    Assert-Case 'Versão de porta incompatível' ((Test-Error (Get-TfiCollectionBatch $app $profile $bad $reader) 'TFI_COL_PORT') -and $tracker.Calls -eq $calls)
    Assert-Case 'Texto não executado como porta' ((Test-Error (Get-TfiCollectionBatch $app $profile $port 'texto fictício') 'TFI_COL_PORT') -and $tracker.Calls -eq $calls)
    Assert-Case 'Limite inválido bloqueado' ((Test-Error (Get-TfiCollectionBatch $app $profile $port $reader '' 1001) 'TFI_COL_LIMIT') -and $tracker.Calls -eq $calls)
    Assert-Case 'Cursor inválido bloqueado' ((Test-Error (Get-TfiCollectionBatch $app $profile $port $reader ('x' * 4097)) 'TFI_COL_CURSOR') -and $tracker.Calls -eq $calls)
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.Capabilities.InstanceId='other'
    Assert-Case 'Linhagem da capacidade divergente' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader) 'TFI_COL_LINEAGE')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.Events[0].InstanceId='other'
    Assert-Case 'Linhagem do evento divergente' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader) 'TFI_COL_LINEAGE')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.Events[0].Text=$null
    Assert-Case 'Evento inválido rejeitado integralmente' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader) 'TFI_COL_CONTRACT')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.Events=@($event,$event)
    Assert-Case 'Lote acima do limite rejeitado sem entrega parcial' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader '' 1) 'TFI_COL_LIMIT')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.State='Available'; $tracker.Batch.IsComplete=$false
    Assert-Case 'Cursor sem avanço rejeitado' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader 'mock-next') 'TFI_COL_STATE')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.State='Unavailable'; $tracker.Batch.IsComplete=$false
    $tracker.Batch.Capabilities.Availability='Unavailable'; $tracker.Batch.Capabilities.CoverageStatus='Unavailable'
    Assert-Case 'Indisponibilidade com eventos rejeitada' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader) 'TFI_COL_STATE')
    $tracker.Batch.Events=@()
    $b=Get-TfiCollectionBatch $app $profile $port $reader
    Assert-Case 'Indisponibilidade explícita sem eventos' ($null -eq $b.Error -and $b.State -ceq 'Unavailable' -and $b.Events.Count -eq 0 -and $b.Capabilities.CoverageStatus -ceq 'Unavailable')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch | Add-Member -NotePropertyName Unexpected -NotePropertyValue 'fictício'
    Assert-Case 'Envelope com campo desconhecido rejeitado' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader) 'TFI_COL_ENVELOPE')
    $b=Get-TfiCollectionBatch $app $profile $port { throw 'MARCADOR_FICTICIO_PRIVADO' }
    Assert-Case 'Exceção de fonte sanitizada' ((Test-Error $b 'TFI_COL_SOURCE') -and (Get-Json $b) -cnotmatch 'MARCADOR_FICTICIO_PRIVADO')
    $tracker.Batch=[pscustomobject]@{State='Error';Capabilities=$null;Events=@();NextCursor=$null;IsComplete=$false;Error=[pscustomobject]@{SchemaVersion='1.0';Code='MOCK_ERROR';Path='$.Private';Message='MARCADOR_FICTICIO_PRIVADO'}}
    $b=Get-TfiCollectionBatch $app $profile $port $reader
    Assert-Case 'Erro estruturado de origem sanitizado' ((Test-Error $b 'TFI_COL_SOURCE') -and (Get-Json $b) -cnotmatch 'MARCADOR_FICTICIO_PRIVADO|MOCK_ERROR|Private')
    $tracker.Batch=New-MockBatch $cap $event
    $tracker.Batch.Capabilities.SupportedFields+=@('UnexpectedField')
    Assert-Case 'Capacidade não declarada rejeitada' (Test-Error (Get-TfiCollectionBatch $app $profile $port $reader) 'TFI_COL_CAPABILITY')
    $tracker.Batch=New-MockBatch $cap $event
    $limited=Copy-Value $profile; $limited.SupportedConversationKinds=@('Group')
    Assert-Case 'Evento fora do perfil rejeitado' (Test-Error (Get-TfiCollectionBatch $app $limited $port $reader) 'TFI_COL_CAPABILITY')
    # Composição explícita com o simulador homologado; nenhuma descoberta de cliente.
    Import-Module -Name (Join-Path $root $paths[4])
    $sourceCommand=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch' -ErrorAction Stop
    $sourceReader={param($cursor,$size) & $sourceCommand -Cursor $cursor -BatchSize $size}.GetNewClosure()
    $cap=Copy-Value $fixtures.SourceCapabilities
    $cap.Availability='Unknown'; $cap.CoverageStatus='Unknown'
    $cap.SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
    $syntheticPort=New-Port $cap 100
    $cursor=''; $events=[Collections.Generic.List[object]]::new(); $outages=0; $complete=$false
    for ($i=0;$i -lt 100;$i++) {
        $b=Get-TfiCollectionBatch $app $profile $syntheticPort $sourceReader $cursor 7
        if ($null -ne $b.Error) { throw ('Erro na integração sintética: ' + $b.Error.Code) }
        if ($b.State -ceq 'Unavailable') { $outages++ }
        foreach ($e in $b.Events) { $events.Add($e) }
        $cursor=$b.NextCursor
        if ($b.IsComplete) { $complete=$true; break }
    }
    Assert-Case 'Integração sintética completa, 37 entregas e duas interrupções' ($complete -and $events.Count -eq 37 -and $outages -eq 2)
    Assert-Case 'Duplicatas e revisões preservadas para ENG-03' (@($events.ToArray().DeliveryId | Select-Object -Unique).Count -eq 36 -and @($events.ToArray().EventId | Select-Object -Unique).Count -eq 34)
    $b=Get-TfiCollectionBatch $app $profile $syntheticPort $sourceReader $cursor 7
    Assert-Case 'Fim estável e sem eventos adicionais' ($null -eq $b.Error -and $b.State -ceq 'Completed' -and $b.IsComplete -and $b.Events.Count -eq 0 -and $b.NextCursor -ceq $cursor)
    Write-Host ('STATUS: COLLECTION APROVADA — ' + $script:passed + ' casos.')
}
finally { Remove-Module -Name TFI.Collection,TFI.Source.Synthetic,TFI.Contracts -ErrorAction SilentlyContinue }
