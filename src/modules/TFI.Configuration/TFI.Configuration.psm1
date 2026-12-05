Set-StrictMode -Version Latest

function New-TfiConfigError([string]$Code,[string]$Path) {
    return [pscustomobject]@{SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Configuração rejeitada; nenhum snapshot novo foi ativado.'}
}
function New-TfiConfigFailure([string]$Code,[string]$Path) {
    return [pscustomobject]@{State='Error';SnapshotJson=$null;Error=(New-TfiConfigError $Code $Path)}
}
function Test-TfiConfigShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $p=@($Value.PSObject.Properties)
    if ($p.Count -ne $Fields.Count) { return $false }
    foreach ($member in $p) {
        if ($member.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $member.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Test-TfiConfigInt($Value,[int]$Min,[int]$Max) {
    return (($Value -is [int] -or $Value -is [long]) -and $Value -ge $Min -and $Value -le $Max)
}
function Test-TfiConfigId($Value) {
    return ($Value -is [string] -and $Value -cmatch '\A[a-z0-9][a-z0-9_.-]{0,95}\z')
}
function Test-TfiConfigNumber($Value) {
    return (($Value -is [int] -or $Value -is [long] -or $Value -is [decimal] -or $Value -is [double] -or $Value -is [single]) -and
        -not [double]::IsNaN([double]$Value) -and -not [double]::IsInfinity([double]$Value) -and $Value -ge 0 -and $Value -le 1)
}
function ConvertTo-TfiConfigUtc($Value) {
    if ($Value -is [datetime] -and $Value.Kind -eq [DateTimeKind]::Utc) { return $Value }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,7})?Z\z') { return $null }
    $parsed=[datetimeoffset]::MinValue
    if ([datetimeoffset]::TryParseExact($Value,[string[]]@("yyyy-MM-dd'T'HH:mm:ss'Z'","yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'"),[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)) { return $parsed.UtcDateTime }
    return $null
}
function Format-TfiConfigUtc([datetime]$Value) {
    return $Value.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiConfigHash([string]$Value) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Value))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function Get-TfiConfigJson($Value) {
    return (ConvertTo-Json -InputObject $Value -Depth 16 -Compress)
}
function Get-TfiTermKey($Term) {
    $s=$Term.Pattern.Normalize([Text.NormalizationForm]::FormC).Trim()
    $s=[regex]::Replace($s,'\s+',' ')
    if ($Term.IgnoreAccents) {
        $s=[regex]::Replace($s.Normalize([Text.NormalizationForm]::FormD),'\p{Mn}','').Normalize([Text.NormalizationForm]::FormC)
    }
    if ($Term.IgnoreCase) { $s=$s.ToLowerInvariant() }
    return (Get-TfiConfigJson @($Term.Category,$Term.Mode,$s,$Term.IgnoreCase,$Term.IgnoreAccents,$Term.IgnorePunctuation))
}
function Test-TfiTermCategory($Value) {
    return ($Value -is [string] -and $Value -cin @('Greeting','Farewell','Thanks','Acknowledgment','Demand','Urgency','PersonalAlias','CollectiveAlias','Interest','Technical','NeutralComplement','Informational','Social','NonWork'))
}
function Test-TfiConfigTerm($Term) {
    if (-not (Test-TfiConfigShape $Term @('Id','Category','Mode','Pattern','IgnoreCase','IgnoreAccents','IgnorePunctuation','Enabled'))) { return $false }
    if (-not (Test-TfiConfigId $Term.Id) -or -not (Test-TfiTermCategory $Term.Category) -or
        $Term.Mode -isnot [string] -or $Term.Mode -cnotin @('Exact','Phrase','Glob') -or
        $Term.Pattern -isnot [string] -or $Term.Pattern.Length -lt 1 -or $Term.Pattern.Length -gt 128 -or
        $Term.Pattern -cne $Term.Pattern.Trim() -or $Term.Pattern -cmatch '[\p{Cc}\p{Cf}]' -or
        $Term.Pattern -cnotmatch '[\p{L}\p{N}]' -or
        $Term.IgnoreCase -isnot [bool] -or $Term.IgnoreAccents -isnot [bool] -or $Term.IgnorePunctuation -isnot [bool] -or $Term.Enabled -isnot [bool]) { return $false }
    if ($Term.Mode -ceq 'Glob') {
        if ($Term.Category -cin @('PersonalAlias','CollectiveAlias','NeutralComplement') -or
            $Term.Pattern -cnotmatch '\A\*?[^*?]+\*?\z' -or $Term.Pattern -cnotmatch '\*') { return $false }
    }
    elseif ($Term.Pattern.Contains('*')) { return $false }
    if ($Term.Category -cin @('Informational','Social','NonWork') -and ($Term.Mode -cne 'Exact' -or $Term.IgnorePunctuation)) { return $false }
    if ($Term.Category -ceq 'Informational' -and $Term.Pattern -notmatch '\A(?:o|a) [\p{L}\p{M}]{2,40} (?:está disponível|foi cancelad[ao]|foi publicad[ao])\z') { return $false }
    if ($Term.Category -ceq 'Social' -and $Term.Pattern -notmatch '\A(?:feliz aniversário|parabéns pelo aniversário)\z') { return $false }
    if ($Term.Category -ceq 'NonWork' -and $Term.Pattern -notmatch '\Aassunto pessoal: [\p{L}\p{M} ]+\z') { return $false }
    if ($Term.Category -cin @('PersonalAlias','CollectiveAlias') -and $Term.IgnorePunctuation) { return $false }
    return $true
}
function Test-TfiSignalList($Value,[bool]$H1=$false,[bool]$H3=$false) {
    $extra=if ($H1) { @('ExclusiveThanksProven','ExclusiveFarewellProven','SimpleAcknowledgmentProven') } else { @() }
    if ($H3) { $extra=@($extra)+@('InformationalProven','MixedProven','SocialProven','NonWorkProven') }
    if ($Value -isnot [array] -or $Value.Rank -ne 1 -or $Value.Count -gt 16) { return $false }
    $seen=@{}
    foreach ($signal in $Value) {
        if ($signal -isnot [string] -or $signal -cnotin (@('GreetingDetected','NeutralRemainder','PersonalMention','PersonalAlias','CollectiveMention','RelevantSubject','DemandDetected','UrgencyDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected','TechnicalDetected')+@($extra)) -or $seen.ContainsKey($signal)) { return $false }
        $seen[$signal]=$true
    }
    return $true
}
function Test-TfiConfigRule($Rule,[bool]$H1=$false,[bool]$H3=$false) {
    $proofs=@{ExclusiveThanks='ExclusiveThanksProven';ExclusiveFarewell='ExclusiveFarewellProven';SimpleAcknowledgment='SimpleAcknowledgmentProven'}
    $results=@('ExclusiveGreeting','OperationalDemand','Inconclusive')
    if ($H1) { $results+=@('ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment') }
    $contentProof=@{Informational='InformationalProven';Mixed='MixedProven';Social='SocialProven';NonWork='NonWorkProven'}
    if ($H3) { $results+=@('Informational','Mixed','Social','NonWork') }
    if (-not (Test-TfiConfigShape $Rule @('Id','Enabled','Priority','AllOf','AnyOf','NoneOf','Result'))) { return $false }
    if (-not (Test-TfiConfigId $Rule.Id) -or $Rule.Enabled -isnot [bool] -or -not (Test-TfiConfigInt $Rule.Priority 1 1000) -or
        -not (Test-TfiSignalList $Rule.AllOf $H1 $H3) -or -not (Test-TfiSignalList $Rule.AnyOf $H1 $H3) -or -not (Test-TfiSignalList $Rule.NoneOf $H1 $H3) -or
        ($Rule.AllOf.Count + $Rule.AnyOf.Count) -eq 0 -or
        $Rule.Result -isnot [string] -or $Rule.Result -cnotin $results) { return $false }
    foreach ($signal in $Rule.AllOf) { if ($signal -cin $Rule.NoneOf -or $signal -cin $Rule.AnyOf) { return $false } }
    foreach ($signal in $Rule.AnyOf) { if ($signal -cin $Rule.NoneOf) { return $false } }
    if ($Rule.Result -ceq 'ExclusiveGreeting') {
        foreach ($signal in @('GreetingDetected','NeutralRemainder')) { if ($signal -cnotin $Rule.AllOf) { return $false } }
        foreach ($signal in @('PersonalMention','PersonalAlias','CollectiveMention','RelevantSubject','DemandDetected','UrgencyDetected')) { if ($signal -cnotin $Rule.NoneOf) { return $false } }
    }
    if ($H3 -and $contentProof.ContainsKey($Rule.Result) -and $contentProof[$Rule.Result] -cnotin $Rule.AllOf) { return $false }
    if ($H1 -and $proofs.ContainsKey($Rule.Result)) {
        if ($proofs[$Rule.Result] -cnotin $Rule.AllOf) { return $false }
        foreach ($signal in @('PersonalMention','PersonalAlias','CollectiveMention','RelevantSubject','DemandDetected','UrgencyDetected')) { if ($signal -cnotin $Rule.NoneOf) { return $false } }
    }
    return $true
}
function Test-TfiConfigIdList($Value) {
    if ($Value -isnot [array] -or $Value.Rank -ne 1 -or $Value.Count -gt 256) { return $false }
    $seen=@{}
    foreach ($id in $Value) {
        if (-not (Test-TfiConfigId $id) -or $seen.ContainsKey($id)) { return $false }
        $seen[$id]=$true
    }
    return $true
}
function Test-TfiConfigLayer($Layer,[string]$Scope,[datetime]$At,[bool]$H1=$false,[bool]$H3=$false) {
    if (-not (Test-TfiConfigShape $Layer @('Version','Scope','EffectiveFromUtc','EffectiveUntilUtc','MaxBatchSize','PriorityThreshold','Terms','RemoveTermIds','Rules','RemoveRuleIds'))) { return $false }
    if (-not (Test-TfiConfigId $Layer.Version) -or $Layer.Scope -isnot [string] -or $Layer.Scope -cne $Scope -or
        ($null -ne $Layer.MaxBatchSize -and -not (Test-TfiConfigInt $Layer.MaxBatchSize 1 1000)) -or
        ($null -ne $Layer.PriorityThreshold -and -not (Test-TfiConfigNumber $Layer.PriorityThreshold)) -or
        $Layer.Terms -isnot [array] -or $Layer.Terms.Rank -ne 1 -or $Layer.Terms.Count -gt 256 -or
        $Layer.Rules -isnot [array] -or $Layer.Rules.Rank -ne 1 -or $Layer.Rules.Count -gt 64 -or
        -not (Test-TfiConfigIdList $Layer.RemoveTermIds) -or -not (Test-TfiConfigIdList $Layer.RemoveRuleIds)) { return $false }
    $from=ConvertTo-TfiConfigUtc $Layer.EffectiveFromUtc
    $until=ConvertTo-TfiConfigUtc $Layer.EffectiveUntilUtc
    if ($null -eq $from -or $from -gt $At -or ($null -ne $Layer.EffectiveUntilUtc -and ($null -eq $until -or $until -le $At -or $until -le $from))) { return $false }
    $seen=@{}; $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($t in $Layer.Terms) {
        if (-not (Test-TfiConfigTerm $t) -or $seen.ContainsKey($t.Id) -or $t.Id -cin $Layer.RemoveTermIds) { return $false }
        if (($t.Category -cin @('Informational','Social','NonWork') -and -not $H3) -or ($t.Category -ceq 'NonWork' -and $Scope -cnotin @('UserGeneral','UserChannel'))) { return $false }
        $seen[$t.Id]=$true
        if ($t.Enabled -and -not $keys.Add((Get-TfiTermKey $t))) { return $false }
    }
    $seen=@{}
    foreach ($rule in $Layer.Rules) {
        if (-not (Test-TfiConfigRule $rule $H1 $H3) -or $seen.ContainsKey($rule.Id) -or $rule.Id -cin $Layer.RemoveRuleIds) { return $false }
        $seen[$rule.Id]=$true
    }
    return $true
}
function ConvertFrom-TfiTermList {
    [CmdletBinding()]
    param($Text,$Category,$Mode='Phrase',$IgnoreCase=$true,$IgnoreAccents=$false,$IgnorePunctuation=$false)
    $ErrorActionPreference='Stop'
    try {
        if ($Text -isnot [string] -or $Text.Length -gt 32768 -or -not (Test-TfiTermCategory $Category) -or
            $Mode -isnot [string] -or $Mode -cnotin @('Exact','Phrase') -or $IgnoreCase -isnot [bool] -or $IgnoreAccents -isnot [bool] -or $IgnorePunctuation -isnot [bool]) {
            throw 'Entrada inválida.'
        }
        $parts=[Collections.Generic.List[string]]::new()
        $buffer=[Text.StringBuilder]::new()
        for ($i=0;$i -lt $Text.Length;$i++) {
            $ch=$Text[$i]
            if ($ch -eq [char]92) {
                $i++
                if ($i -ge $Text.Length -or $Text[$i] -notin @([char]92,[char]59)) { throw 'Escape inválido.' }
                $null=$buffer.Append($Text[$i])
            } elseif ($ch -eq [char]59) {
                $parts.Add($buffer.ToString()); $null=$buffer.Clear()
            } else { $null=$buffer.Append($ch) }
            if ($parts.Count -gt 256) { throw 'Limite excedido.' }
        }
        $parts.Add($buffer.ToString())
        $terms=[Collections.Generic.List[object]]::new(); $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($part in $parts) {
            $pattern=$part.Trim().Normalize([Text.NormalizationForm]::FormC)
            if ($pattern.Length -eq 0) { continue }
            $kind=$Mode
            if ($pattern.Contains('*')) { $kind='Glob' }
            $term=[pscustomobject][ordered]@{Id='pending';Category=$Category;Mode=$kind;Pattern=$pattern;IgnoreCase=$IgnoreCase;IgnoreAccents=$IgnoreAccents;IgnorePunctuation=$IgnorePunctuation;Enabled=$true}
            if (-not (Test-TfiConfigTerm $term)) { throw 'Termo inválido.' }
            $key=Get-TfiTermKey $term
            if (-not $seen.Add($key)) { continue }
            $term.Id='term-'+(Get-TfiConfigHash $key)
            $terms.Add($term)
            if ($terms.Count -gt 256) { throw 'Limite excedido.' }
        }
        return [pscustomobject]@{State='Available';Terms=$terms.ToArray();Error=$null}
    } catch {
        return [pscustomobject]@{State='Error';Terms=@();Error=(New-TfiConfigError 'TFI_CFG_TERMS' '$.Text')}
    }
}
function Resolve-TfiConfiguration {
    [CmdletBinding()]
    param($ApplicationConfiguration,$ChannelProfile,$SourcePort,$ProductDefaults,$ChannelDefaults=$null,$UserGeneral=$null,$UserChannel=$null,$AsOfUtc)
    $ErrorActionPreference='Stop'
    try {
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        $app=$ApplicationConfiguration; $profile=$ChannelProfile
        $at=ConvertTo-TfiConfigUtc $AsOfUtc
        if ($null -eq $at -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) {
            return (New-TfiConfigFailure 'TFI_CFG_INPUT' '$.Configuration')
        }
        # Política fixa desta PoC, não fornecida pelas preferências.
        if ($app.CommunicationChannel -cne 'Teams' -or $app.SourceMode -cne 'Synthetic' -or $app.AiEnabled -or $app.RealCollectionEnabled -or
            -not $profile.Enabled -or $profile.CommunicationChannel -cne $app.CommunicationChannel -or
            $profile.ChannelProfileVersion -cne $app.ChannelProfileVersion -or $app.SourceMode -cnotin $profile.AllowedSourceModes -or
            $profile.GreetingScope -cne 'WholeMessage') {
            return (New-TfiConfigFailure 'TFI_CFG_POLICY' '$.Configuration')
        }
        if (-not (Test-TfiConfigShape $SourcePort @('PortVersion','MaxBatchSize','Capabilities')) -or $SourcePort.PortVersion -isnot [string] -or $SourcePort.PortVersion -cne '1.0' -or
            -not (Test-TfiConfigInt $SourcePort.MaxBatchSize 1 1000) -or
            -not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value $SourcePort.Capabilities).IsValid) {
            return (New-TfiConfigFailure 'TFI_CFG_PORT' '$.SourcePort')
        }
        $cap=$SourcePort.Capabilities
        if ($cap.CommunicationChannel -cne 'Teams' -or $cap.SourceMode -cne 'Synthetic' -or $cap.ClientSurface -cne 'Synthetic' -or
            -not $cap.ReadOnly -or $cap.RequiresAuthorization -or -not $cap.SupportsResume) {
            return (New-TfiConfigFailure 'TFI_CFG_POLICY' '$.SourcePort')
        }
        if ($null -eq $ProductDefaults) { return (New-TfiConfigFailure 'TFI_CFG_LAYER' '$.ProductDefaults') }
        $h3=$null -ne $ProductDefaults.PSObject.Properties['Version'] -and $ProductDefaults.Version -ceq 'sem03h3-product-1.0'
        $h1=$h3 -or ($null -ne $ProductDefaults.PSObject.Properties['Version'] -and $ProductDefaults.Version -cin @('sem03h1-product-1.0','sem03h2-product-1.0'))
        $layers=[ordered]@{ProductDefault=$ProductDefaults;ChannelDefault=$ChannelDefaults;UserGeneral=$UserGeneral;UserChannel=$UserChannel}
        $terms=@{}; $rules=@{}; $versions=[ordered]@{}
        $from=[datetime]::MinValue; $until=$null
        $limit=[int]$app.MaxBatchSize; $threshold=$null; $origin='ProductDefault'
        foreach ($scope in $layers.Keys) {
            $layer=$layers[$scope]
            if ($null -eq $layer) { continue }
            if (-not (Test-TfiConfigLayer $layer $scope $at $h1 $h3)) { return (New-TfiConfigFailure 'TFI_CFG_LAYER' ('$.'+$scope)) }
            $versions[$scope]=$layer.Version
            $start=ConvertTo-TfiConfigUtc $layer.EffectiveFromUtc
            $end=ConvertTo-TfiConfigUtc $layer.EffectiveUntilUtc
            if ($start -gt $from) { $from=$start }
            if ($null -ne $end -and ($null -eq $until -or $end -lt $until)) { $until=$end }
            if ($null -ne $layer.MaxBatchSize) { $limit=[int]$layer.MaxBatchSize }
            if ($null -ne $layer.PriorityThreshold) { $threshold=[double]$layer.PriorityThreshold }
            foreach ($id in $layer.RemoveTermIds) { $terms.Remove($id) }
            foreach ($t in $layer.Terms) { $terms[$t.Id]=[pscustomobject]@{Definition=$t;Origin=$scope} }
            foreach ($id in $layer.RemoveRuleIds) { $rules.Remove($id) }
            foreach ($rule in $layer.Rules) { $rules[$rule.Id]=[pscustomobject]@{Definition=$rule;Origin=$scope} }
            if ($scope -ceq 'ChannelDefault') { $origin='ChannelProfile' }
            elseif ($scope -cin @('UserGeneral','UserChannel')) { $origin='User' }
        }
        if ($null -eq $threshold -or $terms.Count -gt 256 -or $rules.Count -gt 64) { return (New-TfiConfigFailure 'TFI_CFG_LIMIT' '$.Snapshot') }
        $limit=[Math]::Min([int]$app.MaxBatchSize,[Math]::Min([int]$SourcePort.MaxBatchSize,$limit))
        $termList=[Collections.Generic.List[object]]::new(); $ruleList=[Collections.Generic.List[object]]::new()
        $greetings=[Collections.Generic.List[string]]::new(); $priorities=@{}
        $rank=@{ProductDefault=0;ChannelDefault=1;UserGeneral=2;UserChannel=3}
        $winners=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $ids=[string[]]@($terms.Keys); [Array]::Sort($ids,[StringComparer]::Ordinal)
        foreach ($id in $ids) {
            $row=$terms[$id]; $t=$row.Definition
            if (-not $t.Enabled) { continue }
            $key=Get-TfiTermKey $t
            if ($winners.ContainsKey($key)) {
                $prior=$winners[$key]
                if ($prior.Origin -ceq $row.Origin) { return (New-TfiConfigFailure 'TFI_CFG_CONFLICT' '$.Terms') }
                if ($rank[$prior.Origin] -gt $rank[$row.Origin]) { continue }
            }
            $winners[$key]=$row
        }
        foreach ($id in $ids) {
            $row=$terms[$id]; $t=$row.Definition
            if ($t.Enabled) {
                $key=Get-TfiTermKey $t
                if ($winners[$key].Definition.Id -cne $t.Id) { continue }
                if ($t.Category -ceq 'Greeting') { $greetings.Add($t.Pattern) }
            }
            $termList.Add($row)
        }
        if ($greetings.Count -gt 128) { return (New-TfiConfigFailure 'TFI_CFG_LIMIT' '$.GreetingTerms') }
        $ids=[string[]]@($rules.Keys); [Array]::Sort($ids,[StringComparer]::Ordinal)
        foreach ($id in $ids) {
            $row=$rules[$id]; $rule=$row.Definition
            if ($rule.Enabled) {
                if ($priorities.ContainsKey([int]$rule.Priority)) { return (New-TfiConfigFailure 'TFI_CFG_CONFLICT' '$.Rules') }
                $priorities[[int]$rule.Priority]=$true
            }
            $ruleList.Add($row)
        }
        $untilText=$null
        if ($null -ne $until) { $untilText=Format-TfiConfigUtc $until }
        $effective=[pscustomobject][ordered]@{
            SchemaVersion='1.0';CommunicationChannel='Teams';SourceMode='Synthetic';InstanceId=$cap.InstanceId
            PolicyVersion='poc-synthetic-01';ConfigurationVersion='pending';ChannelProfileVersion=$profile.ChannelProfileVersion
            EffectiveFromUtc=(Format-TfiConfigUtc $from);EffectiveUntilUtc=$untilText;AiEnabled=$false;RealCollectionEnabled=$false
            RuleVersion='1.0';Origin=$origin;GreetingTerms=$greetings.ToArray();PriorityThreshold=$threshold
        }
        $resolvedApp=[pscustomobject][ordered]@{
            SchemaVersion='1.0';ConfigurationVersion='pending';CommunicationChannel='Teams';SourceMode='Synthetic'
            AiEnabled=$false;RealCollectionEnabled=$false;BusinessTimeZone=$app.BusinessTimeZone
            ChannelProfileVersion=$profile.ChannelProfileVersion;MaxBatchSize=$limit
        }
        # Apenas identidade e limites declarados; disponibilidade observada não é configuração.
        $source=[pscustomobject][ordered]@{
            CommunicationChannel=$cap.CommunicationChannel;SourceMode=$cap.SourceMode;InstanceId=$cap.InstanceId
            SourceAdapterId=$cap.SourceAdapterId;SourceAdapterVersion=$cap.SourceAdapterVersion;ClientSurface=$cap.ClientSurface
            PortVersion=$SourcePort.PortVersion;MaxBatchSize=$SourcePort.MaxBatchSize;ReadOnly=$cap.ReadOnly
            RequiresAuthorization=$cap.RequiresAuthorization;SupportsResume=$cap.SupportsResume
            ObservableEventKinds=@($cap.ObservableEventKinds);SupportedFields=@($cap.SupportedFields);LimitationCodes=@($cap.LimitationCodes)
        }
        $snapshot=[pscustomobject][ordered]@{
            SnapshotVersion='1.0';BaseConfigurationVersion=$app.ConfigurationVersion;LayerVersions=[pscustomobject]$versions
            EffectiveConfiguration=$effective;ApplicationConfiguration=$resolvedApp;ChannelProfile=$profile;SourceIdentity=$source
            DictionaryDigest=(Get-TfiConfigHash (Get-TfiConfigJson $termList.ToArray()))
            RuleDigest=(Get-TfiConfigHash (Get-TfiConfigJson $ruleList.ToArray()))
            Terms=$termList.ToArray();Rules=$ruleList.ToArray()
        }
        $version='cfg-'+(Get-TfiConfigHash (Get-TfiConfigJson $snapshot))
        $effective.ConfigurationVersion=$version; $resolvedApp.ConfigurationVersion=$version
        if (-not (TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $effective).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $resolvedApp).IsValid) {
            return (New-TfiConfigFailure 'TFI_CFG_CONTRACT' '$.Snapshot')
        }
        # String imutável e destacada dos objetos de entrada. Nunca persistir/publicar conteúdo pessoal.
        return [pscustomobject]@{State='Available';SnapshotJson=(Get-TfiConfigJson $snapshot);Error=$null}
    } catch { return (New-TfiConfigFailure 'TFI_CFG_INTERNAL' '$') }
}
Export-ModuleMember -Function Resolve-TfiConfiguration,ConvertFrom-TfiTermList
