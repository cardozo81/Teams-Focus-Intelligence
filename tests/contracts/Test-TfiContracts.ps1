#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$module = Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1'
# Verificar sintaxe de todos os arquivos PowerShell desta entrega antes da importação.
$syntaxFiles = @(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'tests/contracts/Test-TfiContracts.ps1'
)
foreach ($relative in $syntaxFiles) {
    $tokens = $null
    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root $relative), [ref]$tokens, [ref]$parseErrors)
    if (@($parseErrors).Count -gt 0) {
        throw ('Sintaxe reprovada: ' + $relative + ' — ' + (($parseErrors | ForEach-Object { $_.ErrorId + ' (linha ' + $_.Extent.StartLineNumber + ')' }) -join '; '))
    }
}
Write-Host ('APROVADO: sintaxe PowerShell — ' + $syntaxFiles.Count + ' arquivos.')
$loaded = Import-Module -Name $module -Force -PassThru -ErrorAction Stop
$script:passed = 0
function Read-Fixture([string]$Relative) {
    $path = Join-Path $root $Relative
    $bytes = [IO.File]::ReadAllBytes($path)
    $utf8 = [Text.UTF8Encoding]::new($false,$true)
    $text = $utf8.GetString($bytes)
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { return (ConvertFrom-Json -InputObject $text -DateKind String) }
    return (ConvertFrom-Json -InputObject $text)
}
function Assert-Case([string]$Name,[string]$Contract,$Value,[string]$Expected = '') {
    $result = Test-TfiContract -Contract $Contract -Value $Value
    if ($Expected -eq '') {
        if (-not $result.IsValid) { throw ('Falha em ' + $Name + ': ' + (($result.Errors | ForEach-Object { $_.Code + ' ' + $_.Path }) -join '; ')) }
    }
    elseif ($result.IsValid -or $Expected -cnotin @($result.Errors | ForEach-Object { $_.Code })) {
        throw ('Falha em ' + $Name + ': esperado ' + $Expected + '; obtido ' + (($result.Errors | ForEach-Object { $_.Code }) -join ','))
    }
    $script:passed++
    Write-Host ('APROVADO: ' + $Name)
}
try {
    $exports = @($loaded.ExportedFunctions.Keys)
    if ($exports.Count -ne 2 -or 'Get-TfiContractCatalog' -cnotin $exports -or 'Test-TfiContract' -cnotin $exports) { throw 'Exports incompatíveis.' }
    $fixtures = Read-Fixture 'contracts/v1/examples/synthetic-contracts.json'
    $catalog = Get-TfiContractCatalog
    $names = @($catalog.'$defs'.PSObject.Properties.Name)
    if ($names.Count -ne 18 -or @($fixtures.PSObject.Properties).Count -ne $names.Count) { throw 'Catálogo ou fixtures incompletos.' }
    foreach ($name in $names) { Assert-Case ('Exemplo ' + $name) $name $fixtures.$name }
    Assert-Case 'Configuração da PoC' 'ApplicationConfiguration' (Read-Fixture 'config/application.example.json')
    Assert-Case 'Perfil Teams' 'ChannelProfile' (Read-Fixture 'config/channel-profiles/teams.synthetic.json')
    function Fresh { Read-Fixture 'contracts/v1/examples/synthetic-contracts.json' }
    $x = (Fresh).SourceEvent; $x.SchemaVersion = '2.0'; Assert-Case 'Versão incompatível' 'SourceEvent' $x 'TFI_CONST'
    $x = (Fresh).SourceEvent; $x.PSObject.Properties.Remove('EventId'); Assert-Case 'Campo ausente' 'SourceEvent' $x 'TFI_REQUIRED'
    $x = (Fresh).SourceEvent; $x.EventRevision = '1'; Assert-Case 'Número como texto' 'SourceEvent' $x 'TFI_TYPE'
    $x = (Fresh).SourceEvent; $x.EventRevision = $true; Assert-Case 'Booleano não é número' 'SourceEvent' $x 'TFI_TYPE'
    $x = (Fresh).SourceEvent; $x.Direction = 'received'; Assert-Case 'Enum diferencia caixa' 'SourceEvent' $x 'TFI_ENUM'
    $x = (Fresh).SourceEvent; $x.ObservedAtUtc = '2026-02-30T12:00:00Z'; Assert-Case 'Data impossível' 'SourceEvent' $x 'TFI_UTC'
    $x = (Fresh).SourceEvent; $x.OccurredAtUtc = $null; Assert-Case 'Horário original desconhecido' 'SourceEvent' $x
    $x = (Fresh).SourceEvent; $x.Text = $null; Assert-Case 'Texto ausente com estado conhecido' 'SourceEvent' $x 'TFI_TEXT_STATE'
    $x = (Fresh).SourceEvent; $x.EventKind = 'Deleted'; Assert-Case 'Exclusão com texto' 'SourceEvent' $x 'TFI_DELETED'
    $x = (Fresh).MessageAnalysis; $x | Add-Member -NotePropertyName Text -NotePropertyValue 'Texto sintético proibido no derivado'; Assert-Case 'Campo bruto no derivado' 'MessageAnalysis' $x 'TFI_UNKNOWN_FIELD'
    $x = (Fresh).ConsolidatedMetric; $x.CoverageRate = 0; Assert-Case 'Cobertura desconhecida não é zero' 'ConsolidatedMetric' $x 'TFI_COVERAGE'
    $x = (Fresh).ConsolidatedMetric; $x.MetricDenominator = 0; Assert-Case 'Denominador zero' 'ConsolidatedMetric' $x 'TFI_DENOMINATOR'
    $x = (Fresh).ConsolidatedMetric; $x.MetricValue = .3; Assert-Case 'Razão inconsistente' 'ConsolidatedMetric' $x 'TFI_RATIO'
    $x = (Fresh).ConsolidatedMetric; $x.PeriodEndUtc = $x.PeriodStartUtc; Assert-Case 'Janela vazia' 'ConsolidatedMetric' $x 'TFI_PERIOD'
    $x = (Fresh).ConsolidatedMetric; $x.ValueStatus = 'Unavailable'; Assert-Case 'Indisponível com valor' 'ConsolidatedMetric' $x 'TFI_VALUE_STATE'
    $x = (Fresh).AiQualityEvaluation; $x.Precision = 0; Assert-Case 'IA não avaliada não é zero' 'AiQualityEvaluation' $x 'TFI_AI_QUALITY'
    $x = (Fresh).AiEnrichmentResult; $x.EvidenceCodes = @('Invented'); Assert-Case 'IA desligada sem evidência' 'AiEnrichmentResult' $x 'TFI_AI_STATE'
    $x = (Fresh).ApplicationConfiguration; $x.RealCollectionEnabled = $true; Assert-Case 'Coleta real bloqueada' 'ApplicationConfiguration' $x 'TFI_CONST'
    $x = (Fresh).ApplicationConfiguration; $x.AiEnabled = $true; Assert-Case 'IA desabilitada na fundação' 'ApplicationConfiguration' $x 'TFI_CONST'
    $x = (Fresh).SourceCapabilities; $x.ReadOnly = $false; Assert-Case 'Fonte somente leitura' 'SourceCapabilities' $x 'TFI_READ_ONLY'
    $x = (Fresh).ChannelProfile; $x.Enabled = $true; Assert-Case 'Canal fictício não ativado' 'ChannelProfile' $x 'TFI_PROFILE'
    $x = (Fresh).SourceEvent; $x.CommunicationChannel = 'FictionalChannel'; Assert-Case 'Contrato extensível sem adaptador' 'SourceEvent' $x
    Assert-Case 'Contrato desconhecido' 'UnknownContract' $fixtures.SourceEvent 'TFI_CONTRACT'
    Assert-Case 'Objeto nulo' 'SourceEvent' $null 'TFI_NULL'
    $x = (Fresh).SourceEvent; $x.EventId = "abc$([char]10)"; Assert-Case 'Identificador com quebra de linha' 'SourceEvent' $x 'TFI_PATTERN'
    Assert-Case 'Objeto vazio' 'SourceEvent' ([pscustomobject]@{}) 'TFI_REQUIRED'
    $x = (Fresh).ConsolidatedMetric; $x.SourceLineage = @(); Assert-Case 'Linhagem vazia' 'ConsolidatedMetric' $x 'TFI_ARRAY_SIZE'
    $x = (Fresh).ConsolidatedMetric; $x.SourceLineage[0].PSObject.Properties.Remove('AdapterId'); Assert-Case 'Campo aninhado ausente' 'ConsolidatedMetric' $x 'TFI_REQUIRED'
    $x = (Fresh).SourceEvent; $map = @{}; foreach ($p in $x.PSObject.Properties) { $map[$p.Name] = $p.Value }; Assert-Case 'Entrada IDictionary' 'SourceEvent' $map
    $expected = 'Bom dia, Jo' + [char]0x00E3 + 'o! Aten' + [char]0x00E7 + [char]0x00E3 + 'o ' + [char]0x00E0 + ' gest' + [char]0x00E3 + 'o e classifica' + [char]0x00E7 + [char]0x00E3 + 'o.'
    if (-not [string]::Equals($fixtures.SourceEvent.Text,$expected,[StringComparison]::Ordinal)) { throw 'Unicode da fixture incompatível.' }
    $json = ConvertTo-Json -InputObject $fixtures.SourceEvent -Depth 16 -Compress
    $round = ConvertFrom-Json -InputObject $json
    if (-not [string]::Equals($round.Text,$expected,[StringComparison]::Ordinal)) { throw 'Round-trip Unicode reprovado.' }
    $public = Get-TfiContractCatalog
    $public.'$defs'.SourceEvent.properties.SchemaVersion.const = '2.0'
    Assert-Case 'Cache privado isolado da cópia pública' 'SourceEvent' $fixtures.SourceEvent
    $x = (Fresh).SourceEvent
    $x.PSObject.Properties.Remove('EventId')
    $x | Add-Member -NotePropertyName eventid -NotePropertyValue 'case-test'
    Assert-Case 'Índice ordinal rejeita caixa divergente' 'SourceEvent' $x 'TFI_UNKNOWN_FIELD'
    $caseResult = Test-TfiContract -Contract SourceEvent -Value $x
    if ('TFI_REQUIRED' -cnotin @($caseResult.Errors | ForEach-Object { $_.Code })) { throw 'Obrigatório com caixa divergente não detectado.' }
    $x = (Fresh).SourceEvent
    $map = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($p in $x.PSObject.Properties) { $map.Add($p.Name,$p.Value) }
    Assert-Case 'Índice ordinal aceita dicionário válido' 'SourceEvent' $map
    $map.Add('eventid','case-test')
    Assert-Case 'Índice ordinal não colapsa chaves distintas' 'SourceEvent' $map 'TFI_UNKNOWN_FIELD'

    # Mudanças de catálogo somente em cópia temporária, nunca no workspace.
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('TFI-ContractCache-' + [guid]::NewGuid().ToString('N'))
    try {
        $tempModule = Join-Path $temp 'src/modules/TFI.Contracts'
        $tempRegistryDir = Join-Path $temp 'contracts/v1'
        $null = New-Item -ItemType Directory -Path $tempModule,$tempRegistryDir -Force
        Copy-Item -LiteralPath $module -Destination $tempModule
        Copy-Item -LiteralPath (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psm1') -Destination $tempModule
        $registry = Join-Path $tempRegistryDir 'registry.json'
        Copy-Item -LiteralPath (Join-Path $root 'contracts/v1/registry.json') -Destination $registry
        $original = [IO.File]::ReadAllBytes($registry)
        $encoding = [Text.UTF8Encoding]::new($false,$true)
        $originalText = $encoding.GetString($original)
        $stamp = [IO.File]::GetLastWriteTimeUtc($registry)
        Remove-Module -Name TFI.Contracts
        $null = Import-Module -Name (Join-Path $tempModule 'TFI.Contracts.psd1') -Force -PassThru
        Assert-Case 'Cache frio em instância isolada' 'SourceEvent' $fixtures.SourceEvent
        $changed = $originalText.Replace('"const": "1.0"','"const": "2.0"')
        if ($changed -ceq $originalText -or $encoding.GetByteCount($changed) -ne $original.Length) { throw 'Fixture de invalidação incompatível.' }
        [IO.File]::WriteAllText($registry,$changed,$encoding)
        [IO.File]::SetLastWriteTimeUtc($registry,$stamp)
        Assert-Case 'Cache invalida conteúdo com tamanho e mtime preservados' 'SourceEvent' $fixtures.SourceEvent 'TFI_CONST'
        [IO.File]::WriteAllText($registry,'{',$encoding)
        Assert-Case 'Catálogo inválido falha fechado mesmo após cache quente' 'SourceEvent' $fixtures.SourceEvent 'TFI_VALIDATOR'
        [IO.File]::Delete($registry)
        Assert-Case 'Catálogo ausente falha fechado' 'SourceEvent' $fixtures.SourceEvent 'TFI_VALIDATOR'
        [IO.File]::WriteAllBytes($registry,$original)
        Assert-Case 'Cache recupera catálogo restaurado' 'SourceEvent' $fixtures.SourceEvent
    } finally {
        Remove-Module -Name TFI.Contracts -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
    }
    Write-Host ('STATUS: CONTRATOS APROVADOS — ' + $script:passed + ' casos; exports e Unicode aprovados.')
}
finally { Remove-Module -Name TFI.Contracts -ErrorAction SilentlyContinue }
