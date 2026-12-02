#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$contractPath = Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1'
$sourcePath = Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1'
$syntaxPaths = @(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1',
    'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1',
    'tests/integration/Test-TfiFoundation.ps1'
)
foreach ($p in $syntaxPaths) {
    $tokens = $null; $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root $p),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) {
        throw ('Sintaxe reprovada: ' + $p + ' — ' + (($errors | ForEach-Object { $_.ErrorId + ':' + $_.Extent.StartLineNumber }) -join ';'))
    }
}
Write-Host ('APROVADO: sintaxe integrada — ' + $syntaxPaths.Count + ' arquivos.')
$script:passed = 0
function Assert-Foundation([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('REPROVADO: ' + $Name) }
    $script:passed++
    Write-Host ('APROVADO: ' + $Name)
}
function ConvertFrom-FixtureJson([string]$Text) {
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        return (ConvertFrom-Json -InputObject $Text -DateKind String -ErrorAction Stop)
    }
    return (ConvertFrom-Json -InputObject $Text -ErrorAction Stop)
}
function Read-FoundationJson([string]$Relative) {
    $bytes = [IO.File]::ReadAllBytes((Join-Path $root $Relative))
    if ($bytes.Length -eq 0 -or ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) { throw 'Fixture com codificação inválida.' }
    return (ConvertFrom-FixtureJson ([Text.UTF8Encoding]::new($false,$true).GetString($bytes)))
}
function Get-FoundationJson($Value) {
    return (ConvertTo-Json -InputObject $Value -Depth 16 -Compress)
}
function Test-FoundationContract([string]$Name,$Value) {
    return (TFI.Contracts\Test-TfiContract -Contract $Name -Value $Value).IsValid
}
# Predicado de teste, não política de produção nem ENG-04.
function Test-FoundationCompatibility($App,$Profile) {
    if (-not (Test-FoundationContract 'ApplicationConfiguration' $App) -or -not (Test-FoundationContract 'ChannelProfile' $Profile)) { return $false }
    return ($Profile.Enabled -and $App.CommunicationChannel -ceq $Profile.CommunicationChannel -and
        $App.ChannelProfileVersion -ceq $Profile.ChannelProfileVersion -and $App.SourceMode -cin $Profile.AllowedSourceModes -and
        -not $App.AiEnabled -and -not $App.RealCollectionEnabled)
}
# Projeção exclusivamente de teste para a futura fronteira ENG-02; não normaliza nem deduplica.
function New-CanonicalFixture($Event,$App,$Profile) {
    $map = [ordered]@{}
    foreach ($property in $Event.PSObject.Properties) { $map[$property.Name] = $property.Value }
    $map['PolicyVersion'] = 'test-policy-01'
    $map['ConfigurationVersion'] = $App.ConfigurationVersion
    $map['ChannelProfileVersion'] = $Profile.ChannelProfileVersion
    $map['ProcessedAtUtc'] = $Event.ObservedAtUtc
    return [pscustomobject]$map
}
function Read-FoundationSequence($App,$Profile,$Config,[int]$RequestedSize,[int]$RestartAfter = 0) {
    if (-not (Test-FoundationCompatibility $App $Profile)) { throw 'Combinação de teste incompatível.' }
    # Limite declarado pelo adaptador; o schema da aplicação admite até 1000.
    $size = [Math]::Min([int]$App.MaxBatchSize,[Math]::Min(100,$RequestedSize))
    $events = [Collections.Generic.List[object]]::new()
    $cursor = ''
    $outages = 0
    $batches = 0
    for ($i=0; $i -lt 200; $i++) {
        $b = TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $Config -Cursor $cursor -BatchSize $size
        $batches++
        if ($null -ne $b.Error -or $b.State -ceq 'Error') { throw 'Falha da fonte na integração.' }
        if (-not (Test-FoundationContract 'SourceCapabilities' $b.Capabilities)) { throw 'Capacidade incompatível.' }
        $cap = $b.Capabilities
        if ($cap.CommunicationChannel -cne $App.CommunicationChannel -or $cap.SourceMode -cne $App.SourceMode -or
            $cap.InstanceId -cne $Config.InstanceId -or $cap.SourceAdapterId -cne 'Synthetic' -or
            $cap.ClientSurface -cne 'Synthetic' -or -not $cap.ReadOnly -or -not $cap.SupportsResume -or $cap.RequiresAuthorization) {
            throw 'Linhagem ou capacidades incoerentes.'
        }
        if ($b.Events.Count -gt $size) { throw 'Lote excedeu o limite efetivo.' }
        if ($b.State -ceq 'Unavailable') {
            if ($b.Events.Count -ne 0 -or $cap.Availability -cne 'Unavailable' -or $cap.CoverageStatus -cne 'Unavailable') { throw 'Indisponibilidade incoerente.' }
            $outages++
        } elseif ($b.State -cin @('Available','Completed')) {
            if ($cap.Availability -cne 'Available' -or $cap.CoverageStatus -cne 'Known' -or (($b.State -ceq 'Completed') -ne $b.IsComplete)) { throw 'Estado de lote incoerente.' }
        } else { throw 'Estado de fonte inesperado.' }
        foreach ($e in $b.Events) {
            if (-not (Test-FoundationContract 'SourceEvent' $e)) { throw 'Evento inválido.' }
            foreach ($field in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')) {
                if ($e.$field -cne $cap.$field) { throw 'Evento e capacidade incompatíveis.' }
            }
            if ($e.ConversationKind -cnotin $Profile.SupportedConversationKinds -or $e.EventKind -cnotin $cap.ObservableEventKinds) { throw 'Evento fora das capacidades/perfil.' }
            $wire = Get-FoundationJson $e
            $round = ConvertFrom-FixtureJson $wire
            if (-not (Test-FoundationContract 'SourceEvent' $round) -or (Get-FoundationJson $round) -cne $wire) { throw 'Round-trip de evento incompatível.' }
            $canonical = New-CanonicalFixture $round $App $Profile
            if (-not (Test-FoundationContract 'CanonicalEvent' $canonical)) { throw 'Projeção de teste incompatível com CanonicalEvent.' }
            foreach ($property in $round.PSObject.Properties) {
                if (-not [object]::Equals($property.Value,$canonical.($property.Name))) { throw 'Projeção alterou entrada.' }
            }
            $events.Add($round)
        }
        if ($b.NextCursor -ceq $cursor) { throw 'Cursor sem avanço antes do fim.' }
        $cursor = $b.NextCursor
        if ($b.IsComplete) {
            $end = TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $Config -Cursor $cursor -BatchSize $size
            if ($null -ne $end.Error -or -not $end.IsComplete -or $end.Events.Count -ne 0 -or $end.NextCursor -cne $cursor) { throw 'Fim de sequência incompatível.' }
            return [pscustomobject]@{ Events=$events.ToArray(); Outages=$outages; Cursor=$cursor; Batches=$batches }
        }
        if ($RestartAfter -gt 0 -and $batches -eq $RestartAfter) {
            Remove-Module -Name TFI.Source.Synthetic -ErrorAction Stop
            Import-Module -Name $sourcePath -ErrorAction Stop
        }
    }
    throw 'Limite de chamadas do teste excedido.'
}
if (@(Get-Module -Name TFI.Contracts,TFI.Source.Synthetic).Count -ne 0) {
    throw 'Execute em sessão PowerShell limpa, sem módulos TFI previamente importados.'
}
try {
    $source = Import-Module -Name $sourcePath -PassThru -ErrorAction Stop
    Assert-Foundation 'Importação do adaptador não importa contratos antecipadamente' (@(Get-Module -Name TFI.Contracts -All).Count -eq 0)
    $contracts = Import-Module -Name $contractPath -PassThru -ErrorAction Stop
    Assert-Foundation 'Versões e exports da fundação' ($source.Version -eq [version]'0.1.0' -and $contracts.Version -eq [version]'0.1.1' -and $source.ExportedFunctions.Count -eq 1 -and $source.ExportedFunctions.ContainsKey('Get-TfiSyntheticBatch') -and $contracts.ExportedFunctions.Count -eq 2 -and $contracts.ExportedFunctions.ContainsKey('Test-TfiContract') -and $contracts.ExportedFunctions.ContainsKey('Get-TfiContractCatalog'))
    $app = Read-FoundationJson 'config/application.example.json'
    $profile = Read-FoundationJson 'config/channel-profiles/teams.synthetic.json'
    $config = Read-FoundationJson 'config/synthetic.example.json'
    $catalog = Read-FoundationJson 'synthetic-data/scenarios/catalog.v1.json'
    $fixtures = Read-FoundationJson 'contracts/v1/examples/synthetic-contracts.json'
    $schema = TFI.Contracts\Get-TfiContractCatalog
    Assert-Foundation '18 contratos e 18 fixtures disponíveis' (@($schema.'$defs'.PSObject.Properties).Count -eq 18 -and @($fixtures.PSObject.Properties).Count -eq 18)
    Assert-Foundation 'Configuração da aplicação e perfil coerentes' (Test-FoundationCompatibility $app $profile)
    Assert-Foundation 'IA e coleta real desativadas' (-not $app.AiEnabled -and -not $app.RealCollectionEnabled)
    Assert-Foundation 'Catálogo e seleção padrão correspondem aos 25 IDs' ($config.CatalogVersion -ceq $catalog.Version -and $catalog.Scenarios.Count -eq 25 -and ($config.ScenarioIds -join ',') -ceq ($catalog.Scenarios.Id -join ',') -and ($config.ScenarioIds -join ',') -ceq ((1..25 | ForEach-Object { 'SIM-{0:000}' -f $_ }) -join ','))
    $other = Read-FoundationJson 'config/channel-profiles/teams.synthetic.json'
    $other.ChannelProfileVersion = 'test-other-version'
    Assert-Foundation 'Perfil válido isoladamente, incompatível na composição' ((Test-FoundationContract 'ChannelProfile' $other) -and -not (Test-FoundationCompatibility $app $other))
    $other = Read-FoundationJson 'config/channel-profiles/teams.synthetic.json'
    $other.Enabled = $false
    Assert-Foundation 'Perfil desabilitado rejeitado na composição' ((Test-FoundationContract 'ChannelProfile' $other) -and -not (Test-FoundationCompatibility $app $other))
    $other.CommunicationChannel = 'FictionalChannel'
    $other.AllowedSourceModes = @('Synthetic')
    Assert-Foundation 'Canal fictício válido, mas não ativado' ((Test-FoundationContract 'ChannelProfile' $other) -and -not (Test-FoundationCompatibility $app $other))
    $badApp = Read-FoundationJson 'config/application.example.json'
    $badApp.AiEnabled = $true
    Assert-Foundation 'Ativação de IA bloqueada pelo contrato' (-not (Test-FoundationCompatibility $badApp $profile))
    $badApp.AiEnabled = $false; $badApp.RealCollectionEnabled = $true
    Assert-Foundation 'Coleta real bloqueada pelo contrato' (-not (Test-FoundationCompatibility $badApp $profile))
    $before = Get-FoundationJson @($app,$profile,$config)
    $a = Read-FoundationSequence $app $profile $config 100
    Assert-Foundation 'Fluxo completo: contratos, linhagem, perfil e round-trip' ($a.Events.Count -eq 37 -and $a.Outages -eq 2)
    Assert-Foundation '37 entregas, 36 IDs de entrega, 34 eventos lógicos (contagem de referência)' (@($a.Events.DeliveryId | Select-Object -Unique).Count -eq 36 -and @($a.Events.EventId | Select-Object -Unique).Count -eq 34)
    Assert-Foundation 'Duas revisões distintas, sem deduplicação no adaptador' (@($a.Events | Where-Object { $_.EventRevision -eq 2 }).Count -eq 2 -and @($a.Events | Where-Object { $_.EventKind -ceq 'Deleted' -and $null -eq $_.Text }).Count -eq 1)
    $b = Read-FoundationSequence $app $profile $config 1
    Assert-Foundation 'Mesmas entregas e falhas com lote unitário' ((Get-FoundationJson $a.Events) -ceq (Get-FoundationJson $b.Events) -and $a.Outages -eq $b.Outages -and $a.Cursor -ceq $b.Cursor)
    $b = Read-FoundationSequence $app $profile $config 7 2
    Assert-Foundation 'Retomada após reimportação do adaptador' ((Get-FoundationJson $a.Events) -ceq (Get-FoundationJson $b.Events) -and $a.Outages -eq $b.Outages -and $a.Cursor -ceq $b.Cursor)
    $limited = Read-FoundationJson 'config/application.example.json'
    $limited.MaxBatchSize = 3
    $b = Read-FoundationSequence $limited $profile $config 100
    Assert-Foundation 'Limite de aplicação aplicado no consumidor de teste' ($b.Batches -gt $a.Batches -and (Get-FoundationJson $a.Events) -ceq (Get-FoundationJson $b.Events))
    $limited.MaxBatchSize = 1000
    $b = Read-FoundationSequence $limited $profile $config 1000
    Assert-Foundation 'Limite do adaptador prevalece sobre teto do schema' ((Test-FoundationCompatibility $limited $profile) -and (Get-FoundationJson $a.Events) -ceq (Get-FoundationJson $b.Events))
    $changed = Read-FoundationJson 'config/synthetic.example.json'
    $changed.InstanceId = 'demo-02'
    $bad = TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $changed -Cursor $a.Cursor
    Assert-Foundation 'Cursor de outra instância: erro canônico sem eventos' ($bad.State -ceq 'Error' -and $bad.Events.Count -eq 0 -and $null -eq $bad.NextCursor -and $bad.Error.Code -ceq 'TFI_SYN_CURSOR' -and (Test-FoundationContract 'ContractError' $bad.Error))
    $b = Read-FoundationSequence $app $profile $changed 100
    Assert-Foundation 'Instâncias sintéticas segregadas' ($b.Events.Count -eq 37 -and $b.Events[0].InstanceId -ceq 'demo-02' -and $b.Events[0].EventId -cne $a.Events[0].EventId)
    $event = $a.Events[0]
    $canonical = New-CanonicalFixture $event $app $profile
    Assert-Foundation 'Projeção canônica transitória com versões explícitas' ((Test-FoundationContract 'CanonicalEvent' $canonical) -and $canonical.ConfigurationVersion -ceq $app.ConfigurationVersion -and $canonical.ChannelProfileVersion -ceq $profile.ChannelProfileVersion)
    $canonical.PSObject.Properties.Remove('PolicyVersion')
    Assert-Foundation 'Projeção sem versão de política rejeitada' (-not (Test-FoundationContract 'CanonicalEvent' $canonical))
    $derived = $fixtures.MessageAnalysis
    $derived | Add-Member -NotePropertyName Text -NotePropertyValue $event.Text
    Assert-Foundation 'Texto bruto rejeitado na fronteira derivada' (-not (Test-FoundationContract 'MessageAnalysis' $derived))
    Assert-Foundation 'Configurações de origem não alteradas' ((Get-FoundationJson @($app,$profile,$config)) -ceq $before)
    if ($script:passed -ne 24) { throw ('Quantidade inesperada de verificações: ' + $script:passed) }
    Write-Host ('STATUS: FUNDACAO INTEGRADA APROVADA — ' + $script:passed + ' casos.')
}
finally {
    Remove-Module -Name TFI.Source.Synthetic,TFI.Contracts -ErrorAction SilentlyContinue
}
