# Taxonomia lexical candidata, exclusiva de revisão sintética comprovada.
# Não grava texto, assunto, chave de mensagem ou identificador de thread na projeção.
function New-TfiOutlookTopicProfile($Value) {
    Assert-TfiOutlookFields $Value @('Schema','Version','Rules')
    if ($Value.Schema -cne 'TFI.Outlook.TopicProfile/1.0' -or $Value.Version -cne 'synthetic-topics-1.0' -or
        $Value.Rules -isnot [array] -or $Value.Rules.Count -notin 1..7) {throw 'TFI_TOPIC_PROFILE'}
    $topics=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $terms=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $rules=@(foreach ($rule in $Value.Rules) {
        Assert-TfiOutlookFields $rule @('Topic','Phrases')
        if ($rule.Topic -cnotin @('Reports','Documents','Deliveries','Data','Projects','Incidents','Finance') -or -not $topics.Add([string]$rule.Topic) -or
            $rule.Phrases -isnot [array] -or $rule.Phrases.Count -notin 1..16) {throw 'TFI_TOPIC_PROFILE'}
        $patterns=@(foreach ($term in $rule.Phrases) {
            if ($term -isnot [string] -or $term.Length -notin 1..64 -or $term -cnotmatch '\A[\p{L}\p{M}\p{N}]+(?: [\p{L}\p{M}\p{N}]+)*\z' -or
                -not $terms.Add($term.Normalize([Text.NormalizationForm]::FormC))) {throw 'TFI_TOPIC_PROFILE'}
            [regex]::new('(?<![\p{L}\p{M}\p{N}_])'+[regex]::Escape($term.Normalize([Text.NormalizationForm]::FormC))+'(?![\p{L}\p{M}\p{N}_])',
                ([Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [Text.RegularExpressions.RegexOptions]::CultureInvariant),[timespan]::FromMilliseconds(100))
        })
        [pscustomobject]@{Topic=$rule.Topic;Patterns=$patterns}
    })
    [pscustomobject]@{Version=$Value.Version;Rules=$rules}
}
function Get-TfiOutlookTopicDecision($Profile,[string]$Nature,[string]$TextStatus,[string]$Separation,$Text) {
    $state='Unclassified';$topic=$null
    if ($Nature -cne 'Message') {$state='ExcludedNature'}
    elseif ($TextStatus -cne 'Known' -or $null -eq $Text) {$state='UnknownText'}
    elseif ($Separation -cne 'Explicit') {$state='UncertainText'}
    elseif ($Text -isnot [string] -or $Text.Length -gt 8000) {$state='UncertainText'}
    else {
        try {
            $normalized=$Text.Normalize([Text.NormalizationForm]::FormC)
            $hits=@(foreach ($rule in $Profile.Rules) {
                foreach ($rx in $rule.Patterns) {if ($rx.IsMatch($normalized)) {$rule.Topic;break}}
            })
            if ($hits.Count -eq 1) {$state='Candidate';$topic=$hits[0]}
            elseif ($hits.Count -gt 1) {$state='Ambiguous'}
        } catch {$state='UncertainText';$topic=$null}
    }
    [pscustomobject]@{State=$state;Topic=$topic}
}
function New-TfiOutlookTopicUnavailable([string]$Reason) {
    [pscustomobject]@{Schema='TFI.Outlook.TopicEvidence/1.0';State='Unavailable';Reason=$Reason;Coverage='Unknown';ProfileFingerprint=$null;Rows=@()}
}
function Get-TfiOutlookTopicProjection([string]$Instance,$Frontier,$Rows,[long]$ExpectedCount) {
    if ($null -eq $Frontier -or $null -eq $Rows) {return (New-TfiOutlookTopicUnavailable 'QueryUnavailable')}
    try {
        if ($ExpectedCount -lt 0 -or $ExpectedCount -gt 300 -or @($Rows).Count -ne $ExpectedCount) {return (New-TfiOutlookTopicUnavailable 'PopulationMismatch')}
        $corpus=Get-TfiOutlookCorpus -Semantic
        $pin=Get-TfiOutlookHash ('TFI.Outlook.Synthetic/2.0|'+$Instance+'|'+$corpus.Fingerprint)
        if ($Frontier.fingerprint -cne $pin -or $Frontier.position -lt 0 -or $Frontier.position -gt $corpus.Events.Count) {return (New-TfiOutlookTopicUnavailable 'CorpusMismatch')}
        $raw=[IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot 'config/outlook/topics.synthetic.v1.json'),[Text.UTF8Encoding]::new($false,$true))
        $profile=New-TfiOutlookTopicProfile (ConvertFrom-Json -InputObject $raw)
        $fingerprint=Get-TfiOutlookHash $raw
        $session=[pscustomobject]@{Corpus=$corpus}
        # Somente o prefixo confirmado e o corte inicial da instância, não o futuro do corpus.
        $known=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        for ($i=0;$i -lt $Frontier.position;$i++) {
            $event=$corpus.Events[$i]
            if ($null -ne $Frontier.initial_utc -and $event.ObservedUtc -clt $Frontier.initial_utc) {continue}
            $key=$event.MessageId+'|'+([string]$event.Revision)
            $digest=Get-TfiOutlookSemanticRevisionHash $session $event
            if ($known.ContainsKey($key)) {
                if ($known[$key].Fingerprint -cne $digest) {$known[$key].Conflict=$true}
            } else {
                $known.Add($key,[pscustomobject]@{Event=$event;Fingerprint=$digest;Conflict=$false})
            }
        }
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $records=@(foreach ($row in $Rows) {
            $key=$row.message+'|'+([string]$row.revision)
            if (-not $seen.Add($key)) {throw 'TFI_TOPIC_POPULATION'}
            $decision=[pscustomobject]@{State='UnverifiedRevision';Topic=$null}
            if ($known.ContainsKey($key)) {
                $entry=$known[$key]
                if (-not $entry.Conflict -and $entry.Fingerprint -ceq $row.fingerprint -and $entry.Event.Kind -ceq $row.kind -and $row.kind -cne 'Deleted') {
                    $e=$entry.Event
                    if ($corpus.Contexts.ContainsKey($e.DeliveryId)) {
                        $ctx=$corpus.Contexts[$e.DeliveryId]
                        $segment=Get-TfiSemanticCandidateText $ctx
                        $separation=if ($segment.Status -ceq 'Known') {'Explicit'} else {'Uncertain'}
                        $decision=Get-TfiOutlookTopicDecision $profile $ctx.Nature $ctx.TextStatus $separation $segment.Text
                    } else {
                        $decision=Get-TfiOutlookTopicDecision $profile $e.Nature $e.TextStatus $e.Separation $e.NewText
                    }
                }
            }
            [pscustomobject]@{Day=$row.business_day;Partition=($row.method+':'+$row.config_fingerprint);State=$decision.State;Topic=$decision.Topic
                Demand=[int]($row.category -ceq 'OperationalDemand')}
        })
        $aggregated=@(foreach ($g in ($records | Group-Object Day,Partition,State,Topic)) {
            $first=$g.Group[0]
            [pscustomobject][ordered]@{Day=$first.Day;Partition=$first.Partition;State=$first.State;Topic=$first.Topic;Count=[long]$g.Count
                Demand=[long](($g.Group | Measure-Object Demand -Sum).Sum)}
        })
        [pscustomobject]@{Schema='TFI.Outlook.TopicEvidence/1.0';State=if ($ExpectedCount -eq 0) {'Empty'} else {'Available'}
            Reason='None';Coverage='Unknown';ProfileFingerprint=$fingerprint;Rows=$aggregated}
    } catch {New-TfiOutlookTopicUnavailable 'ProjectionFailed'}
}
