# Cálculo de ocupação sobre ocorrências únicas vigentes; não sobre notificações ou revisões.
. (Join-Path $PSScriptRoot "CalendarPlans.ps1")
function Get-TfiCalUtcDate([string]$Value) {
    [datetimeoffset]::ParseExact($Value,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}
function Get-TfiCalLocalBoundary([datetime]$Day,[int]$Minute,$Zone) {
    $local=[datetime]::SpecifyKind($Day.Date.AddMinutes($Minute),[DateTimeKind]::Unspecified)
    if ($Zone.IsInvalidTime($local) -or $Zone.IsAmbiguousTime($local)) { throw 'TFI_CAL_DST_BOUNDARY' }
    [TimeZoneInfo]::ConvertTimeToUtc($local,$Zone)
}
function Get-TfiCalClip([datetime]$Start,[datetime]$End,[datetime]$Left,[datetime]$Right) {
    $a=if ($Start -gt $Left) {$Start} else {$Left}
    $b=if ($End -lt $Right) {$End} else {$Right}
    if ($b -gt $a) { [pscustomobject]@{Start=$a;End=$b} }
}
function Measure-TfiCalIntervals([object[]]$Intervals,[datetime]$Left,[datetime]$Right) {
    # Sweep por fronteira UTC: fim exclusivo, eventos simultâneos agrupados.
    $points=[Collections.Generic.SortedDictionary[long,int]]::new()
    $points[$Left.Ticks]=0;$points[$Right.Ticks]=0
    $gross=0.0
    foreach ($interval in $Intervals) {
        $clip=Get-TfiCalClip $interval.Start $interval.End $Left $Right
        if ($null -eq $clip) { continue }
        $gross+=($clip.End-$clip.Start).TotalSeconds
        foreach ($tick in @($clip.Start.Ticks,$clip.End.Ticks)) { if (-not $points.ContainsKey($tick)) { $points[$tick]=0 } }
        $points[$clip.Start.Ticks]++;$points[$clip.End.Ticks]--
    }
    $active=0;$previous=$Left.Ticks;$unique=0.0;$conflict=0.0;$freeStart=$Left.Ticks
    $free=[Collections.Generic.List[double]]::new()
    foreach ($point in $points.GetEnumerator()) {
        $seconds=($point.Key-$previous)/[double][TimeSpan]::TicksPerSecond
        if ($active -gt 0) { $unique+=$seconds }
        if ($active -gt 1) { $conflict+=$seconds }
        $next=$active+$point.Value
        if ($active -eq 0 -and $next -gt 0 -and $point.Key -gt $freeStart) { $free.Add(($point.Key-$freeStart)/[double][TimeSpan]::TicksPerSecond) }
        if ($active -gt 0 -and $next -eq 0) { $freeStart=$point.Key }
        $active=$next;$previous=$point.Key
    }
    if ($active -ne 0) { throw 'TFI_CAL_SWEEP' }
    if ($freeStart -lt $Right.Ticks) { $free.Add(($Right.Ticks-$freeStart)/[double][TimeSpan]::TicksPerSecond) }
    [pscustomobject]@{Gross=$gross;Unique=$unique;Conflict=$conflict;FreeBlocks=@($free.ToArray())}
}
function Get-TfiCalEligibility($Row,[bool]$IncludeTentative) {
    if ($Row.conflicted -ne 0) { return 'Unknown' }
    if ($Row.kind -cin @('Cancelled','Deleted') -or $Row.response -ceq 'Declined' -or $Row.availability -ceq 'Free') { return 'Excluded' }
    if ( $Row.availability -ceq 'Unknown' -or $Row.response -ceq 'Unknown') { return 'Unknown' }
    if ($Row.availability -ceq 'Tentative' -or $Row.response -ceq 'Tentative') {
        if (-not $IncludeTentative) { return 'TentativeExcluded' }
    }
    'Eligible'
}
function Get-TfiCalendarInsights($Store,$Settings) {
    $enabled=@($Settings.Sources | Where-Object Enabled)
    $ids=@($enabled | ForEach-Object {$_.Id})
    $classification=New-TfiCalendarClassification $Settings.Classification
    $expected=@{};$fingerprints=@{}
    foreach ($id in $ids) { $corpus=Get-TfiCalendarCorpus $id;$expected[$id]=$corpus.Events.Count;$fingerprints[$id]=$corpus.Fingerprint }
    $noticeSql=$null
    try { $noticeSql=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'CalendarNoticeProjection.sql'),[Text.UTF8Encoding]::new($false,$true)) } catch { }
    # Leitura consistente de todas as tabelas da agenda no mesmo snapshot.
    $raw=& (Get-Module TFI.Persistence) {
        param($s,$ids,$noticeSql)
        $db=$s.Connection;$tx=Begin-TfiDbTransaction $db $false
        try {
            # As duas chaves são fixas; parâmetros, nunca SQL oriundo de configuração.
            $p=@{shared=if ('cal-shared' -cin $ids) {'cal-shared'} else {''};independent=if ('cal-independent' -cin $ids) {'cal-independent'} else {''}}
            $states=Invoke-TfiSql $db 'SELECT * FROM cal_source WHERE source IN (@shared,@independent) ORDER BY source' $p Rows $tx
            $current=Invoke-TfiSql $db @'
SELECT r.*, CASE WHEN EXISTS(SELECT 1 FROM cal_observation o WHERE o.calendar_key=r.calendar_key AND o.occurrence=r.occurrence AND o.revision=r.revision AND o.disposition='Conflict') THEN 1 ELSE 0 END AS conflicted,
(SELECT count(DISTINCT surface) FROM cal_observation o WHERE o.calendar_key=r.calendar_key AND o.occurrence=r.occurrence AND o.disposition IN ('Accepted','Correction','LateRevision','OrphanRevision','Duplicate')) AS surfaces,
(SELECT count(*) FROM cal_observation o WHERE o.calendar_key=r.calendar_key AND o.occurrence=r.occurrence AND o.surface='TeamsAgenda' AND o.disposition IN ('Accepted','Correction','LateRevision','OrphanRevision','Duplicate')) AS teams_surface,
(SELECT count(*) FROM cal_observation o WHERE o.calendar_key=r.calendar_key AND o.occurrence=r.occurrence AND o.surface='OutlookAgenda' AND o.disposition IN ('Accepted','Correction','LateRevision','OrphanRevision','Duplicate')) AS outlook_surface
FROM cal_revision r WHERE r.calendar_key IN (SELECT calendar_key FROM cal_source WHERE source IN (@shared,@independent))
AND r.revision=(SELECT max(revision) FROM cal_revision WHERE calendar_key=r.calendar_key AND occurrence=r.occurrence)
ORDER BY r.start_utc,r.calendar_key,r.occurrence
'@ $p Rows $tx
            $history=Invoke-TfiSql $db @'
SELECT kind,change_kind,count(*) AS value FROM cal_revision WHERE calendar_key IN
(SELECT calendar_key FROM cal_source WHERE source IN (@shared,@independent)) GROUP BY kind,change_kind ORDER BY kind,change_kind
'@ $p Rows $tx
            $dispositions=Invoke-TfiSql $db 'SELECT disposition,count(*) AS value FROM cal_observation WHERE source IN (@shared,@independent) GROUP BY disposition ORDER BY disposition' $p Rows $tx
            $notices=Invoke-TfiSql $db 'SELECT nature,direction,role,priority,attention,count(*) AS value FROM cal_notice WHERE source IN (@shared,@independent) GROUP BY nature,direction,role,priority,attention ORDER BY nature,direction,role,priority,attention' $p Rows $tx
            $relations=Invoke-TfiSql $db 'SELECT evidence,count(*) AS value FROM cal_relation WHERE source IN (@shared,@independent) GROUP BY evidence ORDER BY evidence' $p Rows $tx
            $noticeSources=Invoke-TfiSql $db "SELECT surface,count(*) AS value FROM cal_observation WHERE source IN (@shared,@independent) AND disposition='Notice' GROUP BY surface ORDER BY surface" $p Rows $tx
            $deliveries=Invoke-TfiSql $db 'SELECT count(*) FROM cal_delivery WHERE source IN (@shared,@independent)' $p Scalar $tx
            $noticeProjection=[pscustomobject]@{Schema='TFI.Calendar.NoticeEvidence/1.0';State='Unavailable';Rows=@()}
            if (-not [string]::IsNullOrWhiteSpace($noticeSql)) {
                try {
                    $nr=Invoke-TfiSql $db $noticeSql $p Rows $tx
                    $noticeProjection.Rows=@(foreach ($r in $nr) { [pscustomobject][ordered]@{Surface=$r.surface;Nature=$r.nature;Direction=$r.direction;Role=$r.role;Attention=$r.attention;RelationState=$r.relation_state;TargetState=$r.target_state;Notices=[long]$r.notices;Candidates=[long]$r.candidates} })
                    $noticeProjection.State=if ($noticeProjection.Rows.Count) {'Available'} else {'Empty'}
                } catch { $noticeProjection.Rows=@();$noticeProjection.State='Unavailable' }
            }
            $tx.Commit()
            [pscustomobject]@{States=$states;Current=$current;History=$history;Dispositions=$dispositions;Notices=$notices;Relations=$relations;NoticeSources=$noticeSources;Deliveries=$deliveries;NoticeEvidence=$noticeProjection}
        } finally {$tx.Dispose()}
    } $Store $ids $noticeSql
    foreach ($state in $raw.States) {
        if ($state.fingerprint -cne $fingerprints[$state.source] -or $state.classification_fingerprint -cne $classification.Fingerprint -or [string]$state.initial_utc -cne [string]$Settings.FromUtc) { throw 'TFI_CAL_CONFIGURATION_CHANGED' }
    }
    $complete=$null -eq $Settings.FromUtc
    $sources=@(foreach ($id in $ids) {
        $state=@($raw.States | Where-Object { $_.source -ceq $id })
        $ready=$state.Count -eq 1 -and $state[0].availability -ceq 'Available' -and $state[0].position -eq $expected[$id]
        if (-not $ready) { $complete=$false }
        [pscustomobject]@{Source=$id;State=if ($state.Count -eq 0) {'Unknown'} else {$state[0].availability};Complete=$ready
            Position=if ($state.Count -eq 0) {0} else {$state[0].position};Expected=$expected[$id];Observations=if ($state.Count -eq 0) {0} else {$state[0].confirmed}}
    })
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $start=Get-TfiCalDay $Settings.WindowStart;$end=Get-TfiCalDay $Settings.WindowEnd
    $windowA=Get-TfiCalLocalBoundary $start 0 $zone;$windowB=Get-TfiCalLocalBoundary $end 0 $zone
    $seriesIndex=@{}
    $projectionRows=@(foreach ($row in $raw.Current) {
        $a=Get-TfiCalUtcDate $row.start_utc;$b=Get-TfiCalUtcDate $row.end_utc
        if ($b -le $windowA -or $a -ge $windowB) {continue}
        $eligibility=Get-TfiCalEligibility $row $Settings.IncludeTentative
        $series=$null
        if ($null -ne $row.series_key) {
            $key=$row.calendar_key+'|'+$row.series_key
            if (-not $seriesIndex.ContainsKey($key)) { $seriesIndex[$key]=$seriesIndex.Count+1 }
            $series=$seriesIndex[$key]
        }
        [pscustomobject]@{Start=$a;End=$b;Category=$row.category;Availability=$row.availability;Response=$row.response;Role=$row.role
            Organizer=$row.organizer_scope;ParticipantScope=$row.participant_scope;Required=$row.required_count;Optional=$row.optional_count
            Modality=$row.modality;Attention=$row.attention;Recurring=($null -ne $row.series_key);Exception=($row.exception_flag -eq 1)
            AllDay=($row.all_day -eq 1);Eligibility=$eligibility;ConflictEvidence=($row.conflicted -ne 0)
            Source=if ($row.calendar_key -ceq 'shared-calendar') {'Shared'} else {'Independent'}
            Representations=$row.surfaces;Status=$row.kind;Series=$series;TeamsSeen=($row.teams_surface -gt 0);OutlookSeen=($row.outlook_surface -gt 0)
            Active=($row.kind -cnotin @('Cancelled','Deleted') -or $row.conflicted -ne 0)
            Tentative=($row.availability -ceq 'Tentative' -or $row.response -ceq 'Tentative')}
    })
    $events=@($projectionRows | Where-Object Active)
    $eligible=@($events | Where-Object Eligibility -CEQ 'Eligible')
    $meeting=@($eligible | Where-Object { $_.Modality -cin @('Online','InPerson','Hybrid') })
    $focus=@($eligible | Where-Object Category -CEQ 'Focus')
    $recurring=@($eligible | Where-Object Recurring)
    $unknown=@($events | Where-Object Eligibility -CEQ 'Unknown')
    $conflicting=@($raw.Current | Where-Object {$_.conflicted -ne 0}).Count -gt 0
    $boundaries=[Collections.Generic.List[object]]::new()
    $days=@(for ($day=$start;$day -lt $end;$day=$day.AddDays(1)) {
        $iso=$day.ToString('yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)
        $a=Get-TfiCalLocalBoundary $day 0 $zone;$b=Get-TfiCalLocalBoundary ($day.AddDays(1)) 0 $zone
        $overall=Measure-TfiCalIntervals $eligible $a $b
        $meet=Measure-TfiCalIntervals $meeting $a $b
        $protected=Measure-TfiCalIntervals $focus $a $b
        $recur=Measure-TfiCalIntervals $recurring $a $b
        $dayUnknown=@($unknown | Where-Object { $_.Start -lt $b -and $_.End -gt $a }).Count
        $dayWork=[Collections.Generic.List[object]]::new()
        $hourEdges=[Collections.Generic.List[long]]::new()
        $hourEdges.Add(([DateTimeOffset]$a).ToUnixTimeSeconds())
        $workSeconds=0.0;$within=0.0;$freeBlocks=[Collections.Generic.List[double]]::new()
        if ([int]$day.DayOfWeek -in $Settings.Workdays -and $iso -cnotin $Settings.Holidays) {
            foreach ($interval in $Settings.WorkIntervals) {
                $wa=Get-TfiCalLocalBoundary $day (Get-TfiCalMinute $interval.Start) $zone
                $wb=Get-TfiCalLocalBoundary $day (Get-TfiCalMinute $interval.End) $zone
                $dayWork.Add(@(([DateTimeOffset]$wa).ToUnixTimeSeconds(),([DateTimeOffset]$wb).ToUnixTimeSeconds()))
                $measure=Measure-TfiCalIntervals $eligible $wa $wb
                $workSeconds+=($wb-$wa).TotalSeconds;$within+=$measure.Unique
                foreach ($length in $measure.FreeBlocks) { $freeBlocks.Add($length) }
            }
        }
        $known=$complete -and -not $conflicting -and $dayUnknown -eq 0
        $hours=@(for ($h=0;$h -lt 24;$h++) {
            $ha=Get-TfiCalLocalBoundary $day ($h*60) $zone;$hb=Get-TfiCalLocalBoundary $day (($h+1)*60) $zone
            $hourEdges.Add(([DateTimeOffset]$hb).ToUnixTimeSeconds())
            (Measure-TfiCalIntervals $eligible $ha $hb).Unique/60.0
        })
        $boundaries.Add([pscustomobject]@{Day=$iso;Week=$day.AddDays(-(([int]$day.DayOfWeek+6)%7)).ToString('yyyy-MM-dd');Month=$day.ToString('yyyy-MM')
            Hours=$hourEdges.ToArray();Work=$dayWork.ToArray();Weekday=[int]$day.DayOfWeek
            Holiday=($iso -cin $Settings.Holidays);SourceComplete=$complete;RepresentationConflict=$conflicting})
        [pscustomobject]@{Day=$iso;Week=$day.AddDays(-(([int]$day.DayOfWeek+6)%7)).ToString('yyyy-MM-dd');Month=$day.ToString('yyyy-MM');GrossMinutes=$overall.Gross/60.0;OccupiedMinutes=$overall.Unique/60.0;ConflictMinutes=$overall.Conflict/60.0
            MeetingGrossMinutes=$meet.Gross/60.0;MeetingOccupiedMinutes=$meet.Unique/60.0;MeetingConflictMinutes=$meet.Conflict/60.0
            FocusProtectedMinutes=$protected.Unique/60.0;RecurringMinutes=$recur.Unique/60.0;WorkMinutes=$workSeconds/60.0
            WithinWorkMinutes=$within/60.0;OutsideWorkMinutes=($overall.Unique-$within)/60.0;UnknownEvents=$dayUnknown
            Coverage=if ($known) {'ControlledComplete'} else {'Partial'}
            OccupancyPercent=if ($known -and $workSeconds -gt 0) {100.0*$within/$workSeconds} else {$null}
            FreeMinutes=if ($known) {($workSeconds-$within)/60.0} else {$null}
            FreeBlocks=if ($known) {$freeBlocks.Count} else {$null}
            LongestFreeMinutes=if ($known) {if ($freeBlocks.Count -gt 0) {($freeBlocks | Measure-Object -Maximum).Maximum/60.0} else {0}} else {$null}
            HourMinutes=$hours}
    })
    $sum=@{}
    foreach ($field in @('GrossMinutes','OccupiedMinutes','ConflictMinutes','MeetingGrossMinutes','MeetingOccupiedMinutes','MeetingConflictMinutes','FocusProtectedMinutes','RecurringMinutes','WorkMinutes','WithinWorkMinutes','OutsideWorkMinutes')) {
        $sum[$field]=[double](($days | Measure-Object -Property $field -Sum).Sum)
    }
    $full=$complete -and -not $conflicting -and $unknown.Count -eq 0
    $summary=[pscustomobject][ordered]@{Observations=[long](($sources | Measure-Object Observations -Sum).Sum);Deliveries=$raw.Deliveries
        Revisions=[long](($raw.History | ForEach-Object {$_.value} | Measure-Object -Sum).Sum);Identities=$raw.Current.Count
        CurrentOccurrences=$events.Count;EligibleOccurrences=$eligible.Count;UnknownOccurrences=$unknown.Count
        PendingOccurrences=@($events | Where-Object Response -CEQ 'Pending').Count;AcceptedOccurrences=@($events | Where-Object Response -CEQ 'Accepted').Count
        TentativeOccurrences=@($events | Where-Object Response -CEQ 'Tentative').Count;DeclinedOccurrences=@($events | Where-Object Response -CEQ 'Declined').Count
        RecurringOccurrences=@($events | Where-Object Recurring).Count;DistinctSeries=@($raw.Current | Where-Object {$null -ne $_.series_key -and $_.kind -cnotin @('Cancelled','Deleted')} | ForEach-Object {$_.calendar_key+'|'+$_.series_key} | Sort-Object -Unique).Count;Exceptions=@($events | Where-Object Exception).Count
        Cancelled=@($raw.Current | Where-Object {$_.kind -ceq 'Cancelled'}).Count;Deleted=@($raw.Current | Where-Object {$_.kind -ceq 'Deleted'}).Count
        Notices=[long](($raw.Notices | ForEach-Object {$_.value} | Measure-Object -Sum).Sum)
        GrossMinutes=$sum.GrossMinutes;OccupiedMinutes=$sum.OccupiedMinutes;ConflictMinutes=$sum.ConflictMinutes
        MeetingGrossMinutes=$sum.MeetingGrossMinutes;MeetingOccupiedMinutes=$sum.MeetingOccupiedMinutes;MeetingConflictMinutes=$sum.MeetingConflictMinutes
        FocusProtectedMinutes=$sum.FocusProtectedMinutes;RecurringMinutes=$sum.RecurringMinutes;WorkMinutes=$sum.WorkMinutes
        WithinWorkMinutes=$sum.WithinWorkMinutes;OutsideWorkMinutes=$sum.OutsideWorkMinutes
        OccupancyPercent=if ($full -and $sum.WorkMinutes -gt 0) {100.0*$sum.WithinWorkMinutes/$sum.WorkMinutes} else {$null}}
    # Linhas anônimas: nenhum identificador de evento/calendário/participante, conteúdo ou alvo de relação.
    $detail=@(foreach ($e in $events) {
        $localA=[TimeZoneInfo]::ConvertTimeFromUtc($e.Start,$zone);$localB=[TimeZoneInfo]::ConvertTimeFromUtc($e.End,$zone)
        $clip=Get-TfiCalClip $e.Start $e.End $windowA $windowB
        [pscustomobject][ordered]@{StartLocal=$localA.ToString('dd/MM/yyyy HH:mm:ss');EndLocal=$localB.ToString('dd/MM/yyyy HH:mm:ss')
            FirstDay=([TimeZoneInfo]::ConvertTimeFromUtc($clip.Start,$zone)).ToString('yyyy-MM-dd')
            LastDay=([TimeZoneInfo]::ConvertTimeFromUtc($clip.End.AddTicks(-1),$zone)).ToString('yyyy-MM-dd')
            Minutes=($clip.End-$clip.Start).TotalMinutes;Category=$e.Category;Availability=$e.Availability;Response=$e.Response;Role=$e.Role
            Organizer=$e.Organizer;ParticipantScope=$e.ParticipantScope;Required=$e.Required;Optional=$e.Optional;Modality=$e.Modality
            Attention=$e.Attention;Recurring=$e.Recurring;Exception=$e.Exception;AllDay=$e.AllDay;Eligibility=$e.Eligibility;Source=$e.Source;Representations=$e.Representations}
    })
    $groups=@(foreach ($dimension in @('Category','Response','Organizer','ParticipantScope','Modality','Eligibility','Source','Role')) {
        foreach ($group in ($detail | Group-Object -Property $dimension | Sort-Object Name)) {
            [pscustomobject]@{Dimension=$dimension;Value=$group.Name;Count=$group.Count}
        }
    })
    $analytics=$null
    if ($projectionRows.Count -le 400) {
        $payload=@(foreach ($e in $projectionRows) {
            [pscustomobject]@{Start=([DateTimeOffset]$e.Start).ToUnixTimeSeconds();End=([DateTimeOffset]$e.End).ToUnixTimeSeconds()
                Category=$e.Category;Response=$e.Response;Organizer=$e.Organizer;Source=$e.Source;Eligibility=$e.Eligibility
                Modality=$e.Modality;Role=$e.Role;ParticipantScope=$e.ParticipantScope;Recurring=$e.Recurring;Exception=$e.Exception
                Series=$e.Series;Status=$e.Status;AllDay=$e.AllDay;Active=$e.Active;Tentative=$e.Tentative;Availability=$e.Availability
                RepresentationConflict=$e.ConflictEvidence;TeamsSeen=$e.TeamsSeen;OutlookSeen=$e.OutlookSeen}
        })
        $planState='Available'
        try { $plans=Get-TfiCalendarPlanProjection $start $end $zone }
        catch {
            $planState='Unavailable'
            $plans=[pscustomobject]@{Events=@();Unresolved=0}
        }
        $analytics=[pscustomobject]@{Schema='TFI.Calendar.Analysis/1.0';Zone='America/Sao_Paulo';Days=$boundaries.ToArray()
            Events=$payload;Projection=$plans.Events;ProjectionUnresolved=$plans.Unresolved;ProjectionState=$planState;IncludeTentative=$Settings.IncludeTentative
            Workdays=@($Settings.Workdays);WorkIntervals=@($Settings.WorkIntervals)}
    }
    [pscustomobject]@{Schema='TFI.Calendar.Insights/1.0';Analysis=$analytics;Method='calendar-rules-1.0';WindowStart=$Settings.WindowStart;WindowEnd=$Settings.WindowEnd
        IncludeTentative=$Settings.IncludeTentative;ClassificationFingerprint=$classification.Fingerprint;Coverage=if ($full) {'ControlledComplete'} else {'Partial'}
        Summary=$summary;Days=$days;Detail=$detail;Groups=$groups;Sources=$sources;NoticeEvidence=$raw.NoticeEvidence
        History=@(foreach ($row in $raw.History) {[pscustomobject]@{Kind=$row.kind;Change=$row.change_kind;Value=$row.value}})
        Dispositions=@(foreach ($row in $raw.Dispositions) {[pscustomobject]@{Disposition=$row.disposition;Value=$row.value}})
        Notices=@(foreach ($row in $raw.Notices) {[pscustomobject]@{Nature=$row.nature;Direction=$row.direction;Role=$row.role;Priority=$row.priority;Attention=$row.attention;Value=$row.value}})
        Relations=@(foreach ($row in $raw.Relations) {[pscustomobject]@{Evidence=$row.evidence;Value=$row.value}})
        NoticeSources=@(foreach ($row in $raw.NoticeSources) {[pscustomobject]@{Surface=$row.surface;Value=$row.value}})}
}
