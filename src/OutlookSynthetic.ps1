# Contrato Outlook sintético independente do contrato Teams v1.
# Nenhuma interface de cliente, rede, acesso a caixas ou leitura de arquivos de terceiros.
function Get-TfiOutlookHash([string]$Value) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Get-TfiOutlookUtc($Value) {
    if ($null -eq $Value) { return $null }
    $parsed=[datetimeoffset]::MinValue
    if ($Value -isnot [string] -or -not [datetimeoffset]::TryParseExact($Value,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)) { throw 'TFI_OUT_UTC' }
    $parsed.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Assert-TfiOutlookFields($Value,[string[]]$Fields) {
    if ($null -eq $Value -or $Value -isnot [pscustomobject]) { throw 'TFI_OUT_SHAPE' }
    $names=@($Value.PSObject.Properties.Name)
    if ($names.Count -ne $Fields.Count -or @($Fields | Where-Object { $_ -cnotin $names }).Count -ne 0) { throw 'TFI_OUT_SHAPE' }
}
$script:TfiOutlookFields=@('DeliveryId','MessageId','Revision','Kind','Folder','Direction','Involvement','PartyScope','Nature','TextStatus','Separation','NewText','OccurredUtc','ObservedUtc')
function Assert-TfiOutlookEvent($Event) {
    Assert-TfiOutlookFields $Event $script:TfiOutlookFields
    foreach ($id in @($Event.MessageId,$Event.DeliveryId)) {
        if ($id -isnot [string] -or $id -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z') { throw 'TFI_OUT_IDENTITY' }
    }
    if (($Event.Revision -isnot [int] -and $Event.Revision -isnot [long]) -or $Event.Revision -notin 1..10000 -or
        $Event.Kind -cnotin @('Created','Edited','Moved','Deleted') -or ($Event.Kind -ceq 'Created' -and $Event.Revision -ne 1) -or
        ($Event.Kind -cne 'Created' -and $Event.Revision -eq 1) -or
        $Event.Folder -cnotin @('Inbox','Sent','Archive','Unknown') -or $Event.Direction -cnotin @('Received','Sent','Unknown') -or
        $Event.Involvement -cnotin @('To','Cc','Sender','Unknown') -or $Event.PartyScope -cnotin @('Internal','External','Unknown') -or
        $Event.Nature -cnotin @('Message','Automation','Invite','Update','Cancel','Reminder','Forward','Response','Share') -or
        $Event.TextStatus -cnotin @('Known','Unknown') -or $Event.Separation -cnotin @('Explicit','Uncertain') -or
        ($Event.TextStatus -ceq 'Known' -and ($Event.NewText -isnot [string] -or $Event.NewText.Length -gt 4000)) -or
        ($Event.TextStatus -ceq 'Unknown' -and $null -ne $Event.NewText) -or
        ($Event.Kind -ceq 'Deleted' -and $Event.TextStatus -cne 'Unknown')) { throw 'TFI_OUT_EVENT' }
    if ($null -eq (Get-TfiOutlookUtc $Event.ObservedUtc) -or $null -eq (Get-TfiOutlookUtc $Event.OccurredUtc)) { throw 'TFI_OUT_UTC' }
}
function Get-TfiOutlookCorpus([switch]$Semantic) {
    if ($Semantic) { return (Get-TfiOutlookSemanticCorpus) }
    $path=Join-Path $script:tfiSyntheticRoot 'synthetic-data/outlook/corpus.v1.json'
    $raw=[IO.File]::ReadAllText($path,[Text.UTF8Encoding]::new($false,$true))
    $fixture=ConvertFrom-Json -InputObject $raw
    Assert-TfiOutlookFields $fixture @('Schema','Events')
    if ($fixture.Schema -cne 'TFI.Outlook.Corpus/1.0' -or $fixture.Events -isnot [array] -or $fixture.Events.Count -notin 1..200) { throw 'TFI_OUT_CORPUS' }
    $last=''
    $events=@(foreach ($row in $fixture.Events) {
        Assert-TfiOutlookFields $row ($script:TfiOutlookFields+@('ExpectedCategory','ExpectedPriority','ExpectedAttention'))
        $event=[ordered]@{}
        foreach ($field in $script:TfiOutlookFields) { $event[$field]=$row.$field }
        $event=[pscustomobject]$event
        Assert-TfiOutlookEvent $event
        if ($event.ObservedUtc -clt $last) { throw 'TFI_OUT_ORDER' }
        $last=$event.ObservedUtc
        $event
    })
    [pscustomobject]@{Fingerprint=(Get-TfiOutlookHash $raw);Events=$events}
}
function Get-TfiOutlookDecision($Event) {
    Assert-TfiOutlookEvent $Event
    $category='Inconclusive';$priority='PX';$attention='Inconclusive'
    if ($Event.Kind -ceq 'Deleted') { $category='Deleted';$attention='Suppress' }
    elseif ($Event.TextStatus -ceq 'Known' -and $Event.Separation -ceq 'Explicit' -and -not [string]::IsNullOrWhiteSpace($Event.NewText)) {
        if ($Event.Nature -ceq 'Automation') { $category='Informational';$priority='P3';$attention='Suppress' }
        elseif ($Event.Nature -cne 'Message') { $category='Informational';$priority='P3';$attention='Defer' }
        elseif ($Event.Direction -ceq 'Sent' -or $Event.Involvement -ceq 'Cc') { $category='Informational';$priority='P3';$attention='Defer' }
        elseif ($Event.Direction -ceq 'Received' -and $Event.Involvement -ceq 'To') {
            if ($Event.NewText -match '\A\s*(bom dia|boa tarde|boa noite|olá|oi)[!.\s]*\z') {
                $category='Greeting';$priority='P4';$attention='Suppress'
            } elseif ($Event.NewText -match '\b(por favor,\s*(envie|confirme)|preciso que\s*(envie|confirme))\b') {
                $category='OperationalDemand'
                $priority=if ($Event.NewText -match '\burgente\b') {'P1'} else {'P2'}
                $attention=if ($Event.Kind -ceq 'Moved') {'Defer'} else {'Alert'}
            } else { $category='Informational';$priority='P3';$attention='Defer' }
        }
    }
    [pscustomobject]@{Category=$category;Priority=$priority;Attention=$attention;Method='outlook-rules-1.0'
        MeetingNotice=if ($Event.Nature -cin @('Invite','Update','Cancel','Reminder','Forward','Response','Share')) {$Event.Nature} else {'None'}}
}
function Get-TfiOutlookRevisionHash($Event) {
    $data=[ordered]@{}
    foreach ($field in $script:TfiOutlookFields) {
        if ($field -cnotin @('DeliveryId','ObservedUtc')) { $data[$field]=$Event.$field }
    }
    Get-TfiOutlookHash (ConvertTo-Json -InputObject $data -Depth 4 -Compress)
}
function New-TfiOutlookSession($Store,$Entry) {
    if ($Store.Closed -or $Store.ReadOnly -or $Entry.InstanceId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z') { throw 'TFI_OUT_SCOPE' }
    $semantic=$null -ne $Entry.PSObject.Properties['SemanticProfile']
    $profile=$null
    if ($semantic -and $null -ne $Entry.SemanticProfile) { $profile=New-TfiSemanticCandidateProfile $Entry.SemanticProfile }
    $corpus=Get-TfiOutlookCorpus -Semantic:$semantic
    $initial=Get-TfiOutlookUtc $Entry.FromUtc
    $variant=if ($semantic) {'2.0'} else {'1.0'}
    $schema=if ($semantic) {4} else {3}
    $fingerprint=Get-TfiOutlookHash ('TFI.Outlook.Synthetic/'+$variant+'|'+$Entry.InstanceId+'|'+$corpus.Fingerprint)
    $state=& (Get-Module TFI.Persistence) {
        param($s,$id,$fp,$utc,$schema)
        $db=$s.Connection
        $actualSchema=Invoke-TfiSql $db 'PRAGMA user_version' @{} Scalar
        if ($actualSchema -ne $schema -and -not ($schema -eq 4 -and $actualSchema -in @(5,6))) { throw 'TFI_OUT_SCHEMA' }
        $p=@{instance=$id;fingerprint=$fp;initial=$utc}
        $old=Invoke-TfiSql $db 'SELECT * FROM outlook_instance WHERE instance=@instance' $p Row
        if ($null -eq $old) {
            Assert-TfiCapacity $s
            Invoke-TfiSql $db 'INSERT INTO outlook_instance(instance,fingerprint,initial_utc) VALUES(@instance,@fingerprint,@initial)' $p
            $old=Invoke-TfiSql $db 'SELECT * FROM outlook_instance WHERE instance=@instance' $p Row
        }
        if ($old.fingerprint -cne $fp -or [string]$old.initial_utc -cne [string]$utc) { throw 'TFI_OUT_CONFIGURATION_CHANGED' }
        $old
    } $Store $Entry.InstanceId $fingerprint $initial $schema
    if ($state.position -gt $corpus.Events.Count) { throw 'TFI_OUT_CURSOR' }
    [pscustomobject]@{Store=$Store;Instance=$Entry.InstanceId;Fingerprint=$fingerprint;InitialUtc=$initial;Corpus=$corpus;Variant=$variant;SemanticProfile=$profile}
}
function Get-TfiOutlookState($Session) {
    & (Get-Module TFI.Persistence) {
        param($s,$id)
        Invoke-TfiSql $s.Connection 'SELECT * FROM outlook_instance WHERE instance=@instance' @{instance=$id} Row
    } $Session.Store $Session.Instance
}
function Get-TfiOutlookBatch($Session,$State,[ValidateRange(1,7)][int]$Size) {
    if ($State.fingerprint -cne $Session.Fingerprint -or $State.position -lt 0 -or $State.position -gt $Session.Corpus.Events.Count) { throw 'TFI_OUT_CURSOR' }
    $end=[Math]::Min($Session.Corpus.Events.Count,$State.position+$Size)
    $events=@(for ($i=$State.position;$i -lt $end;$i++) {
        $event=$Session.Corpus.Events[$i]
        if ($null -eq $Session.InitialUtc -or $event.ObservedUtc -cge $Session.InitialUtc) { $event }
    })
    [pscustomobject]@{Events=$events;Position=$State.position;Generation=$State.generation;Next=$end;Complete=($end -eq $Session.Corpus.Events.Count)}
}
function Invoke-TfiOutlookBatch($Session,[ValidateRange(1,7)][int]$Size,[ValidateSet('None','BeforeCommit','AfterCommit')][string]$Fault='None',[switch]$Unavailable,$AcquiredBatch=$null) {
    $state=Get-TfiOutlookState $Session
    if ($Unavailable) {
        # Porta de contraste sintética: indisponibilidade não avança posição nem gera observação.
        & (Get-Module TFI.Persistence) {
            param($s,$id,$generation)
            Assert-TfiCapacity $s
            Invoke-TfiSql $s.Connection "UPDATE outlook_instance SET generation=generation+CASE WHEN availability<>'Unavailable' THEN 1 ELSE 0 END,availability='Unavailable' WHERE instance=@instance AND generation=@generation" @{instance=$id;generation=$generation}
        } $Session.Store $Session.Instance $state.generation
        return [pscustomobject]@{State='Unavailable';Complete=$false;Observations=0;Confirmed=$state.confirmed;Position=$state.position}
    }
    $batch=Get-TfiOutlookBatch $Session $state $Size
    if ($null -ne $AcquiredBatch) {
        # Revalidar conteúdo e fronteira contra catálogo fechado já em memória.
        # O trabalhador não possui autoridade de escrita nem escolhe a próxima posição.
        Assert-TfiOutlookFields $AcquiredBatch @('Events','Position','Generation','Next','Complete')
        if ($AcquiredBatch.Events -isnot [array] -or $AcquiredBatch.Complete -isnot [bool] -or
            $AcquiredBatch.Position -ne $batch.Position -or $AcquiredBatch.Generation -ne $batch.Generation -or
            $AcquiredBatch.Next -ne $batch.Next -or $AcquiredBatch.Complete -ne $batch.Complete -or
            $AcquiredBatch.Events.Count -ne $batch.Events.Count) { throw 'TFI_OUT_STALE' }
        for ($i=0;$i -lt $batch.Events.Count;$i++) {
            $actual=$AcquiredBatch.Events[$i];$expected=$batch.Events[$i]
            Assert-TfiOutlookEvent $actual
            foreach ($field in $script:TfiOutlookFields) {
                if ($actual.$field -cne $expected.$field) { throw 'TFI_OUT_STALE' }
            }
        }
        $batch=$AcquiredBatch
    }
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $semantic=$Session.Variant -ceq '2.0'
    $history=if ($semantic) { New-TfiOutlookSemanticHistory $Session $batch.Position } else {$null}
    $changes=@(foreach ($event in $batch.Events) {
        $decision=if ($semantic) { Get-TfiOutlookSemanticPersistentDecision $Session $event $history } else { Get-TfiOutlookDecision $event }
        $day=[TimeZoneInfo]::ConvertTime([datetimeoffset]::Parse($event.ObservedUtc,[Globalization.CultureInfo]::InvariantCulture),$zone).ToString('yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)
        $row=@{instance=$Session.Instance;message=$event.MessageId;delivery=$event.DeliveryId;revision=[long]$event.Revision;fingerprint=(Get-TfiOutlookRevisionHash $event)
          kind=$event.Kind;day=$day;direction=$event.Direction;folder=$event.Folder;involvement=$event.Involvement;party=$event.PartyScope
          category=$decision.Category;priority=$decision.Priority;attention=$decision.Attention;notice=$decision.MeetingNotice;method=$decision.Method}
        if ($semantic) {
            $row.fingerprint=Get-TfiOutlookSemanticRevisionHash $Session $event
            $row.involvement=$decision.Involvement;$row.party=$decision.PartyScope
            $row.config=$decision.ConfigurationFingerprint;$row.reason=$decision.Reason;$row.responsibility=$decision.Responsibility
            $row.deadline=$decision.DeadlineLocal;$row.precision=$decision.DeadlinePrecision;$row.link=$decision.ResponseLink
            $row.parent=$decision.Parent;$row.parent_revision=$decision.ParentRevision;$row.seconds=$decision.ResponseSeconds;$row.occurred=$event.OccurredUtc
            $local=[TimeZoneInfo]::ConvertTime([datetimeoffset]::Parse($event.OccurredUtc,[Globalization.CultureInfo]::InvariantCulture),$zone)
            $row.occurred_day=$local.ToString('yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)
            $row.occurred_week=$local.Date.AddDays(-(([int]$local.DayOfWeek+6)%7)).ToString('yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)
            $row.occurred_hour=[int]$local.Hour
            Add-TfiOutlookSemanticHistory $Session $history $event
        }
        $row
    })
    & (Get-Module TFI.Persistence) {
        param($s,$id,$fp,$b,$rows,$fault,$semantic)
        if ($s.Closed -or $s.ReadOnly -or $rows.Count -gt $s.MaxBatch) { throw 'TFI_OUT_SCOPE' }
        $db=$s.Connection
        $pending=Invoke-TfiSql $db 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar
        if ($pending+$rows.Count -gt $s.MaxBacklog) { throw 'TFI_OUT_BACKPRESSURE' }
        Assert-TfiCapacity $s -Admission -Pending ($pending+$rows.Count)
        $tx=Begin-TfiDbTransaction $db $true
        try {
            $q=@{instance=$id;fingerprint=$fp;position=$b.Position;generation=$b.Generation;next=$b.Next}
            $current=Invoke-TfiSql $db 'SELECT * FROM outlook_instance WHERE instance=@instance' $q Row $tx
            if ($current.fingerprint -cne $fp -or $current.position -ne $b.Position -or $current.generation -ne $b.Generation) { throw 'TFI_OUT_STALE' }
            $seq=[long]$current.confirmed
            foreach ($p in $rows) {
                $delivery=Invoke-TfiSql $db 'SELECT message,revision FROM outlook_delivery WHERE instance=@instance AND delivery=@delivery' $p Row $tx
                $rev=Invoke-TfiSql $db 'SELECT fingerprint FROM outlook_revision WHERE instance=@instance AND message=@message AND revision=@revision' $p Row $tx
                if ($null -ne $rev -and $rev.fingerprint -cne $p.fingerprint) { throw 'TFI_OUT_REVISION_CONFLICT' }
                if ($null -ne $delivery) {
                    if ($delivery.message -cne $p.message -or $delivery.revision -ne $p.revision -or $null -eq $rev) { throw 'TFI_OUT_DELIVERY_CONFLICT' }
                    $p.disposition='Replay'
                } else {
                    if ($null -ne $rev) { $p.disposition='Duplicate' }
                    else {
                        $head=Invoke-TfiSql $db 'SELECT max(revision) FROM outlook_revision WHERE instance=@instance AND message=@message' $p Scalar $tx
                        $p.disposition=if ($null -eq $head) {if ($p.kind -ceq 'Created') {'Accepted'} else {'OrphanRevision'}} elseif ($head -gt $p.revision) {'LateRevision'} else {'Correction'}
                        if ($semantic) {
                            Invoke-TfiSql $db @'
INSERT INTO outlook_revision(instance,message,revision,fingerprint,kind,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,method,config_fingerprint,reason,responsibility,deadline_local,deadline_precision,response_link,response_parent,response_parent_revision,response_seconds,occurred_utc,occurred_day,occurred_week,occurred_hour)
VALUES(@instance,@message,@revision,@fingerprint,@kind,@day,@direction,@folder,@involvement,@party,@category,@priority,@attention,@notice,@method,@config,@reason,@responsibility,@deadline,@precision,@link,@parent,@parent_revision,@seconds,@occurred,@occurred_day,@occurred_week,@occurred_hour)
'@ $p Exec $tx
                        } else {
                        Invoke-TfiSql $db @'
INSERT INTO outlook_revision(instance,message,revision,fingerprint,kind,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,method)
VALUES(@instance,@message,@revision,@fingerprint,@kind,@day,@direction,@folder,@involvement,@party,@category,@priority,@attention,@notice,@method)
'@ $p Exec $tx
                        }
                    }
                    Invoke-TfiSql $db 'INSERT INTO outlook_delivery VALUES(@instance,@delivery,@message,@revision)' $p Exec $tx
                }
                $seq++;$p.seq=$seq
                Invoke-TfiSql $db 'INSERT INTO outlook_observation VALUES(@instance,@seq,@delivery,@message,@revision,@day,@disposition)' $p Exec $tx
            }
            $q.confirmed=$seq
            Invoke-TfiSql $db "UPDATE outlook_instance SET position=@next,confirmed=@confirmed,generation=generation+CASE WHEN position<>@next OR availability<>'Available' THEN 1 ELSE 0 END,availability='Available' WHERE instance=@instance" $q Exec $tx
            Assert-TfiCapacity $s -Admission -Pending $pending
            if ($fault -ceq 'BeforeCommit') { throw 'TFI_OUT_BEFORE_COMMIT' }
            $tx.Commit()
            if ($fault -ceq 'AfterCommit') { throw 'TFI_OUT_AFTER_COMMIT' }
            [pscustomobject]@{State=if ($b.Complete) {'Completed'} else {'Available'};Complete=$b.Complete;Observations=$rows.Count;Confirmed=$seq;Position=$b.Next}
        } finally { $tx.Dispose() }
    } $Session.Store $Session.Instance $Session.Fingerprint $batch $changes $Fault $semantic
}
function Get-TfiOutlookInsights($Session) {
    if ($Session.Variant -ceq '2.0') { return (Get-TfiOutlookSemanticInsights $Session) }
    & (Get-Module TFI.Persistence) {
        param($s,$id)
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
SELECT 'History' AS basis,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,count(*) AS value
FROM outlook_revision WHERE instance=@instance GROUP BY business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice
UNION ALL
SELECT 'Current' AS basis,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,count(*) AS value
FROM outlook_revision r WHERE instance=@instance AND kind<>'Deleted'
AND revision=(SELECT max(revision) FROM outlook_revision WHERE instance=r.instance AND message=r.message)
GROUP BY business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice
ORDER BY basis,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice
'@ $p Rows $tx
            $dispositions=Invoke-TfiSql $db 'SELECT disposition,count(*) AS value FROM outlook_observation WHERE instance=@instance GROUP BY disposition ORDER BY disposition' $p Rows $tx
            # A ponte retorna Hashtable[]; o contrato analítico deve expor propriedades reais,
            # não chaves adaptadas, inclusive para Measure-Object no Windows PowerShell 5.1.
            $typedSummary=[pscustomobject][ordered]@{Observations=$summary.Observations;Deliveries=$summary.Deliveries;Identities=$summary.Identities;Revisions=$summary.Revisions;CurrentMessages=$summary.CurrentMessages}
            $typedRows=@(foreach ($row in $rows) {
                [pscustomobject][ordered]@{basis=$row.basis;business_day=$row.business_day;direction=$row.direction;folder=$row.folder;involvement=$row.involvement;party_scope=$row.party_scope;category=$row.category;priority=$row.priority;attention=$row.attention;meeting_notice=$row.meeting_notice;value=$row.value}
            })
            $typedDispositions=@(foreach ($row in $dispositions) { [pscustomobject][ordered]@{disposition=$row.disposition;value=$row.value} })
            $tx.Commit()
            [pscustomobject]@{Schema='TFI.Outlook.Insights/1.0';Instance=$id;Method='outlook-rules-1.0';Availability=$state.availability
                Coverage='Unknown';Position=$state.position;Generation=$state.generation;Summary=$typedSummary;Rows=$typedRows;Dispositions=$typedDispositions}
        } finally { $tx.Dispose() }
    } $Session.Store $Session.Instance
}

. (Join-Path $PSScriptRoot 'OutlookSemanticPersistent.ps1')
