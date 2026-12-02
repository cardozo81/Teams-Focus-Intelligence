Set-StrictMode -Version Latest

function Get-TfiContractCatalog {
    [CmdletBinding()]
    param()
    $root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
    $path = Join-Path $root 'contracts/v1/registry.json'
    $bytes = [System.IO.File]::ReadAllBytes($path)
    if ($bytes.Length -gt 262144) { throw 'Catálogo de contratos excede o limite.' }
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { throw 'BOM indevido no catálogo.' }
    $utf8 = [System.Text.UTF8Encoding]::new($false,$true)
    return (ConvertFrom-Json -InputObject ($utf8.GetString($bytes)) -ErrorAction Stop)
}

function Get-TfiMembers {
    param($Value)
    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in $Value.Keys) {
            [pscustomobject]@{ Name = $key; Value = $Value[$key] }
        }
    }
    elseif ($Value -is [pscustomobject]) {
        foreach ($property in $Value.PSObject.Properties) {
            [pscustomobject]@{ Name = $property.Name; Value = $property.Value }
        }
    }
}

function Add-TfiError {
    param($Errors,[string]$Code,[string]$Path,[string]$Message)
    if ($Errors.Count -lt 100) {
        $Errors.Add([pscustomobject]@{ SchemaVersion = '1.0'; Code = $Code; Path = $Path; Message = $Message })
    }
}

function Test-TfiNumber {
    param($Value,[bool]$Integer)
    if ($null -eq $Value) { return $false }
    if ($Value -is [byte] -or $Value -is [sbyte] -or $Value -is [int16] -or $Value -is [uint16] -or $Value -is [int32] -or $Value -is [uint32] -or $Value -is [int64] -or $Value -is [uint64]) { return $true }
    if ($Integer) { return $false }
    if ($Value -is [double] -or $Value -is [single]) {
        return (-not [double]::IsNaN([double]$Value) -and -not [double]::IsInfinity([double]$Value))
    }
    return ($Value -is [decimal])
}

function ConvertTo-TfiUtc {
    param($Value)
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [DateTimeKind]::Utc) { return $Value }
        return $null
    }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,7})?Z\z') { return $null }
    $parsed = [datetimeoffset]::MinValue
    if ([datetimeoffset]::TryParseExact($Value,[string[]]@("yyyy-MM-dd'T'HH:mm:ss'Z'","yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'"),[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)) {
        return $parsed.UtcDateTime
    }
    return $null
}

function Test-TfiNode {
    param($Value,$Schema,[string]$Path,$Errors,[int]$Depth = 0)
    if ($Errors.Count -ge 100) { return }
    if ($Depth -gt 16) { Add-TfiError $Errors 'TFI_DEPTH' $Path 'Profundidade excedida.'; return }
    $types = @($Schema.type)
    if ($null -eq $Value) {
        if ('null' -cnotin $types) { Add-TfiError $Errors 'TFI_NULL' $Path 'Valor nulo não permitido.' }
        return
    }
    $type = @($types | Where-Object { $_ -cne 'null' })[0]
    $props = $Schema.PSObject.Properties
    $isUtc = ($props.Name -ccontains 'format' -and $Schema.format -ceq 'date-time')
    $valid = switch ($type) {
        'object' { ($Value -is [System.Collections.IDictionary] -or $Value -is [pscustomobject]); break }
        'array' { ($Value -is [array]); break }
        'string' { ($Value -is [string] -or ($isUtc -and $Value -is [datetime])); break }
        'boolean' { ($Value -is [bool]); break }
        'integer' { (Test-TfiNumber $Value $true); break }
        'number' { (Test-TfiNumber $Value $false); break }
        default { $false }
    }
    if (-not $valid) { Add-TfiError $Errors 'TFI_TYPE' $Path 'Tipo inválido.'; return }
    if ($props.Name -ccontains 'const') {
        if ($Value -cne $Schema.const) { Add-TfiError $Errors 'TFI_CONST' $Path 'Valor fixo incompatível.' }
    }
    if ($props.Name -ccontains 'enum') {
        if ($Value -cnotin @($Schema.enum)) { Add-TfiError $Errors 'TFI_ENUM' $Path 'Valor fora do catálogo.' }
    }
    switch ($type) {
        'object' {
            $members = @(Get-TfiMembers $Value)
            $known = @($Schema.properties.PSObject.Properties.Name)
            foreach ($member in $members) {
                if ($member.Name -isnot [string] -or $member.Name -cnotin $known) {
                    Add-TfiError $Errors 'TFI_UNKNOWN_FIELD' $Path 'Campo não previsto.'
                }
            }
            foreach ($name in @($Schema.required)) {
                if ($name -cnotin @($members | ForEach-Object { $_.Name })) { Add-TfiError $Errors 'TFI_REQUIRED' ($Path + '.' + $name) 'Campo obrigatório ausente.' }
            }
            foreach ($property in $Schema.properties.PSObject.Properties) {
                $matches = @($members | Where-Object { $_.Name -ceq $property.Name })
                if ($matches.Count -eq 1) { Test-TfiNode $matches[0].Value $property.Value ($Path + '.' + $property.Name) $Errors ($Depth + 1) }
                elseif ($matches.Count -gt 1) { Add-TfiError $Errors 'TFI_DUPLICATE_FIELD' $Path 'Campo duplicado.' }
            }
        }
        'array' {
            if ($Value.Length -lt $Schema.minItems -or $Value.Length -gt $Schema.maxItems -or $Value.Rank -ne 1) { Add-TfiError $Errors 'TFI_ARRAY_SIZE' $Path 'Dimensão ou quantidade de itens inválida.'; return }
            for ($i = 0; $i -lt $Value.Length; $i++) { Test-TfiNode $Value[$i] $Schema.items ($Path + '[' + $i + ']') $Errors ($Depth + 1) }
        }
        'string' {
            if ($isUtc) {
                if ($null -eq (ConvertTo-TfiUtc $Value)) { Add-TfiError $Errors 'TFI_UTC' $Path 'Data UTC inválida.' }
                return
            }
            if ($props.Name -ccontains 'minLength' -and $Value.Length -lt $Schema.minLength) { Add-TfiError $Errors 'TFI_LENGTH' $Path 'Texto abaixo do limite.' }
            if ($props.Name -ccontains 'maxLength' -and $Value.Length -gt $Schema.maxLength) { Add-TfiError $Errors 'TFI_LENGTH' $Path 'Texto acima do limite.'; return }
            if ($props.Name -ccontains 'pattern') {
                if (-not [regex]::IsMatch($Value,('\A(?:' + $Schema.pattern.TrimStart([char]'^').TrimEnd([char]' + ')\z'),[Text.RegularExpressions.RegexOptions]::CultureInvariant,[timespan]::FromMilliseconds(100))) { Add-TfiError $Errors 'TFI_PATTERN' $Path 'Formato inválido.' }
            }
        }
        { $_ -ceq 'integer' -or $_ -ceq 'number' } {
            if ($Value -lt $Schema.minimum -or $Value -gt $Schema.maximum) { Add-TfiError $Errors 'TFI_RANGE' $Path 'Valor fora dos limites.' }
        }
    }
}

function Test-TfiInvariants {
    param([string]$Contract,$Value,$Errors)
    $names = @(Get-TfiMembers $Value | ForEach-Object { $_.Name })
    if ('PeriodStartUtc' -cin $names -and (ConvertTo-TfiUtc $Value.PeriodStartUtc) -ge (ConvertTo-TfiUtc $Value.PeriodEndUtc)) {
        Add-TfiError $Errors 'TFI_PERIOD' '$.PeriodEndUtc' 'Fim deve ser posterior ao início.'
    }
    if ('ValueStatus' -cin $names) {
        if (($Value.ValueStatus -ceq 'Observed') -ne ($null -ne $Value.MetricValue)) { Add-TfiError $Errors 'TFI_VALUE_STATE' '$.MetricValue' 'Estado e valor incompatíveis.' }
        if ($Value.Unit -ceq 'Ratio' -and $null -ne $Value.MetricValue -and $Value.MetricValue -gt 1) { Add-TfiError $Errors 'TFI_RATIO' '$.MetricValue' 'Razão fora do intervalo.' }
        if ('MetricDenominator' -cin $names -and $Value.Unit -ceq 'Ratio' -and $Value.ValueStatus -ceq 'Observed') {
            if ($null -eq $Value.MetricNumerator -or $null -eq $Value.MetricDenominator -or $Value.MetricDenominator -le 0 -or $Value.MetricNumerator -gt $Value.MetricDenominator) { Add-TfiError $Errors 'TFI_DENOMINATOR' '$.MetricDenominator' 'Numerador ou denominador incompatível.' }
            elseif ([math]::Abs([double]$Value.MetricValue - ([double]$Value.MetricNumerator / [double]$Value.MetricDenominator)) -gt 0.000000001) { Add-TfiError $Errors 'TFI_RATIO' '$.MetricValue' 'Razão incompatível com numerador e denominador.' }
        }
    }
    switch -CaseSensitive ($Contract) {
        { $_ -cin @('SourceEvent','CanonicalEvent') } {
            if (($Value.TextStatus -ceq 'Known') -ne ($null -ne $Value.Text)) { Add-TfiError $Errors 'TFI_TEXT_STATE' '$.Text' 'Estado do texto incompatível.' }
            if ($Value.EventKind -ceq 'Deleted' -and $null -ne $Value.Text) { Add-TfiError $Errors 'TFI_DELETED' '$.Text' 'Evento de exclusão não pode conter texto.' }
        }
        'SourceCapabilities' {
            if (-not $Value.ReadOnly) { Add-TfiError $Errors 'TFI_READ_ONLY' '$.ReadOnly' 'A fonte deve ser somente leitura.' }
            if ($Value.SourceMode -ceq 'Real' -and -not $Value.RequiresAuthorization) { Add-TfiError $Errors 'TFI_AUTH' '$.RequiresAuthorization' 'Fonte real exige autorização.' }
        }
        'EffectiveConfiguration' {
            if ($Value.SourceMode -ceq 'Synthetic' -and $Value.RealCollectionEnabled) { Add-TfiError $Errors 'TFI_CONFIG' '$.RealCollectionEnabled' 'Modo sintético não habilita coleta real.' }
            if ($null -ne $Value.EffectiveUntilUtc -and (ConvertTo-TfiUtc $Value.EffectiveFromUtc) -ge (ConvertTo-TfiUtc $Value.EffectiveUntilUtc)) { Add-TfiError $Errors 'TFI_PERIOD' '$.EffectiveUntilUtc' 'Vigência inválida.' }
        }
        'ConsolidatedMetric' {
            if ($Value.CoverageStatus -ceq 'Known') {
                if ($null -eq $Value.CoverageRate -or $null -eq $Value.CoverageReferenceId) { Add-TfiError $Errors 'TFI_COVERAGE' '$.CoverageRate' 'Cobertura conhecida exige taxa e referência.' }
            } elseif ($null -ne $Value.CoverageRate -or $null -ne $Value.CoverageReferenceId) { Add-TfiError $Errors 'TFI_COVERAGE' '$.CoverageRate' 'Cobertura desconhecida não possui taxa ou referência.' }
            if (($Value.AiQualityStatus -ceq 'Evaluated') -ne ($null -ne $Value.AiQualityEvaluationRef)) { Add-TfiError $Errors 'TFI_AI_QUALITY' '$.AiQualityEvaluationRef' 'Estado de avaliação incompatível.' }
            if ($Value.CompletenessStatus -ceq 'Expunged' -and $Value.ValueStatus -cne 'Expunged') { Add-TfiError $Errors 'TFI_EXPUNGED' '$.ValueStatus' 'Período expurgado exige estado explícito.' }
            if ($Value.SourceMode -ceq 'Synthetic' -and $Value.EvidenceType -cne 'Synthetic') { Add-TfiError $Errors 'TFI_EVIDENCE' '$.EvidenceType' 'Origem sintética exige evidência sintética.' }
        }
        'AiEnrichmentResult' {
            if ($Value.AiStatus -cne 'Available' -and ($Value.EvidenceCodes.Count -gt 0 -or $null -ne $Value.DeclaredConfidence)) { Add-TfiError $Errors 'TFI_AI_STATE' '$.EvidenceCodes' 'IA sem resposta disponível não produz evidência.' }
        }
        'AiQualityEvaluation' {
            if ($Value.QualityStatus -ceq 'Evaluated') {
                if ($Value.SampleSize -le 0 -or $null -eq $Value.ReferenceId) { Add-TfiError $Errors 'TFI_AI_QUALITY' '$.ReferenceId' 'Avaliação exige amostra e referência.' }
            } elseif ($null -ne $Value.Precision -or $null -ne $Value.Recall -or $null -ne $Value.F1 -or $null -ne $Value.TruePositive -or $null -ne $Value.FalsePositive -or $null -ne $Value.FalseNegative) { Add-TfiError $Errors 'TFI_AI_QUALITY' '$.Precision' 'Qualidade não avaliada exige métricas nulas.' }
        }
        'ChannelProfile' {
            if ($Value.Enabled -and ($Value.CommunicationChannel -cne 'Teams' -or 'Real' -cin $Value.AllowedSourceModes)) { Add-TfiError $Errors 'TFI_PROFILE' '$.Enabled' 'Somente o perfil Teams sintético pode estar ativo na PoC.' }
        }
    }
}

function Test-TfiContract {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Contract,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyCollection()]$Value
    )
    $errors = [System.Collections.Generic.List[object]]::new()
    try {
        $catalog = Get-TfiContractCatalog
        $definition = @($catalog.'$defs'.PSObject.Properties | Where-Object { $_.Name -ceq $Contract })
        if ($definition.Count -ne 1) { Add-TfiError $errors 'TFI_CONTRACT' '$' 'Contrato desconhecido.' }
        else {
            Test-TfiNode $Value $definition[0].Value '$' $errors
            if ($errors.Count -eq 0) { Test-TfiInvariants $Contract $Value $errors }
        }
    }
    catch {
        # Nunca incluir texto, valor de entrada, exceção bruta ou caminho local no resultado.
        Add-TfiError $errors 'TFI_VALIDATOR' '$' 'Não foi possível concluir a validação.'
    }
    return [pscustomobject]@{ IsValid = ($errors.Count -eq 0); Errors = $errors.ToArray() }
}

Export-ModuleMember -Function Get-TfiContractCatalog,Test-TfiContract
) + ')\z'),[Text.RegularExpressions.RegexOptions]::CultureInvariant,[timespan]::FromMilliseconds(100))) { Add-TfiError $Errors 'TFI_PATTERN' $Path 'Formato inválido.' }
            }
        }
        { $_ -ceq 'integer' -or $_ -ceq 'number' } {
            if ($Value -lt $Schema.minimum -or $Value -gt $Schema.maximum) { Add-TfiError $Errors 'TFI_RANGE' $Path 'Valor fora dos limites.' }
        }
    }
}

function Test-TfiInvariants {
    param([string]$Contract,$Value,$Errors)
    $names = @(Get-TfiMembers $Value | ForEach-Object { $_.Name })
    if ('PeriodStartUtc' -cin $names -and (ConvertTo-TfiUtc $Value.PeriodStartUtc) -ge (ConvertTo-TfiUtc $Value.PeriodEndUtc)) {
        Add-TfiError $Errors 'TFI_PERIOD' '$.PeriodEndUtc' 'Fim deve ser posterior ao início.'
    }
    if ('ValueStatus' -cin $names) {
        if (($Value.ValueStatus -ceq 'Observed') -ne ($null -ne $Value.MetricValue)) { Add-TfiError $Errors 'TFI_VALUE_STATE' '$.MetricValue' 'Estado e valor incompatíveis.' }
        if ($Value.Unit -ceq 'Ratio' -and $null -ne $Value.MetricValue -and $Value.MetricValue -gt 1) { Add-TfiError $Errors 'TFI_RATIO' '$.MetricValue' 'Razão fora do intervalo.' }
        if ('MetricDenominator' -cin $names -and $Value.Unit -ceq 'Ratio' -and $Value.ValueStatus -ceq 'Observed') {
            if ($null -eq $Value.MetricNumerator -or $null -eq $Value.MetricDenominator -or $Value.MetricDenominator -le 0 -or $Value.MetricNumerator -gt $Value.MetricDenominator) { Add-TfiError $Errors 'TFI_DENOMINATOR' '$.MetricDenominator' 'Numerador ou denominador incompatível.' }
            elseif ([math]::Abs([double]$Value.MetricValue - ([double]$Value.MetricNumerator / [double]$Value.MetricDenominator)) -gt 0.000000001) { Add-TfiError $Errors 'TFI_RATIO' '$.MetricValue' 'Razão incompatível com numerador e denominador.' }
        }
    }
    switch -CaseSensitive ($Contract) {
        { $_ -cin @('SourceEvent','CanonicalEvent') } {
            if (($Value.TextStatus -ceq 'Known') -ne ($null -ne $Value.Text)) { Add-TfiError $Errors 'TFI_TEXT_STATE' '$.Text' 'Estado do texto incompatível.' }
            if ($Value.EventKind -ceq 'Deleted' -and $null -ne $Value.Text) { Add-TfiError $Errors 'TFI_DELETED' '$.Text' 'Evento de exclusão não pode conter texto.' }
        }
        'SourceCapabilities' {
            if (-not $Value.ReadOnly) { Add-TfiError $Errors 'TFI_READ_ONLY' '$.ReadOnly' 'A fonte deve ser somente leitura.' }
            if ($Value.SourceMode -ceq 'Real' -and -not $Value.RequiresAuthorization) { Add-TfiError $Errors 'TFI_AUTH' '$.RequiresAuthorization' 'Fonte real exige autorização.' }
        }
        'EffectiveConfiguration' {
            if ($Value.SourceMode -ceq 'Synthetic' -and $Value.RealCollectionEnabled) { Add-TfiError $Errors 'TFI_CONFIG' '$.RealCollectionEnabled' 'Modo sintético não habilita coleta real.' }
            if ($null -ne $Value.EffectiveUntilUtc -and (ConvertTo-TfiUtc $Value.EffectiveFromUtc) -ge (ConvertTo-TfiUtc $Value.EffectiveUntilUtc)) { Add-TfiError $Errors 'TFI_PERIOD' '$.EffectiveUntilUtc' 'Vigência inválida.' }
        }
        'ConsolidatedMetric' {
            if ($Value.CoverageStatus -ceq 'Known') {
                if ($null -eq $Value.CoverageRate -or $null -eq $Value.CoverageReferenceId) { Add-TfiError $Errors 'TFI_COVERAGE' '$.CoverageRate' 'Cobertura conhecida exige taxa e referência.' }
            } elseif ($null -ne $Value.CoverageRate -or $null -ne $Value.CoverageReferenceId) { Add-TfiError $Errors 'TFI_COVERAGE' '$.CoverageRate' 'Cobertura desconhecida não possui taxa ou referência.' }
            if (($Value.AiQualityStatus -ceq 'Evaluated') -ne ($null -ne $Value.AiQualityEvaluationRef)) { Add-TfiError $Errors 'TFI_AI_QUALITY' '$.AiQualityEvaluationRef' 'Estado de avaliação incompatível.' }
            if ($Value.CompletenessStatus -ceq 'Expunged' -and $Value.ValueStatus -cne 'Expunged') { Add-TfiError $Errors 'TFI_EXPUNGED' '$.ValueStatus' 'Período expurgado exige estado explícito.' }
            if ($Value.SourceMode -ceq 'Synthetic' -and $Value.EvidenceType -cne 'Synthetic') { Add-TfiError $Errors 'TFI_EVIDENCE' '$.EvidenceType' 'Origem sintética exige evidência sintética.' }
        }
        'AiEnrichmentResult' {
            if ($Value.AiStatus -cne 'Available' -and ($Value.EvidenceCodes.Count -gt 0 -or $null -ne $Value.DeclaredConfidence)) { Add-TfiError $Errors 'TFI_AI_STATE' '$.EvidenceCodes' 'IA sem resposta disponível não produz evidência.' }
        }
        'AiQualityEvaluation' {
            if ($Value.QualityStatus -ceq 'Evaluated') {
                if ($Value.SampleSize -le 0 -or $null -eq $Value.ReferenceId) { Add-TfiError $Errors 'TFI_AI_QUALITY' '$.ReferenceId' 'Avaliação exige amostra e referência.' }
            } elseif ($null -ne $Value.Precision -or $null -ne $Value.Recall -or $null -ne $Value.F1 -or $null -ne $Value.TruePositive -or $null -ne $Value.FalsePositive -or $null -ne $Value.FalseNegative) { Add-TfiError $Errors 'TFI_AI_QUALITY' '$.Precision' 'Qualidade não avaliada exige métricas nulas.' }
        }
        'ChannelProfile' {
            if ($Value.Enabled -and ($Value.CommunicationChannel -cne 'Teams' -or 'Real' -cin $Value.AllowedSourceModes)) { Add-TfiError $Errors 'TFI_PROFILE' '$.Enabled' 'Somente o perfil Teams sintético pode estar ativo na PoC.' }
        }
    }
}

function Test-TfiContract {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Contract,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyCollection()]$Value
    )
    $errors = [System.Collections.Generic.List[object]]::new()
    try {
        $catalog = Get-TfiContractCatalog
        $definition = @($catalog.'$defs'.PSObject.Properties | Where-Object { $_.Name -ceq $Contract })
        if ($definition.Count -ne 1) { Add-TfiError $errors 'TFI_CONTRACT' '$' 'Contrato desconhecido.' }
        else {
            Test-TfiNode $Value $definition[0].Value '$' $errors
            if ($errors.Count -eq 0) { Test-TfiInvariants $Contract $Value $errors }
        }
    }
    catch {
        # Nunca incluir texto, valor de entrada, exceção bruta ou caminho local no resultado.
        Add-TfiError $errors 'TFI_VALIDATOR' '$' 'Não foi possível concluir a validação.'
    }
    return [pscustomobject]@{ IsValid = ($errors.Count -eq 0); Errors = $errors.ToArray() }
}

Export-ModuleMember -Function Get-TfiContractCatalog,Test-TfiContract
