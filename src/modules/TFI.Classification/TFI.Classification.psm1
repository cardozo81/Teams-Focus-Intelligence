Set-StrictMode -Version Latest

function New-TfiClassificationError([string]$Code,[string]$Path) {
    return [pscustomobject]@{State='Error';Classification=$null;Error=[pscustomobject]@{
        SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Classificação rejeitada; nenhum resultado foi entregue.'}}
}
function Test-TfiClassificationShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $members=@($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($m in $members) {
        if ($m.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $m.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Get-TfiClassificationHash([string]$Text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Text))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function ConvertTo-TfiClassificationUtc($Value) {
    if ($Value -is [datetime]) {
        if ($Value.Kind -ne [DateTimeKind]::Utc) { throw 'UTC inválido.' }
        return $Value
    }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,7})?Z\z') { throw 'UTC inválido.' }
    return [datetimeoffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}
function Get-TfiRuleTruth($Rule,$Signals) {
    $unknown=$false
    foreach ($name in $Rule.AllOf) {
        if ($Signals[$name] -ceq 'No') { return 'No' }
        if ($Signals[$name] -ceq 'Unknown') { $unknown=$true }
    }
    if ($Rule.AnyOf.Count -gt 0) {
        $yes=$false; $maybe=$false
        foreach ($name in $Rule.AnyOf) {
            if ($Signals[$name] -ceq 'Yes') { $yes=$true }
            if ($Signals[$name] -ceq 'Unknown') { $maybe=$true }
        }
        if (-not $yes) {
            if (-not $maybe) { return 'No' }
            $unknown=$true
        }
    }
    foreach ($name in $Rule.NoneOf) {
        if ($Signals[$name] -ceq 'Yes') { return 'No' }
        if ($Signals[$name] -ceq 'Unknown') { $unknown=$true }
    }
    if ($unknown) { return 'Unknown' }
    return 'Yes'
}
function Get-TfiMessageClassification {
    [CmdletBinding()]
    param($MessageAnalysis,$CanonicalEvent,$SnapshotJson)
    $ErrorActionPreference='Stop'
    try {
        $a=$MessageAnalysis; $e=$CanonicalEvent
        $common=@('SchemaVersion','CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','EventId','EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')
        $eventFields=$common+@('DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text')
        $analysisFields=$common+@('FormalMention','TextReference','ExclusiveGreeting','DemandSignal','EvidenceCodes','LimitationCodes')
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        if (-not (Test-TfiClassificationShape $e $eventFields) -or -not (Test-TfiClassificationShape $a $analysisFields) -or
            -not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $e).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract MessageAnalysis -Value $a).IsValid) {
            return (New-TfiClassificationError 'TFI_CLS_CONTRACT' '$.Input')
        }
        foreach ($name in $common) {
            if ($name -ceq 'ProcessedAtUtc') {
                if ((ConvertTo-TfiClassificationUtc $e.$name) -ne (ConvertTo-TfiClassificationUtc $a.$name)) { return (New-TfiClassificationError 'TFI_CLS_LINEAGE' '$.Analysis') }
            } elseif ($e.$name -cne $a.$name) { return (New-TfiClassificationError 'TFI_CLS_LINEAGE' '$.Analysis') }
        }
        if ($a.FormalMention -cne $e.FormalMention -or $e.EventKind -cnotin @('Created','Edited') -or
            ($e.EventKind -ceq 'Created' -and $e.EventRevision -ne 1) -or ($e.EventKind -ceq 'Edited' -and $e.EventRevision -lt 2)) {
            return (New-TfiClassificationError 'TFI_CLS_LINEAGE' '$.Analysis')
        }
        if ($e.CommunicationChannel -cne 'Teams' -or $e.SourceMode -cne 'Synthetic' -or $e.ClientSurface -cne 'Synthetic' -or $e.PolicyVersion -cne 'poc-synthetic-01') {
            return (New-TfiClassificationError 'TFI_CLS_POLICY' '$.Input')
        }
        if ($SnapshotJson -isnot [string] -or $SnapshotJson.Length -lt 1 -or $SnapshotJson.Length -gt 1048576 -or $a.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z') {
            return (New-TfiClassificationError 'TFI_CLS_SNAPSHOT' '$.Snapshot')
        }
        $needle='"ConfigurationVersion":"'+$a.ConfigurationVersion+'"'; $marker='"ConfigurationVersion":"pending"'
        $original=$SnapshotJson.Replace($needle,$marker)
        if (($SnapshotJson.Length-$original.Length) -ne (2*($needle.Length-$marker.Length)) -or $a.ConfigurationVersion -cne ('cfg-'+(Get-TfiClassificationHash $original))) {
            return (New-TfiClassificationError 'TFI_CLS_SNAPSHOT' '$.Snapshot')
        }
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $s=ConvertFrom-Json -InputObject $SnapshotJson -DateKind String }
        else { $s=ConvertFrom-Json -InputObject $SnapshotJson }
        if (-not (Test-TfiClassificationShape $s @('SnapshotVersion','BaseConfigurationVersion','LayerVersions','EffectiveConfiguration','ApplicationConfiguration','ChannelProfile','SourceIdentity','DictionaryDigest','RuleDigest','Terms','Rules')) -or
            $s.SnapshotVersion -cne '1.0' -or $s.Rules -isnot [array] -or $s.Rules.Rank -ne 1 -or $s.Rules.Count -gt 64 -or
            $s.Terms -isnot [array] -or $s.Terms.Rank -ne 1 -or $s.Terms.Count -gt 256) { return (New-TfiClassificationError 'TFI_CLS_SNAPSHOT' '$.Snapshot') }
        $cfg=$s.EffectiveConfiguration; $app=$s.ApplicationConfiguration; $profile=$s.ChannelProfile
        if (-not (TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $cfg).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) { return (New-TfiClassificationError 'TFI_CLS_CONTRACT' '$.Snapshot') }
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','PolicyVersion','ConfigurationVersion','ChannelProfileVersion')) {
            if ($cfg.$name -cne $a.$name) { return (New-TfiClassificationError 'TFI_CLS_LINEAGE' '$.Snapshot') }
        }
        foreach ($name in @('CommunicationChannel','SourceMode','ConfigurationVersion','ChannelProfileVersion')) {
            if ($app.$name -cne $a.$name) { return (New-TfiClassificationError 'TFI_CLS_LINEAGE' '$.Snapshot') }
        }
        if (-not (Test-TfiClassificationShape $s.SourceIdentity @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','PortVersion','MaxBatchSize','ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes'))) { return (New-TfiClassificationError 'TFI_CLS_SNAPSHOT' '$.Snapshot.SourceIdentity') }
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')) {
            if ($s.SourceIdentity.$name -cne $a.$name) { return (New-TfiClassificationError 'TFI_CLS_LINEAGE' '$.Snapshot') }
        }
        if ($cfg.AiEnabled -or $cfg.RealCollectionEnabled -or $app.AiEnabled -or $app.RealCollectionEnabled -or
            $cfg.RuleVersion -cne '1.0' -or -not $profile.Enabled -or $profile.CommunicationChannel -cne 'Teams' -or
            $profile.ChannelProfileVersion -cne $a.ChannelProfileVersion -or 'Synthetic' -cnotin $profile.AllowedSourceModes -or
            $profile.GreetingScope -cne 'WholeMessage' -or $s.SourceIdentity.PortVersion -cne '1.0' -or
            $s.SourceIdentity.ReadOnly -isnot [bool] -or -not $s.SourceIdentity.ReadOnly -or
            $s.SourceIdentity.RequiresAuthorization -isnot [bool] -or $s.SourceIdentity.RequiresAuthorization) {
            return (New-TfiClassificationError 'TFI_CLS_POLICY' '$.Snapshot')
        }
        $at=ConvertTo-TfiClassificationUtc $a.ProcessedAtUtc
        if ($at -lt (ConvertTo-TfiClassificationUtc $e.ObservedAtUtc) -or $at -lt (ConvertTo-TfiClassificationUtc $cfg.EffectiveFromUtc) -or
            ($null -ne $cfg.EffectiveUntilUtc -and $at -ge (ConvertTo-TfiClassificationUtc $cfg.EffectiveUntilUtc))) { return (New-TfiClassificationError 'TFI_CLS_VIGENCY' '$.Input') }

        $h3=$null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h3-product-1.0'
        $h2=$h3 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h2-product-1.0')
        $h1=$h2 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h1-product-1.0')
        $proofMap=@{ExclusiveThanks='ExclusiveThanksProven';ExclusiveFarewell='ExclusiveFarewellProven';SimpleAcknowledgment='SimpleAcknowledgmentProven'}
        $detectedMap=@{ExclusiveThanks='ThanksDetected';ExclusiveFarewell='FarewellDetected';SimpleAcknowledgment='AcknowledgmentDetected'}
        $methodCode=if ($h3) {'LexicalMethodV1_3'} elseif ($h2) {'LexicalMethodV1_2'} elseif ($h1) {'LexicalMethodV1_1'} else {'LexicalMethodV1'}
        $ruleCode=if ($h3) {'ClassificationRulesV1_3'} elseif ($h2) {'ClassificationRulesV1_2'} elseif ($h1) {'ClassificationRulesV1_1'} else {'ClassificationRulesV1'}
        $allowedResults=@('ExclusiveGreeting','OperationalDemand','Inconclusive')
        if ($h1) { $allowedResults+=@('ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment') }
        $contentMap=@{Informational='InformationalProven';Mixed='MixedProven';Social='SocialProven';NonWork='NonWorkProven'}
        if ($h3) { $allowedResults+=@('Informational','Mixed','Social','NonWork') }
        # Vocabulário fechado: nunca propagar códigos livres recebidos como texto.
        $allowedEvidence=@($methodCode,'GreetingDetected','NeutralRemainder','NeutralComplementDetected','PersonalAlias','CollectiveReference','DemandTermMatched','DemandDetected','RelevantSubject','UrgencyDetected','TechnicalDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected')
        if ($h1) { $allowedEvidence+=@('ExclusiveThanksProven','ExclusiveFarewellProven','SimpleAcknowledgmentProven') }
        $allowedLimits=@('LexicalNotSemantic','FormalTargetNotObservable','TextUnknown','TextUnsupported','TextUnavailable','AliasNotIdentity','ReferenceAmbiguous','ReferenceTermsAbsent','DemandContextAmbiguous','DemandAbsenceNotProven','GreetingTermsAbsent','NeutralRemainderNotProven','AddressingUnknown')
        if ($h2) { $allowedEvidence+=@('ImplicitDemandProven'); $allowedLimits+=@('DemandOptionalAmbiguous') }
        if ($h3) { $allowedEvidence+=@('InformationalProven','MixedProven','SocialProven','NonWorkProven'); $allowedEvidence+=@('IndependentDemandProven') }
        if ($methodCode -cnotin $a.EvidenceCodes -or 'LexicalNotSemantic' -cnotin $a.LimitationCodes) { return (New-TfiClassificationError 'TFI_CLS_METHOD' '$.Analysis') }
        foreach ($c in $a.EvidenceCodes) { if ($c -cnotin $allowedEvidence) { return (New-TfiClassificationError 'TFI_CLS_METHOD' '$.Analysis.EvidenceCodes') } }
        foreach ($c in $a.LimitationCodes) { if ($c -cnotin $allowedLimits) { return (New-TfiClassificationError 'TFI_CLS_METHOD' '$.Analysis.LimitationCodes') } }
        $known=$e.TextStatus -ceq 'Known'
        $conflict=$false
        $proven=@()
        if ($h1) { $proven=@($proofMap.Keys | Where-Object { $proofMap[$_] -cin $a.EvidenceCodes }) }
        if ($proven.Count -gt 1) { $conflict=$true }
        if ($proven.Count -eq 1) {
            $detected=$detectedMap[$proven[0]]
            if (-not $known -or $a.FormalMention -cne 'No' -or $a.TextReference -cne 'No' -or $a.DemandSignal -cne 'No' -or $a.ExclusiveGreeting -cne 'No' -or
                $detected -cnotin $a.EvidenceCodes -or @($a.EvidenceCodes | Where-Object { $_ -cin (@('DemandDetected','DemandTermMatched','PersonalAlias','CollectiveReference','RelevantSubject','UrgencyDetected','TechnicalDetected')+@(@('GreetingDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected') | Where-Object { $_ -cne $detected })) }).Count -gt 0) { $conflict=$true }
        }
        if ($h2 -and (('DemandOptionalAmbiguous' -cin $a.LimitationCodes -and $a.DemandSignal -cne 'Unknown') -or
            ('ImplicitDemandProven' -cin $a.EvidenceCodes -and ($a.DemandSignal -cne 'Yes' -or $e.ConversationKind -cne 'Direct' -or $e.Direction -cnotin @('Received','Sent') -or $e.FormalMention -cne 'No')))) { $conflict=$true }
        $contentProven=@()
        if ($h3) { $contentProven=@($contentMap.Keys | Where-Object { $contentMap[$_] -cin $a.EvidenceCodes }) }
        if ($contentProven.Count -gt 1 -or ($contentProven.Count -eq 1 -and (-not $known -or $a.DemandSignal -cne 'Unknown' -or $a.ExclusiveGreeting -cne 'No' -or $a.FormalMention -cne 'No' -or $a.TextReference -cne 'No' -or $e.Direction -cnotin @('Received','Sent') -or @($a.EvidenceCodes | Where-Object { $_ -cin @('DemandTermMatched','DemandDetected','UrgencyDetected','PersonalAlias','CollectiveReference','RelevantSubject','TechnicalDetected','ExclusiveThanksProven','ExclusiveFarewellProven','SimpleAcknowledgmentProven','ImplicitDemandProven','IndependentDemandProven') }).Count -gt 0))) { $conflict=$true }
        if ($h3 -and 'IndependentDemandProven' -cin $a.EvidenceCodes -and ($a.DemandSignal -cne 'Yes' -or $e.ConversationKind -cne 'Direct' -or $e.Direction -cnotin @('Received','Sent') -or $e.FormalMention -cne 'No')) { $conflict=$true }
        $hasDemand='DemandDetected' -cin $a.EvidenceCodes
        $hasRef='PersonalAlias' -cin $a.EvidenceCodes -or 'CollectiveReference' -cin $a.EvidenceCodes
        if ($hasDemand -ne ($a.DemandSignal -ceq 'Yes') -or $hasRef -ne ($a.TextReference -ceq 'Yes') -or
            ($a.DemandSignal -ceq 'No' -and $a.ExclusiveGreeting -cne 'Yes' -and $proven.Count -ne 1) -or
            ($a.DemandSignal -ceq 'Yes' -and 'DemandTermMatched' -cnotin $a.EvidenceCodes)) { $conflict=$true }
        if (-not $known -and ($a.EvidenceCodes.Count -ne 1 -or $a.ExclusiveGreeting -cne 'Unknown' -or $a.DemandSignal -cne 'Unknown' -or $a.TextReference -cne 'Unknown')) { $conflict=$true }
        if ($a.ExclusiveGreeting -ceq 'Yes') {
            if (-not $known -or $a.FormalMention -cne 'No' -or $a.TextReference -cne 'No' -or $a.DemandSignal -cne 'No' -or
                'GreetingDetected' -cnotin $a.EvidenceCodes -or 'NeutralRemainder' -cnotin $a.EvidenceCodes -or
                @($a.EvidenceCodes | Where-Object { $_ -cin @('DemandTermMatched','UrgencyDetected','RelevantSubject','TechnicalDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected','PersonalAlias','CollectiveReference') }).Count -gt 0) { $conflict=$true }
        }

        $categories=@('Greeting','NeutralComplement','PersonalAlias','CollectiveAlias','Interest','Urgency','Farewell','Thanks','Acknowledgment','Technical','Demand')
        if ($h3) { $categories+=@('Informational','Social','NonWork') }
        $active=@{}
        foreach ($entry in $s.Terms) {
            if (-not (Test-TfiClassificationShape $entry @('Definition','Origin')) -or $entry.Origin -cnotin @('ProductDefault','ChannelDefault','UserGeneral','UserChannel') -or
                -not (Test-TfiClassificationShape $entry.Definition @('Id','Category','Mode','Pattern','IgnoreCase','IgnoreAccents','IgnorePunctuation','Enabled')) -or
                $entry.Definition.Category -cnotin $categories -or $entry.Definition.Enabled -isnot [bool]) { return (New-TfiClassificationError 'TFI_CLS_SNAPSHOT' '$.Snapshot.Terms') }
            if ($entry.Definition.Enabled) { $active[$entry.Definition.Category]=$true }
        }
        if ($contentProven.Count -eq 1) {
            $category=$contentProven[0]
            if (($category -cne 'Mixed' -and -not $active.ContainsKey($category)) -or ($category -ceq 'Mixed' -and -not ($active.ContainsKey('Informational') -or $active.ContainsKey('Social')))) { $conflict=$true }
        }
        $signals=[ordered]@{}
        $map=[ordered]@{GreetingDetected='Greeting';PersonalAlias='PersonalAlias';RelevantSubject='Interest';UrgencyDetected='Urgency';FarewellDetected='Farewell';ThanksDetected='Thanks';AcknowledgmentDetected='Acknowledgment';TechnicalDetected='Technical'}
        foreach ($name in $map.Keys) {
            $signals[$name]='Unknown'
            if ($name -cin $a.EvidenceCodes) {
                $signals[$name]='Yes'
                if (-not $active.ContainsKey($map[$name])) { $conflict=$true }
            } elseif ($known -and $active.ContainsKey($map[$name])) { $signals[$name]='No' }
        }
        # A prova estrita já exclui sinais lexicais conflitantes, inclusive famílias sem termos.
        if ($a.ExclusiveGreeting -ceq 'Yes' -or $proven.Count -eq 1) {
            foreach ($name in @('PersonalAlias','RelevantSubject','UrgencyDetected')) { $signals[$name]='No' }
        }
        $signals['NeutralRemainder']='Unknown'
        if ('NeutralRemainder' -cin $a.EvidenceCodes) { $signals['NeutralRemainder']='Yes' }
        elseif ($known -and $signals.GreetingDetected -ceq 'Yes') { $signals['NeutralRemainder']='No' }
        if ($h1) {
            foreach ($key in $proofMap.Keys) {
                $signals[$proofMap[$key]]=if (-not $known) {'Unknown'} elseif ($key -cin $proven) {'Yes'} else {'No'}
            }
        }
        if ($h1 -and $proven.Count -eq 1) {
            $signals['GreetingDetected']='No'; $signals['NeutralRemainder']='No'
        }
        if ($h3) { foreach ($category in $contentMap.Keys) { $signals[$contentMap[$category]]=if (-not $known) {'Unknown'} elseif ($category -cin $contentProven) {'Yes'} else {'No'} } }
        $signals['DemandDetected']=$a.DemandSignal
        $signals['PersonalMention']='Unknown'; $signals['CollectiveMention']='Unknown'
        if ($a.FormalMention -ceq 'No') { $signals['PersonalMention']='No'; $signals['CollectiveMention']='No' }
        # CollectiveMention é uma condição de veto, não uma atribuição formal de alvo.
        if ('CollectiveReference' -cin $a.EvidenceCodes) { $signals['CollectiveMention']='Yes' }

        $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $priorities=[Collections.Generic.HashSet[int]]::new()
        $rules=[Collections.Generic.List[object]]::new()
        foreach ($entry in $s.Rules) {
            if (-not (Test-TfiClassificationShape $entry @('Definition','Origin')) -or $entry.Origin -cnotin @('ProductDefault','ChannelDefault','UserGeneral','UserChannel')) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
            $rule=$entry.Definition
            if (-not (Test-TfiClassificationShape $rule @('Id','Enabled','Priority','AllOf','AnyOf','NoneOf','Result')) -or
                $rule.Id -isnot [string] -or $rule.Id -cnotmatch '\A[a-z0-9][a-z0-9_.-]{0,95}\z' -or -not $ids.Add($rule.Id) -or
                $rule.Enabled -isnot [bool] -or ($rule.Priority -isnot [int] -and $rule.Priority -isnot [long]) -or $rule.Priority -lt 1 -or $rule.Priority -gt 1000 -or
                $rule.Result -cnotin $allowedResults) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
            $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($field in @('AllOf','AnyOf','NoneOf')) {
                $list=$rule.$field
                if ($list -isnot [array] -or $list.Rank -ne 1 -or $list.Count -gt 16) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
                foreach ($name in $list) {
                    if ($name -isnot [string] -or $name -cnotin @($signals.Keys) -or -not $seen.Add($name)) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
                }
            }
            if ($h3 -and $contentMap.ContainsKey($rule.Result) -and $contentMap[$rule.Result] -cnotin $rule.AllOf) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
            if ($h1 -and $proofMap.ContainsKey($rule.Result)) {
                if ($proofMap[$rule.Result] -cnotin $rule.AllOf -or @(@('PersonalMention','PersonalAlias','CollectiveMention','RelevantSubject','DemandDetected','UrgencyDetected') | Where-Object { $_ -cnotin $rule.NoneOf }).Count -gt 0) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
            }
            if (($rule.AllOf.Count+$rule.AnyOf.Count) -eq 0) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
            if ($rule.Enabled) {
                if (-not $priorities.Add([int]$rule.Priority)) { return (New-TfiClassificationError 'TFI_CLS_RULE' '$.Snapshot.Rules') }
                $rules.Add($rule)
            }
        }
        $reasons=[Collections.Generic.List[string]]::new(); $limits=[Collections.Generic.List[string]]::new()
        $reasons.Add($ruleCode)
        foreach ($c in $allowedEvidence) { if ($c -cin $a.EvidenceCodes) { $reasons.Add($c) } }
        foreach ($c in $allowedLimits) { if ($c -cin $a.LimitationCodes) { $limits.Add($c) } }
        $limits.Add('ResponsibilityNotEstablished'); $limits.Add('NoEmpiricalConfidence')
        $primary='Inconclusive'; $method='Inconclusive'; $confidence=$null
        $relevance='Inconclusive'; $urgency='Unknown'; $involvement='Unknown'; $action='Unknown'; $priority='PX'
        if ($e.Direction -ceq 'Unknown') { $limits.Add('DirectionUnknown') }
        elseif ($e.Direction -ceq 'Sent') { $reasons.Add('DirectionSent') }
        else { $reasons.Add('DirectionReceived') }
        if ($hasRef -or $a.FormalMention -ceq 'Yes' -or $e.ConversationKind -ceq 'Direct') { $involvement='Potential' }
        if ($signals.UrgencyDetected -ceq 'Yes' -and -not ($h3 -and 'IndependentDemandProven' -cin $a.EvidenceCodes)) { $urgency='High' }
        if ($conflict) { $limits.Add('EvidenceConflict') }
        elseif (-not $known) { $limits.Add('ClassificationTextUnavailable') }
        else {
            $selected=$null; $blocked=$false
            foreach ($rule in @($rules.ToArray() | Sort-Object -Property Priority)) {
                if ($h3 -and $contentProven.Count -eq 1 -and $rule.Result -ceq 'OperationalDemand' -and $a.DemandSignal -ceq 'Unknown') { continue }
                $truth=Get-TfiRuleTruth $rule $signals
                if ($truth -ceq 'Unknown') { $blocked=$true; break }
                if ($truth -ceq 'Yes') { $selected=$rule; break }
            }
            if ($blocked) { $limits.Add('HigherRuleUnknown') }
            elseif ($null -eq $selected) { $limits.Add('NoApplicableRule') }
            elseif ($selected.Result -ceq 'Inconclusive') { $reasons.Add('RuleInconclusive') }
            elseif ($selected.Result -ceq 'ExclusiveGreeting' -and $a.ExclusiveGreeting -cne 'Yes') { $limits.Add('ExclusiveGreetingNotProven') }
            elseif ($h1 -and $proofMap.ContainsKey($selected.Result) -and $selected.Result -cnotin $proven) { $limits.Add('ExclusiveProtocolNotProven') }
            elseif ($h3 -and $contentMap.ContainsKey($selected.Result) -and ($selected.Result -cnotin $contentProven -or $a.DemandSignal -cne 'Unknown')) { $limits.Add('ContentFormNotProven') }
            elseif ($selected.Result -ceq 'OperationalDemand' -and $a.DemandSignal -cne 'Yes') { $limits.Add('DemandNotProven') }
            else {
                $primary=$selected.Result; $method='RulesOnly'; $reasons.Add('RuleMatched')
                if ($primary -ceq 'ExclusiveGreeting' -or ($h1 -and $proofMap.ContainsKey($primary))) {
                    $confidence=0.90; $relevance='Low'; $urgency='Low'; $involvement='None'; $action='None'; $priority='P4'
                } elseif ($h3 -and $contentMap.ContainsKey($primary)) {
                    $confidence=0.80; $relevance='Inconclusive'; $urgency='Unknown'; $action='Unknown'; $priority='PX'
                } else {
                    $confidence=0.80; $relevance='Medium'
                    if ($signals.RelevantSubject -ceq 'Yes' -or $hasRef) { $relevance='High' }
                    if ($e.Direction -ceq 'Received') {
                        $action='Recommended'
                        $priority='P2'
                        if ($urgency -ceq 'High' -and $relevance -ceq 'High' -and $confidence -ge $cfg.PriorityThreshold) { $priority='P1' }
                        if ($confidence -lt $cfg.PriorityThreshold) { $priority='P3'; $limits.Add('BelowPriorityThreshold') }
                    } elseif ($e.Direction -ceq 'Sent') { $priority='P3'; $action='Optional' }
                }
            }
        }
        if ($conflict) { $urgency='Unknown'; $involvement='Unknown' }
        $secondary=[Collections.Generic.List[string]]::new()
        if (-not $conflict) {
            foreach ($c in @('GreetingDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected','TechnicalDetected','RelevantSubject','UrgencyDetected','DemandTermMatched','PersonalAlias','CollectiveReference')) {
                if ($c -cin $a.EvidenceCodes) { $secondary.Add($c) }
            }
        }
        $row=[ordered]@{}
        foreach ($name in $common) { $row[$name]=$a.$name }
        $row.ProcessedAtUtc=$at.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $row.ClassificationVersion=if ($h3) {'1.3'} elseif ($h2) {'1.2'} elseif ($h1) {'1.1'} else {'1.0'}; $row.PrimaryCategory=$primary; $row.SecondaryCategories=$secondary.ToArray()
        $row.Relevance=$relevance; $row.Urgency=$urgency; $row.Involvement=$involvement; $row.Responsibility='Unknown'
        $row.ActionRequired=$action; $row.Priority=$priority; $row.Method=$method
        $row.EvidenceType=if ($method -ceq 'RulesOnly') {'Inferred'} else {'Unavailable'}
        $row.HeuristicConfidence=$confidence; $row.AiStatus='Disabled'; $row.ReasonCodes=$reasons.ToArray(); $row.LimitationCodes=$limits.ToArray()
        $result=[pscustomobject]$row
        if (-not (TFI.Contracts\Test-TfiContract -Contract ClassificationResult -Value $result).IsValid) { return (New-TfiClassificationError 'TFI_CLS_CONTRACT' '$.Classification') }
        return [pscustomobject]@{State='Available';Classification=$result;Error=$null}
    } catch { return (New-TfiClassificationError 'TFI_CLS_INTERNAL' '$') }
}
Export-ModuleMember -Function Get-TfiMessageClassification
