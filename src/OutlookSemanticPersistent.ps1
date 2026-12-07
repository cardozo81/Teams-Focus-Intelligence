# Extensão 4A.3: somente corpus fechado, linhagem por revisão e evidências derivadas.
# Nenhum corpo, endereço, thread ou assunto é escrito na base ou no HTML.
. (Join-Path $PSScriptRoot 'OutlookSemanticCandidate.ps1')
. (Join-Path $PSScriptRoot 'OutlookTopicProjection.ps1')
function Get-TfiOutlookSemanticCorpus {
    $base=Get-TfiOutlookCorpus
    $raw=[IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot 'synthetic-data/outlook/stream.v2.json'),[Text.UTF8Encoding]::new($false,$true))
    $fixture=ConvertFrom-Json -InputObject $raw
    Assert-TfiOutlookFields $fixture @('Schema','Events')
    if ($fixture.Schema -cne 'TFI.Outlook.Stream/2.0' -or $fixture.Events -isnot [array] -or $fixture.Events.Count -notin 1..100) { throw 'TFI_OUT_SEM_STREAM' }
    $contexts=@{};$last=$base.Events[-1].ObservedUtc
    $extra=@(foreach ($row in $fixture.Events) {
        Assert-TfiOutlookFields $row @('Event','Context')
        $e=$row.Event;$c=$row.Context
        Assert-TfiOutlookEvent $e;Assert-TfiSemanticCandidateEvent $c
        if ($e.MessageId -cnotmatch '\As-' -or $e.DeliveryId -cnotmatch '\As-' -or $e.ObservedUtc -clt $last -or $e.OccurredUtc -cgt $e.ObservedUtc) { throw 'TFI_OUT_SEM_STREAM' }
        foreach ($field in @('MessageId','Direction','Nature','TextStatus','OccurredUtc')) {
            if ($e.$field -cne $c.$field) { throw 'TFI_OUT_SEM_STREAM' }
        }
        $serialized=ConvertTo-Json -InputObject $c -Depth 8 -Compress
        if ($contexts.ContainsKey($e.DeliveryId)) {
            if ((ConvertTo-Json -InputObject $contexts[$e.DeliveryId] -Depth 8 -Compress) -cne $serialized) { throw 'TFI_OUT_SEM_STREAM' }
        } else { $contexts[$e.DeliveryId]=$c }
        $last=$e.ObservedUtc
        $e
    })
    [pscustomobject]@{Fingerprint=(Get-TfiOutlookHash ($base.Fingerprint+'|'+(Get-TfiOutlookHash $raw)));Events=@($base.Events)+@($extra);Contexts=$contexts}
}
function Add-TfiOutlookSemanticHistory($Session,$History,$Event) {
    if ($null -ne $Session.InitialUtc -and $Event.ObservedUtc -clt $Session.InitialUtc) { return }
    if (-not $Session.Corpus.Contexts.ContainsKey($Event.DeliveryId)) { return }
    $current=$History[$Event.MessageId]
    if ($null -eq $current -or $Event.Revision -gt $current.Revision) {
        $History[$Event.MessageId]=[pscustomobject]@{Revision=$Event.Revision;Kind=$Event.Kind;Context=$Session.Corpus.Contexts[$Event.DeliveryId]}
    }
}
function New-TfiOutlookSemanticHistory($Session,[int]$Position) {
    $history=@{}
    for ($i=0;$i -lt $Position;$i++) { Add-TfiOutlookSemanticHistory $Session $history $Session.Corpus.Events[$i] }
    $history
}
function Get-TfiOutlookSemanticRevisionHash($Session,$Event) {
    $base=Get-TfiOutlookRevisionHash $Event
    if (-not $Session.Corpus.Contexts.ContainsKey($Event.DeliveryId)) { return $base }
    Get-TfiOutlookHash ($base+'|'+(ConvertTo-Json -InputObject $Session.Corpus.Contexts[$Event.DeliveryId] -Depth 8 -Compress))
}
function Get-TfiOutlookSemanticPersistentDecision($Session,$Event,$History) {
    $ctx=$Session.Corpus.Contexts[$Event.DeliveryId]
    if ($null -eq $Session.SemanticProfile -or $null -eq $ctx) {
        $legacy=Get-TfiOutlookDecision $Event
        return [pscustomobject]@{Category=$legacy.Category;Priority=$legacy.Priority;Attention=$legacy.Attention;Method=$legacy.Method;MeetingNotice=$legacy.MeetingNotice
            Involvement=$Event.Involvement;PartyScope=$Event.PartyScope;ConfigurationFingerprint=(Get-TfiOutlookHash 'outlook-rules-1.0')
            Reason='Legacy';Responsibility='NotEvaluated';DeadlineLocal=$null;DeadlinePrecision='None'
            ResponseLink='NotEvaluated';Parent=$null;ParentRevision=$null;ResponseSeconds=$null}
    }
    $previous=@(foreach ($item in $History.Values) { if ($item.Kind -cne 'Deleted') { $item.Context } })
    $decision=Get-TfiSemanticCandidateDecision $ctx $Session.SemanticProfile $previous
    $parent=$null;$parentRevision=$null;$seconds=$null
    if ($Event.Kind -ceq 'Deleted') {
        $decision.Category='Deleted';$decision.Priority='PX';$decision.Attention='Suppress';$decision.Reason='Deleted'
        $decision.Responsibility='NotEstablished';$decision.DeadlineLocal=$null;$decision.DeadlinePrecision='None';$decision.ResponseLink='None'
    } else {
        # O corpus declara São Paulo como fuso de prazos sem indicação de zona.
        # Zona concorrente ou segundos explícitos não são convertidos por suposição.
        if ($null -ne $decision.DeadlineLocal) {
            $segment=Get-TfiSemanticCandidateText $ctx
            if ($segment.Text -match '(?i)\b(?:UTC|GMT|BRT|EST|PST|CET|horário de)\b|[+-]\d{2}:?\d{2}|\d{2}:\d{2}:\d{2}') {
                $decision.Category='Inconclusive';$decision.Priority='PX';$decision.Attention='Inconclusive';$decision.Reason='DeadlineUncertain'
                $decision.Responsibility='NotEstablished';$decision.DeadlineLocal=$null;$decision.DeadlinePrecision='None'
            }
        }
        if ($Event.Kind -ceq 'Moved' -and $decision.Attention -ceq 'Alert') { $decision.Attention='Defer' }
        if ($decision.ResponseLink -ceq 'Verified') {
            $target=$History[$ctx.ReplyToId]
            if ($null -eq $target -or $target.Kind -ceq 'Deleted') { throw 'TFI_OUT_SEM_LINK' }
            $parent=$target.Context.MessageId;$parentRevision=[long]$target.Revision
            $seconds=[long](([datetimeoffset]::Parse($ctx.OccurredUtc,[Globalization.CultureInfo]::InvariantCulture)-
                [datetimeoffset]::Parse($target.Context.OccurredUtc,[Globalization.CultureInfo]::InvariantCulture)).TotalSeconds)
            if ($seconds -le 0) { throw 'TFI_OUT_SEM_LINK' }
        }
    }
    [pscustomobject]@{Category=$decision.Category;Priority=$decision.Priority;Attention=$decision.Attention;Method='outlook-rules-2.0'
        MeetingNotice=$decision.MeetingNotice;Involvement=$decision.Involvement;PartyScope=$decision.PartyScope;ConfigurationFingerprint=$decision.ConfigurationFingerprint
        Reason=$decision.Reason;Responsibility=$decision.Responsibility;DeadlineLocal=$decision.DeadlineLocal;DeadlinePrecision=$decision.DeadlinePrecision
        ResponseLink=$decision.ResponseLink;Parent=$parent;ParentRevision=$parentRevision;ResponseSeconds=$seconds}
}

function Get-TfiOutlookSemanticInsights($Session) {
    $actionSql=$null
    try { $actionSql=[IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot 'src/OutlookActionProjection.sql'),[Text.UTF8Encoding]::new($false,$true)) } catch { }
    $snapshot=& (Get-Module TFI.Persistence) {
        param($s,$id,$actionSql)
        $db=$s.Connection;$p=@{instance=$id};$tx=Begin-TfiDbTransaction $db $false
        try {
            $state=Invoke-TfiSql $db 'SELECT * FROM outlook_instance WHERE instance=@instance' $p Row $tx
            $summary=Invoke-TfiSql $db @'
SELECT (SELECT count(*) FROM outlook_observation WHERE instance=@instance) AS Observations,
(SELECT count(*) FROM outlook_delivery WHERE instance=@instance) AS Deliveries,
(SELECT count(DISTINCT message) FROM outlook_revision WHERE instance=@instance) AS Identities,
(SELECT count(*) FROM outlook_revision WHERE instance=@instance) AS Revisions,
(SELECT count(*) FROM outlook_revision r WHERE instance=@instance AND kind<>'Deleted'
 AND revision=(SELECT max(revision) FROM outlook_revision WHERE instance=r.instance AND message=r.message)) AS CurrentMessages
'@ $p Row $tx
            $rows=Invoke-TfiSql $db @'
WITH population AS (
 SELECT 'History' AS basis,r.* FROM outlook_revision r WHERE r.instance=@instance
 UNION ALL
 SELECT 'Current' AS basis,r.* FROM outlook_revision r WHERE r.instance=@instance AND r.kind<>'Deleted'
 AND r.revision=(SELECT max(revision) FROM outlook_revision WHERE instance=r.instance AND message=r.message)
)
SELECT basis,business_day,occurred_day,occurred_week,substr(occurred_day,1,7) AS occurred_month,occurred_hour,
 direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,method,config_fingerprint,
 reason,responsibility,deadline_local,deadline_precision,response_link,
 count(*) AS value,count(response_seconds) AS response_count,coalesce(sum(response_seconds),0) AS response_seconds
FROM population
GROUP BY basis,business_day,occurred_day,occurred_week,occurred_month,occurred_hour,direction,folder,involvement,party_scope,
 category,priority,attention,meeting_notice,method,config_fingerprint,reason,responsibility,deadline_local,deadline_precision,response_link
ORDER BY basis,method,config_fingerprint,business_day,occurred_day,occurred_week,occurred_month,occurred_hour,direction,folder,involvement,
 party_scope,category,priority,attention,meeting_notice,reason,responsibility,deadline_local,deadline_precision,response_link
'@ $p Rows $tx
            $dispositions=Invoke-TfiSql $db 'SELECT disposition,count(*) AS value FROM outlook_observation WHERE instance=@instance GROUP BY disposition ORDER BY disposition' $p Rows $tx
            $partitions=Invoke-TfiSql $db @'
SELECT method,config_fingerprint,count(*) AS history,
sum(CASE WHEN kind<>'Deleted' AND revision=(SELECT max(revision) FROM outlook_revision WHERE instance=r.instance AND message=r.message) THEN 1 ELSE 0 END) AS current_count
FROM outlook_revision r WHERE instance=@instance GROUP BY method,config_fingerprint ORDER BY method DESC,config_fingerprint
'@ $p Rows $tx
            $typedSummary=[pscustomobject][ordered]@{Observations=$summary.Observations;Deliveries=$summary.Deliveries;Identities=$summary.Identities;Revisions=$summary.Revisions;CurrentMessages=$summary.CurrentMessages}
            $typedRows=@(foreach ($row in $rows) {
                [pscustomobject][ordered]@{basis=$row.basis;business_day=$row.business_day;direction=$row.direction;folder=$row.folder;involvement=$row.involvement;party_scope=$row.party_scope
                    category=$row.category;priority=$row.priority;attention=$row.attention;meeting_notice=$row.meeting_notice;value=$row.value
                    method=$row.method;config_fingerprint=$row.config_fingerprint;partition=($row.method+':'+$row.config_fingerprint)
                    occurred_day=$row.occurred_day;occurred_week=$row.occurred_week;occurred_month=$row.occurred_month;occurred_hour=$row.occurred_hour
                    reason=$row.reason;responsibility=$row.responsibility;deadline_local=$row.deadline_local;deadline_precision=$row.deadline_precision;response_link=$row.response_link
                    response_count=$row.response_count;response_seconds=$row.response_seconds}
            })
            $typedDispositions=@(foreach ($row in $dispositions) { [pscustomobject][ordered]@{disposition=$row.disposition;value=$row.value} })
            $typedPartitions=@(foreach ($row in $partitions) {
                [pscustomobject][ordered]@{Method=$row.method;Configuration=$row.config_fingerprint;Key=($row.method+':'+$row.config_fingerprint);History=$row.history;Current=$row.current_count}
            })
            $action=[pscustomobject]@{Schema='TFI.Communication.Action/1.0';State='Unavailable';Coverage='Unknown';Reason='QueryUnavailable';Rows=@()}
            if (-not [string]::IsNullOrWhiteSpace($actionSql)) {
                try {
                    $actionRows=Invoke-TfiSql $db $actionSql $p Rows $tx
                    $action.Rows=@(foreach ($r in $actionRows) {
                        [pscustomobject][ordered]@{basis=$r.basis;business_day=$r.business_day;direction=$r.direction;folder=$r.folder;involvement=$r.involvement;party_scope=$r.party_scope
                            category=$r.category;priority=$r.priority;attention=$r.attention;meeting_notice=$r.meeting_notice;method=$r.method;config_fingerprint=$r.config_fingerprint
                            action_state=$r.action_state;action_deadline=$r.action_deadline;deadline_state=$r.deadline_state;deadline_change=$r.deadline_change;age_days=$r.age_days;as_of_day=$r.as_of_day;value=$r.value}
                    })
                    $action.State=if ($action.Rows.Count) {'Available'} else {'Empty'}
                    $action.Reason='None'
                } catch { $action.State='Unavailable';$action.Reason='ProjectionFailed';$action.Rows=@() }
            }
            # Mesma transação de leitura da projeção Action; somente metadados de revisão.
            # Falha acessória não impede as projeções anteriores.
            $topicRows=$null
            try {
                if ($summary.CurrentMessages -le 300) {
                    $topicRows=Invoke-TfiSql $db @'
SELECT message,revision,fingerprint,kind,business_day,method,config_fingerprint,category
FROM outlook_revision r WHERE instance=@instance AND kind<>'Deleted'
 AND revision=(SELECT max(revision) FROM outlook_revision WHERE instance=r.instance AND message=r.message)
ORDER BY message,revision LIMIT 301
'@ $p Rows $tx
                }
            } catch { }
            $tx.Commit()
            $public=[pscustomobject]@{Schema='TFI.Outlook.Insights/1.1';Instance=$id;Method='Partitioned';Availability=$state.availability;Coverage='Unknown'
                Position=$state.position;Generation=$state.generation;Summary=$typedSummary;Rows=$typedRows;Dispositions=$typedDispositions;Partitions=$typedPartitions;Action=$action}
            [pscustomobject]@{Public=$public;TopicRows=$topicRows;Frontier=$state}
        } finally { $tx.Dispose() }
    } $Session.Store $Session.Instance $actionSql
    $topics=Get-TfiOutlookTopicProjection $Session.Instance $snapshot.Frontier $snapshot.TopicRows $snapshot.Public.Summary.CurrentMessages
    $snapshot.Public | Add-Member -NotePropertyName Topics -NotePropertyValue $topics
    $snapshot.Public
}
