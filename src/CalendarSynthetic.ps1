# Agenda sintética fechada, sem conectores de calendário reais.
function Assert-TfiCalId($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[a-z0-9][a-z0-9_-]{0,63}\z') { throw 'TFI_CAL_ID' }
}
function Get-TfiCalDay($Value) {
    $date=[datetime]::MinValue
    if ($Value -isnot [string] -or -not [datetime]::TryParseExact($Value,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$date) -or $date.Year -notin 2000..2100) { throw 'TFI_CAL_DAY' }
    $date
}
function Get-TfiCalMinute($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A(?:[01]\d|2[0-3]):[0-5]\d\z') { throw 'TFI_CAL_HOUR' }
    [int]$Value.Substring(0,2)*60+[int]$Value.Substring(3,2)
}
function New-TfiCalendarClassification($Value) {
    Assert-TfiOutlookFields $Value @('Schema','Rules')
    if ($Value.Schema -cne 'TFI.Calendar.Classification/1.0' -or $Value.Rules -isnot [array] -or $Value.Rules.Count -notin 1..11) { throw 'TFI_CAL_CLASSIFICATION' }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($rule in $Value.Rules) {
        Assert-TfiOutlookFields $rule @('Category','Phrases')
        if ($rule.Category -cnotin @('Operational','Strategic','Project','Governance','Leadership','Customer','Training','Routine','Individual','Focus','Personal') -or
            -not $seen.Add($rule.Category) -or $rule.Phrases -isnot [array] -or $rule.Phrases.Count -notin 1..20) { throw 'TFI_CAL_CLASSIFICATION' }
        foreach ($phrase in $rule.Phrases) {
            if ($phrase -isnot [string] -or $phrase.Length -notin 1..80 -or $phrase -cne $phrase.Trim() -or $phrase -match '[\x00-\x1f]') { throw 'TFI_CAL_CLASSIFICATION' }
        }
    }
    $json=ConvertTo-Json -InputObject $Value -Depth 8 -Compress
    [pscustomobject]@{Profile=(ConvertFrom-Json -InputObject $json);Fingerprint=(Get-TfiOutlookHash $json)}
}
function Get-TfiCalendarCategory($Event,$Classification) {
    if ($null -eq $Event.PurposeText) {return 'Inconclusive'}
    $matches=@(foreach ($rule in $Classification.Profile.Rules) {
        if (Test-TfiSemanticCandidateLiteral $Event.PurposeText $rule.Phrases) { $rule.Category }
    })
    if ($matches.Count -eq 1) {return $matches[0]}
    'Inconclusive'
}
function ConvertTo-TfiCalendarSettings($Value) {
    Assert-TfiOutlookFields $Value @('Enabled','FromUtc','WindowStart','WindowEnd','Workdays','WorkIntervals','Holidays','IncludeTentative','Sources','Classification')
    if ($Value.Enabled -isnot [bool] -or $Value.IncludeTentative -isnot [bool]) { throw 'TFI_CAL_CONFIG' }
    $null=Get-TfiOutlookUtc $Value.FromUtc
    $start=Get-TfiCalDay $Value.WindowStart;$end=Get-TfiCalDay $Value.WindowEnd
    if (($end-$start).Days -notin 1..31) { throw 'TFI_CAL_WINDOW' }
    if ($Value.Workdays -isnot [array] -or $Value.Workdays.Count -gt 7 -or @($Value.Workdays | Sort-Object -Unique).Count -ne $Value.Workdays.Count) { throw 'TFI_CAL_CONFIG' }
    foreach ($d in $Value.Workdays) { if (($d -isnot [int] -and $d -isnot [long]) -or $d -notin 0..6) { throw 'TFI_CAL_CONFIG' } }
    if ($Value.WorkIntervals -isnot [array] -or $Value.WorkIntervals.Count -gt 4) { throw 'TFI_CAL_CONFIG' }
    $previous=0
    foreach ($interval in $Value.WorkIntervals) {
        Assert-TfiOutlookFields $interval @('Start','End')
        $a=Get-TfiCalMinute $interval.Start;$b=Get-TfiCalMinute $interval.End
        if ($a -lt $previous -or $b -le $a) { throw 'TFI_CAL_CONFIG' };$previous=$b
    }
    if ($Value.Holidays -isnot [array] -or $Value.Holidays.Count -gt 31 -or @($Value.Holidays | Sort-Object -Unique).Count -ne $Value.Holidays.Count) { throw 'TFI_CAL_CONFIG' }
    foreach ($d in $Value.Holidays) { $null=Get-TfiCalDay $d }
    if ($Value.Sources -isnot [array] -or $Value.Sources.Count -ne 2) { throw 'TFI_CAL_CONFIG' }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($entry in $Value.Sources) {
        Assert-TfiOutlookFields $entry @('Id','Enabled','Unavailable')
        if ($entry.Id -cnotin @('cal-shared','cal-independent') -or -not $seen.Add($entry.Id) -or $entry.Enabled -isnot [bool] -or $entry.Unavailable -isnot [bool]) { throw 'TFI_CAL_CONFIG' }
    }
    if ($Value.Enabled -and @($Value.Sources | Where-Object Enabled).Count -eq 0) { throw 'TFI_CAL_CONFIG' }
    $null=New-TfiCalendarClassification $Value.Classification
    ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value -Depth 12 -Compress)
}
function Assert-TfiCalendarEvent($Row,[string]$Calendar,[string]$Source) {
    Assert-TfiOutlookFields $Row @('DeliveryId','ObservedUtc','Surface','Kind','Event','Notice')
    Assert-TfiCalId $Row.DeliveryId
    if ($null -eq (Get-TfiOutlookUtc $Row.ObservedUtc) -or $Row.Kind -cnotin @('Event','Notice')) { throw 'TFI_CAL_EVENT' }
    if ($Row.Kind -ceq 'Event') {
        $e=$Row.Event
        if ($null -ne $Row.Notice -or $Row.Surface -cnotin @('OutlookAgenda','TeamsAgenda') -or ($Source -ceq 'cal-independent' -and $Row.Surface -cne 'TeamsAgenda')) { throw 'TFI_CAL_EVENT' }
        Assert-TfiOutlookFields $e @('Calendar','Occurrence','Revision','Series','EventKey','Kind','StartUtc','EndUtc','OriginalZone','AllDay','Exception','PurposeText','Modality','Availability','Response','Role','OrganizerScope','ParticipantScope','RequiredCount','OptionalCount','ChangeKind')
        foreach ($id in @($e.Calendar,$e.Occurrence,$e.EventKey)) { Assert-TfiCalId $id }
        if ($null -ne $e.Series) { Assert-TfiCalId $e.Series }
        if ($e.Calendar -cne $Calendar -or ($e.Revision -isnot [int] -and $e.Revision -isnot [long]) -or $e.Revision -notin 1..1000 -or
            $e.Kind -cnotin @('Created','Updated','Cancelled','Deleted') -or ($e.Kind -ceq 'Created') -ne ($e.Revision -eq 1) -or
            $null -eq (Get-TfiOutlookUtc $e.StartUtc) -or $null -eq (Get-TfiOutlookUtc $e.EndUtc) -or $e.EndUtc -cle $e.StartUtc -or
            $e.OriginalZone -cnotin @('America/Sao_Paulo','UTC') -or $e.AllDay -isnot [bool] -or $e.Exception -isnot [bool] -or ($e.Exception -and $null -eq $e.Series) -or
            ($null -ne $e.PurposeText -and ($e.PurposeText -isnot [string] -or $e.PurposeText.Length -gt 500)) -or
            $e.Modality -cnotin @('Online','InPerson','Hybrid','Individual','Unknown') -or $e.Availability -cnotin @('Busy','Tentative','Free','OutOfOffice','Unknown') -or
            $e.Response -cnotin @('Accepted','Tentative','Declined','Pending','Unknown','NotApplicable') -or
            $e.Role -cnotin @('Organizer','Required','Optional','Unknown') -or $e.OrganizerScope -cnotin @('Internal','External','Unknown') -or
            $e.ParticipantScope -cnotin @('Internal','External','Mixed','Unknown') -or $e.ChangeKind -cnotin @('Initial','Time','Status','Participants','Organizer','Modality','Content','Recurrence','Response','Other')) { throw 'TFI_CAL_EVENT' }
        foreach ($count in @($e.RequiredCount,$e.OptionalCount)) {
            if ($null -ne $count -and (($count -isnot [int] -and $count -isnot [long]) -or $count -notin 0..10000)) { throw 'TFI_CAL_EVENT' }
        }
    } else {
        $n=$Row.Notice
        if ($null -ne $Row.Event -or $Row.Surface -cnotin @('OutlookEmail','TeamsMessage')) { throw 'TFI_CAL_NOTICE' }
        Assert-TfiOutlookFields $n @('Nature','Role','Direction','Relations')
        if ($n.Nature -cnotin @('Invite','Update','Cancel','Reminder','Forward','Share','Response') -or $n.Role -cnotin @('Organizer','Required','Optional','Unknown') -or
            $n.Direction -cnotin @('Received','Sent','Unknown') -or $n.Relations -isnot [array] -or $n.Relations.Count -gt 8) { throw 'TFI_CAL_NOTICE' }
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($relation in $n.Relations) {
            Assert-TfiOutlookFields $relation @('Calendar','Occurrence','Evidence')
            Assert-TfiCalId $relation.Calendar;Assert-TfiCalId $relation.Occurrence
            if ($relation.Calendar -cne $Calendar -or $relation.Evidence -cnotin @('Stable','Contextual','Contradictory','Unknown') -or -not $seen.Add($relation.Calendar+'|'+$relation.Occurrence)) { throw 'TFI_CAL_NOTICE' }
        }
    }
}
function Get-TfiCalendarCorpus([string]$Source) {
    if ($Source -cnotin @('cal-shared','cal-independent')) { throw 'TFI_CAL_SOURCE' }
    $raw=[IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot 'synthetic-data/calendar/corpus.v1.json'),[Text.UTF8Encoding]::new($false,$true))
    $fixture=ConvertFrom-Json -InputObject $raw
    Assert-TfiOutlookFields $fixture @('Schema','Sources')
    if ($fixture.Schema -cne 'TFI.Calendar.Corpus/1.0' -or $fixture.Sources -isnot [array] -or $fixture.Sources.Count -ne 2) { throw 'TFI_CAL_CORPUS' }
    $match=@($fixture.Sources | Where-Object Id -CEQ $Source)
    if ($match.Count -ne 1) { throw 'TFI_CAL_CORPUS' }
    $feed=$match[0];Assert-TfiOutlookFields $feed @('Id','Calendar','Events')
    $calendar=if ($Source -ceq 'cal-shared') {'shared-calendar'} else {'independent-calendar'}
    if ($feed.Calendar -cne $calendar -or $feed.Events -isnot [array] -or $feed.Events.Count -notin 1..200) { throw 'TFI_CAL_CORPUS' }
    $last=''
    foreach ($row in $feed.Events) {
        Assert-TfiCalendarEvent $row $calendar $Source
        if ($row.ObservedUtc -clt $last) { throw 'TFI_CAL_ORDER' };$last=$row.ObservedUtc
    }
    [pscustomobject]@{Calendar=$calendar;Events=$feed.Events;Fingerprint=(Get-TfiOutlookHash ('TFI.Calendar/1.0|'+$Source+'|'+(ConvertTo-Json -InputObject $feed -Depth 12 -Compress)))}
}
function New-TfiCalendarSession($Store,$Entry,$Settings) {
    if ($Store.Closed -or $Store.ReadOnly) { throw 'TFI_CAL_SCOPE' }
    $corpus=Get-TfiCalendarCorpus $Entry.Id
    $initial=Get-TfiOutlookUtc $Settings.FromUtc
    $classification=New-TfiCalendarClassification $Settings.Classification
    $state=& (Get-Module TFI.Persistence) {
        param($s,$id,$key,$fp,$utc,$classification)
        if ((Invoke-TfiSql $s.Connection 'PRAGMA user_version' @{} Scalar) -notin @(5,6)) { throw 'TFI_CAL_SCHEMA' }
        $p=@{source=$id;calendar=$key;fingerprint=$fp;initial=$utc;classification=$classification}
        if ((Invoke-TfiSql $s.Connection 'SELECT count(*) FROM cal_source WHERE classification_fingerprint<>@classification OR initial_utc IS NOT @initial' $p Scalar) -ne 0) { throw 'TFI_CAL_CONFIGURATION_CHANGED' }
        $row=Invoke-TfiSql $s.Connection 'SELECT * FROM cal_source WHERE source=@source' $p Row
        if ($null -eq $row) {
            Assert-TfiCapacity $s
            Invoke-TfiSql $s.Connection 'INSERT INTO cal_source(source,calendar_key,fingerprint,classification_fingerprint,initial_utc) VALUES(@source,@calendar,@fingerprint,@classification,@initial)' $p
            $row=Invoke-TfiSql $s.Connection 'SELECT * FROM cal_source WHERE source=@source' $p Row
        }
        if ($row.calendar_key -cne $key -or $row.fingerprint -cne $fp -or $row.classification_fingerprint -cne $classification -or [string]$row.initial_utc -cne [string]$utc) { throw 'TFI_CAL_CONFIGURATION_CHANGED' }
        $row
    } $Store $Entry.Id $corpus.Calendar $corpus.Fingerprint $initial $classification.Fingerprint
    if ($state.position -gt $corpus.Events.Count) { throw 'TFI_CAL_CURSOR' }
    [pscustomobject]@{Store=$Store;Instance=$Entry.Id;Corpus=$corpus;Fingerprint=$corpus.Fingerprint;InitialUtc=$initial;Unavailable=$Entry.Unavailable;Classification=$classification}
}
function Get-TfiCalendarState($Session) {
    & (Get-Module TFI.Persistence) { param($s,$id) Invoke-TfiSql $s.Connection 'SELECT * FROM cal_source WHERE source=@source' @{source=$id} Row } $Session.Store $Session.Instance
}
function Get-TfiCalendarBatch($Session,$State,[ValidateRange(1,7)][int]$Size) {
    if ($State.fingerprint -cne $Session.Fingerprint -or $State.position -lt 0 -or $State.position -gt $Session.Corpus.Events.Count) { throw 'TFI_CAL_CURSOR' }
    $end=[Math]::Min($Session.Corpus.Events.Count,$State.position+$Size)
    $events=@(for ($i=$State.position;$i -lt $end;$i++) {
        $row=$Session.Corpus.Events[$i]
        if ($null -eq $Session.InitialUtc -or $row.ObservedUtc -cge $Session.InitialUtc) { $row }
    })
    [pscustomobject]@{Position=$State.position;Generation=$State.generation;Next=$end;Complete=($end -eq $Session.Corpus.Events.Count);Events=$events}
}
function Invoke-TfiCalendarBatch($Session,[ValidateRange(1,7)][int]$Size,$AcquiredBatch=$null,[switch]$Unavailable,[ValidateSet('None','BeforeCommit','AfterCommit')][string]$Fault='None') {
    $state=Get-TfiCalendarState $Session
    if ($Unavailable) {
        & (Get-Module TFI.Persistence) {
            param($s,$id,$generation)
            Assert-TfiCapacity $s
            Invoke-TfiSql $s.Connection "UPDATE cal_source SET generation=generation+CASE WHEN availability<>'Unavailable' THEN 1 ELSE 0 END,availability='Unavailable' WHERE source=@source AND generation=@generation" @{source=$id;generation=$generation}
        } $Session.Store $Session.Instance $state.generation
        return [pscustomobject]@{State='Unavailable';Complete=$false;Observations=0;Position=$state.position}
    }
    $batch=Get-TfiCalendarBatch $Session $state $Size
    if ($null -ne $AcquiredBatch) {
        Assert-TfiOutlookFields $AcquiredBatch @('Position','Generation','Next','Complete','Events')
        if ($AcquiredBatch.Events -isnot [array] -or $AcquiredBatch.Complete -isnot [bool] -or
            (ConvertTo-Json -InputObject $AcquiredBatch -Depth 12 -Compress) -cne (ConvertTo-Json -InputObject $batch -Depth 12 -Compress)) { throw 'TFI_CAL_STALE' }
    }
    $rows=@(foreach ($row in $batch.Events) {
        $payload=if ($row.Kind -ceq 'Event') {$row.Event} else {$row.Notice}
        [pscustomobject]@{Row=$row;Fingerprint=(Get-TfiOutlookHash (ConvertTo-Json -InputObject $payload -Depth 10 -Compress));Category=if ($row.Kind -ceq 'Event') {Get-TfiCalendarCategory $row.Event $Session.Classification} else {$null}}
    })
    & (Get-Module TFI.Persistence) {
        param($s,$id,$fp,$b,$rows,$fault,$classification)
        if ($s.Closed -or $s.ReadOnly -or $rows.Count -gt $s.MaxBatch) { throw 'TFI_CAL_SCOPE' }
        $db=$s.Connection
        $pending=Invoke-TfiSql $db 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar
        if ($pending+$rows.Count -gt $s.MaxBacklog) { throw 'TFI_CAL_BACKPRESSURE' }
        Assert-TfiCapacity $s -Admission -Pending ($pending+$rows.Count)
        $tx=Begin-TfiDbTransaction $db $true
        try {
            $q=@{source=$id;fingerprint=$fp;position=$b.Position;generation=$b.Generation;next=$b.Next}
            $cur=Invoke-TfiSql $db 'SELECT * FROM cal_source WHERE source=@source' $q Row $tx
            if ($cur.fingerprint -cne $fp -or $cur.classification_fingerprint -cne $classification -or $cur.position -ne $b.Position -or $cur.generation -ne $b.Generation) { throw 'TFI_CAL_STALE' }
            $seq=[long]$cur.confirmed
            foreach ($item in $rows) {
                $row=$item.Row;$seq++
                $p=@{source=$id;delivery=$row.DeliveryId;fingerprint=$item.Fingerprint;observed=$row.ObservedUtc;surface=$row.Surface;kind=$row.Kind;seq=$seq;calendar=$null;occurrence=$null;revision=$null}
                $old=Invoke-TfiSql $db 'SELECT fingerprint FROM cal_delivery WHERE source=@source AND delivery=@delivery' $p Row $tx
                if ($null -ne $old) {
                    if ($old.fingerprint -cne $item.Fingerprint) { throw 'TFI_CAL_DELIVERY_CONFLICT' }
                    $p.disposition='Replay'
                    if ($row.Kind -ceq 'Event') { $p.calendar=$row.Event.Calendar;$p.occurrence=$row.Event.Occurrence;$p.revision=$row.Event.Revision }
                } else {
                    Invoke-TfiSql $db 'INSERT INTO cal_delivery VALUES(@source,@delivery,@fingerprint)' $p Exec $tx
                    if ($row.Kind -ceq 'Event') {
                        $e=$row.Event;$p.calendar=$e.Calendar;$p.occurrence=$e.Occurrence;$p.revision=$e.Revision
                        $rev=Invoke-TfiSql $db 'SELECT fingerprint FROM cal_revision WHERE calendar_key=@calendar AND occurrence=@occurrence AND revision=@revision' $p Row $tx
                        if ($null -ne $rev) { $p.disposition=if ($rev.fingerprint -ceq $item.Fingerprint) {'Duplicate'} else {'Conflict'} }
                        else {
                            $head=Invoke-TfiSql $db 'SELECT max(revision) FROM cal_revision WHERE calendar_key=@calendar AND occurrence=@occurrence' $p Scalar $tx
                            $p.disposition=if ($null -eq $head) {if ($e.Kind -ceq 'Created') {'Accepted'} else {'OrphanRevision'}} elseif ($head -gt $e.Revision) {'LateRevision'} else {'Correction'}
                            $p.event_kind=$e.Kind;$p.event_key=$e.EventKey;$p.series=$e.Series;$p.start=$e.StartUtc;$p.end=$e.EndUtc;$p.zone=$e.OriginalZone
                            $p.all_day=[int]$e.AllDay;$p.exception=[int]$e.Exception;$p.category=$item.Category;$p.config=$classification;$p.modality=$e.Modality;$p.availability=$e.Availability
                            $p.response=$e.Response;$p.role=$e.Role;$p.organizer=$e.OrganizerScope;$p.participants=$e.ParticipantScope;$p.required=$e.RequiredCount;$p.optional=$e.OptionalCount;$p.change=$e.ChangeKind
                            $p.attention=if ($e.Kind -cin @('Cancelled','Deleted') -or $e.Response -ceq 'Declined') {'Suppress'} elseif ($e.Role -ceq 'Unknown' -or $e.Response -ceq 'Unknown') {'Inconclusive'} elseif ($e.Response -ceq 'Pending' -or ($e.Kind -ceq 'Updated' -and $e.ChangeKind -cin @('Time','Participants','Organizer','Recurrence'))) {'Review'} else {'Informational'}
                            Invoke-TfiSql $db @'
INSERT INTO cal_revision(calendar_key,occurrence,revision,fingerprint,series_key,event_key,kind,start_utc,end_utc,observed_utc,original_zone,all_day,exception_flag,category,modality,availability,response,role,organizer_scope,participant_scope,required_count,optional_count,change_kind,attention,config_fingerprint,method)
VALUES(@calendar,@occurrence,@revision,@fingerprint,@series,@event_key,@event_kind,@start,@end,@observed,@zone,@all_day,@exception,@category,@modality,@availability,@response,@role,@organizer,@participants,@required,@optional,@change,@attention,@config,'calendar-rules-1.0')
'@ $p Exec $tx
                        }
                    } else {
                        $n=$row.Notice;$p.disposition='Notice';$p.nature=$n.Nature;$p.direction=$n.Direction;$p.role=$n.Role
                        $p.attention=if ($n.Role -ceq 'Unknown' -or $n.Direction -ceq 'Unknown') {'Inconclusive'} elseif ($n.Direction -ceq 'Received' -and $n.Role -ceq 'Required' -and $n.Nature -cin @('Invite','Update','Cancel')) {'Review'} else {'Informational'}
                        $p.priority=if ($p.attention -ceq 'Review') {'P2'} elseif ($p.attention -ceq 'Inconclusive') {'PX'} else {'P3'}
                        Invoke-TfiSql $db 'INSERT INTO cal_notice VALUES(@source,@delivery,@nature,@direction,@role,@priority,@attention,@observed)' $p Exec $tx
                        $idx=0
                        foreach ($rel in $n.Relations) {
                            $idx++;$rp=@{source=$id;delivery=$row.DeliveryId;candidate=$idx;calendar=$rel.Calendar;occurrence=$rel.Occurrence;evidence=$rel.Evidence}
                            # Uma chave estável só recebe este estado quando a ocorrência já foi observada sem conflito.
                            if ($rp.evidence -ceq 'Stable' -and ($n.Relations.Count -ne 1 -or (Invoke-TfiSql $db 'SELECT count(*) FROM cal_revision WHERE calendar_key=@calendar AND occurrence=@occurrence' $rp Scalar $tx) -eq 0 -or
                                (Invoke-TfiSql $db "SELECT count(*) FROM cal_observation WHERE calendar_key=@calendar AND occurrence=@occurrence AND disposition='Conflict'" $rp Scalar $tx) -gt 0)) { $rp.evidence='Unknown' }
                            Invoke-TfiSql $db "INSERT INTO cal_relation VALUES(@source,@delivery,@candidate,@calendar,@occurrence,@evidence,'calendar-relation-1.0')" $rp Exec $tx
                        }
                    }
                }
                Invoke-TfiSql $db 'INSERT INTO cal_observation VALUES(@source,@seq,@delivery,@observed,@surface,@kind,@disposition,@calendar,@occurrence,@revision)' $p Exec $tx
            }
            $q.confirmed=$seq
            Invoke-TfiSql $db "UPDATE cal_source SET position=@next,confirmed=@confirmed,generation=generation+CASE WHEN position<>@next OR availability<>'Available' THEN 1 ELSE 0 END,availability='Available' WHERE source=@source" $q Exec $tx
            Assert-TfiCapacity $s -Admission -Pending $pending
            if ($fault -ceq 'BeforeCommit') { throw 'TFI_CAL_BEFORE_COMMIT' }
            $tx.Commit()
            if ($fault -ceq 'AfterCommit') { throw 'TFI_CAL_AFTER_COMMIT' }
            [pscustomobject]@{State=if ($b.Complete) {'Completed'} else {'Available'};Complete=$b.Complete;Observations=$rows.Count;Position=$b.Next}
        } finally { $tx.Dispose() }
    } $Session.Store $Session.Instance $Session.Fingerprint $batch $rows $Fault $Session.Classification.Fingerprint
}
