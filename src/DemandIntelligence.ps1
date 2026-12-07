# Entidades efêmeras a partir de revisão e evidência tipada. O banco continua sendo a fonte.
. (Join-Path $PSScriptRoot 'DemandSettings.ps1')
. (Join-Path $PSScriptRoot 'DemandSnapshot.ps1')

function Get-TfiDemandDeadlineUtc($Row,$Zone) {
    if ($null -eq $Row.Deadline -or $Row.Precision -cnotin @('Date','Minute')) {return}
    $format=if ($Row.Precision -ceq 'Date') {'dd/MM/yyyy'} else {'dd/MM/yyyy HH:mm'}
    $local=[datetime]::ParseExact($Row.Deadline,$format,[Globalization.CultureInfo]::InvariantCulture)
    $end=if ($Row.Precision -ceq 'Date') {$local.AddDays(1)} else {$local.AddMinutes(1)}
    if (-not $Zone.IsAmbiguousTime($end) -and -not $Zone.IsInvalidTime($end)) {[TimeZoneInfo]::ConvertTimeToUtc($end,$Zone)}
}
function Get-TfiDemandLinks($Declarations,$Revisions) {
    $groups=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $links=[Collections.Generic.List[object]]::new()
    foreach ($d in $Declarations) {
        $source=$null;$target=$null
        if (-not $Revisions.TryGetValue((Get-TfiDemandKey $d.Source),[ref]$source)) {continue}
        $hasTarget=$Revisions.TryGetValue((Get-TfiDemandKey $d.Target),[ref]$target)
        $state=if (-not $hasTarget) {'NoEvidence'}
        elseif ($source.Row.Fingerprint -cne $d.Source.Fingerprint -or $target.Row.Fingerprint -cne $d.Target.Fingerprint -or
            $source.Row.Kind -cin @('Cancelled','Deleted') -or $source.Row.Conflict -eq 1 -or $d.Proof -ceq 'Contradictory') {'Contradictory'}
        elseif ($target.Row.Role -cnotin @('Identified','Potential')) {'NoEvidence'}
        elseif ($d.Proof -ceq 'Contextual' -or ($d.Kind -ceq 'Completion' -and $source.At -lt $target.At)) {'Candidate'}
        else {'Proven'}
        $link=[pscustomobject]@{From=$source;To=$target;State=$state;Kind=$d.Kind}
        $links.Add($link)
        $origin=if ($source.Row.Channel -clike '*Agenda') {'Agenda|'+$source.Row.Scope+'|'+$source.Row.Item} else {$source.Item}
        if (-not $groups.ContainsKey($origin)) {$groups.Add($origin,[Collections.Generic.List[object]]::new())}
        $groups[$origin].Add($link)
    }
    foreach ($group in $groups.Values) {
        $targets=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $contradiction=$false
        foreach ($link in $group) {
            if ($link.State -ceq 'Contradictory') {$contradiction=$true}
            if ($link.State -cin @('Proven','Candidate')) {$null=$targets.Add($link.To.Item)}
        }
        foreach ($link in $group) {
            if ($link.State -cnotin @('Proven','Candidate')) {continue}
            if ($contradiction) {$link.State='Contradictory'}
            elseif ($targets.Count -gt 1) {$link.State='Multiple'}
        }
    }
    return ,$links
}
function Get-TfiDemandTopics($Items,$Revisions,$Marks,$Profile,$Outlook,$Zone) {
    $byRevision=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($mark in $Marks) {
        if ($mark.Topic -cnotin $Profile.TeamsTopics) {continue}
        $key=Get-TfiDemandKey $mark.Ref;$row=$null
        if (-not $Revisions.TryGetValue($key,[ref]$row) -or $row.Row.Fingerprint -cne $mark.Ref.Fingerprint -or
            $row.Row.TextStatus -cne 'Known') {continue}
        if (-not $byRevision.ContainsKey($key)) {$byRevision.Add($key,[Collections.Generic.List[string]]::new())}
        $byRevision[$key].Add($mark.Topic)
    }
    $groups=[ordered]@{}
    $aliases=[Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
    foreach ($item in $Items) {
        $r=$item.Head
        if ($r.Row.Channel -cne 'TeamsMessage' -or $r.Row.Kind -ceq 'Deleted') {continue}
        $topic='Unknown'
        if ($byRevision.ContainsKey($r.Key)) {
            $matches=$byRevision[$r.Key]
            $topic=if ($matches.Count -eq 1) {$matches[0]} else {'Ambiguous'}
        }
        $day=[TimeZoneInfo]::ConvertTimeFromUtc($r.At,$Zone).ToString('yyyy-MM-dd')
        $ordinal=$null
        if ($r.Row.GroupKey) {
            $source=$r.Row.Scope+'|'+$r.Row.Context+'|'+$r.Row.GroupKey
            if (-not $aliases.ContainsKey($source)) {$aliases.Add($source,$aliases.Count+1)}
            $ordinal=$aliases[$source]
        }
        $code='{0}|{1}|{2}|{3}|{4}' -f $day,$topic,$r.Row.Context,$r.Row.Partition,$ordinal
        if (-not $groups.Contains($code)) {
            $groups[$code]=[pscustomobject]@{Channel='TeamsMessage';Day=$day;Topic=$topic;Context=$r.Row.Context;Group=$ordinal;Partition=$r.Row.Partition;Count=0}
        }
        $groups[$code].Count++
    }
    $groups.Values | ForEach-Object {$_}
    if ($null -ne $Outlook -and $null -ne $Outlook.PSObject.Properties['Topics'] -and $Outlook.Topics.State -ceq 'Available') {
        foreach ($t in $Outlook.Topics.Rows) {
            [pscustomobject]@{Channel='OutlookEmail';Day=$t.Day;Topic=if ($t.State -ceq 'Candidate') {$t.Topic} else {$t.State}
                Context='Email';Group=$null;Partition=$t.Partition;Count=$t.Count}
        }
    }
}
function New-TfiDemandProjection($Snapshot,$Profile,$Evidence,$Calendar,$Outlook,[datetime]$AsOf,
    [ValidateRange(1,25000)][int]$RevisionLimit=6000) {
    if ($AsOf.Kind -ne [DateTimeKind]::Utc) {throw 'TFI_DEMAND_CLOCK'}
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $cut=[TimeZoneInfo]::ConvertTimeFromUtc($AsOf,$zone).Date.AddDays(1-$Profile.WindowDays)
    $result=[ordered]@{Schema='TFI.Demand.Projection/1.0';Method='demand-evidence-1.0';Zone='America/Sao_Paulo';AsOf=$AsOf.ToString('o')
        Profile=$Profile.Fingerprint;ProfileVersion=$Profile.Version;TeamsTopics=$Profile.TeamsTopics;WindowDays=$Profile.WindowDays;FollowUpHours=$Profile.FollowUpHours
        Period=$Profile.DefaultPeriod;ShowReview=$Profile.ShowReview;State='Available';Coverage=@();Entities=@();Topics=@();Relations=@()
        CalendarDays=@();InconclusiveMessages=0;ExcludedTimes=0;Review=@()}
    if ($Snapshot.Rows.Count -gt $RevisionLimit) {$result.State='Capacity';return [pscustomobject]$result}
    $revisions=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $items=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $orderedItems=[Collections.Generic.List[object]]::new()
    foreach ($row in $Snapshot.Rows) {
        if (-not $row.AtUtc) {$result.ExcludedTimes++;continue}
        $at=[datetimeoffset]::Parse($row.AtUtc,[Globalization.CultureInfo]::InvariantCulture).UtcDateTime
        if ($at -gt $AsOf) {$result.ExcludedTimes++;continue}
        $item='{0}|{1}|{2}' -f $row.Channel,$row.Scope,$row.Item
        $key=$item+'|'+$row.Revision
        $r=[pscustomobject]@{Row=$row;At=$at;Item=$item;Key=$key}
        $revisions.Add($key,$r)
        if (-not $items.ContainsKey($item)) {
            $record=[pscustomobject]@{Key=$item;First=$null;Head=$r;History=[Collections.Generic.List[object]]::new()}
            $items.Add($item,$record);$orderedItems.Add($record)
        }
        $entry=$items[$item];$entry.History.Add($r)
        if ($row.Revision -gt $entry.Head.Row.Revision) {$entry.Head=$r}
        if ($row.Role -cin @('Identified','Potential') -and ($null -eq $entry.First -or $row.Revision -lt $entry.First.Row.Revision)) {$entry.First=$r}
    }
    $population=@{};$inconclusive=@{}
    foreach ($entry in $orderedItems) {
        $head=$entry.Head.Row
        if ($head.Kind -ceq 'Deleted') {continue}
        $population[$head.Channel]=1+[int]$population[$head.Channel]
        if ($head.Role -ceq 'Inconclusive') {$inconclusive[$head.Channel]=1+[int]$inconclusive[$head.Channel]}
    }
    $result.Coverage=@(foreach ($channel in @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')) {
        $c=@($Snapshot.Coverage | Where-Object Channel -CEQ $channel)
        $state=if ($c.Count) {$c[0]} else {@{Availability='Unavailable';Coverage='Unknown';Frontier=$null;Observations=$null}}
        $unknown=[int]$inconclusive[$channel]
        $result.InconclusiveMessages+=$unknown
        [pscustomobject]@{Channel=$channel;Availability=$state.Availability;Coverage=$state.Coverage;Frontier=$state.Frontier;Observations=$state.Observations
            Messages=if ($channel -cnotlike '*Agenda' -and $c.Count) {[int]$population[$channel]} else {$null}
            Inconclusive=if ($channel -cnotlike '*Agenda' -and $c.Count) {$unknown} else {$null}}
    })
    $result.Topics=@(Get-TfiDemandTopics $orderedItems $revisions $Evidence.Topics $Profile $Outlook $zone)
    $links=Get-TfiDemandLinks $Evidence.Links $revisions
    # A identidade só usa relação direta de solicitação a solicitação. Interrompe cadeias e ciclos.
    $merge=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $identities=@($links | Where-Object {$_.Kind -ceq 'SameWork' -and $_.State -ceq 'Proven'})
    foreach ($l in $identities) {
        if ($l.From.Row.Role -cin @('Identified','Potential') -and $l.From.Item -cne $l.To.Item) {$merge[$l.From.Item]=$l.To.Item}
        else {$l.State='NoEvidence'}
    }
    $chain=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in $merge.Keys) {
        if ($merge.ContainsKey($merge[$item])) {$null=$chain.Add($item);$null=$chain.Add($merge[$item])}
    }
    foreach ($l in $identities) {
        if ($chain.Contains($l.From.Item)) {$l.State='Multiple';$null=$merge.Remove($l.From.Item)}
    }
    $entities=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $orderedEntities=[Collections.Generic.List[object]]::new()
    foreach ($entry in $orderedItems) {
        if ($null -eq $entry.First) {continue}
        $root=$entry.Key
        if ($merge.ContainsKey($root)) {$root=$merge[$root]}
        if (-not $entities.ContainsKey($root)) {
            $entity=[pscustomobject]@{Id=('D-{0:D4}' -f ($entities.Count+1));Root=$items[$root];Entries=[Collections.Generic.List[object]]::new()
                Links=[Collections.Generic.List[object]]::new();Replies=[Collections.Generic.List[object]]::new()}
            $entities.Add($root,$entity);$orderedEntities.Add($entity)
        }
        $entities[$root].Entries.Add($entry)
    }
    foreach ($l in $links) {
        if ($null -eq $l.To) {continue}
        $root=$l.To.Item
        if ($merge.ContainsKey($root)) {$root=$merge[$root]}
        if ($entities.ContainsKey($root)) {$entities[$root].Links.Add($l)}
    }
    foreach ($entry in $orderedItems) {
        $r=$entry.Head
        if (-not $r.Row.Parent -or $r.Row.Kind -ceq 'Deleted' -or $r.Row.ResponseSeconds -le 0) {continue}
        $key='OutlookEmail|{0}|{1}|{2}' -f $r.Row.Scope,$r.Row.Parent,$r.Row.ParentRevision
        $p=$null
        if (-not $revisions.TryGetValue($key,[ref]$p) -or $p.Row.Role -cnotin @('Potential','Identified') -or $r.At -le $p.At) {continue}
        $root=$p.Item
        if ($merge.ContainsKey($root)) {$root=$merge[$root]}
        $entities[$root].Replies.Add($r)
    }
    $result.Entities=@(foreach ($e in $orderedEntities) {
        $head=$e.Root.Head.Row;$first=$e.Root.First.At;$last=$first
        $history=[Collections.Generic.List[object]]::new()
        $primaryChannel=$head.Channel
        $secondaryChannel=$null
        $changed=$false
        foreach ($member in $e.Entries) {
            $changed=$changed -or $member.History.Count -gt 1
            if ($member.Head.Row.Channel -cne $primaryChannel) {$secondaryChannel=$member.Head.Row.Channel}
            if ($member.First.At -lt $first) {$first=$member.First.At}
            foreach ($r in $member.History) {
                if ($r.At -gt $last) {$last=$r.At}
                $history.Add([pscustomobject]@{Channel=$r.Row.Channel;Revision=$r.Row.Revision;Kind=$r.Row.Kind;At=$r.At.ToString('o');Role=$r.Row.Role})
            }
        }
        $response=@(foreach ($r in $e.Replies) {
            $history.Add([pscustomobject]@{Channel=$r.Row.Channel;Revision=$r.Row.Revision;Kind='Response';At=$r.At.ToString('o');Role='Proven'})
            if ($r.At -gt $last) {$last=$r.At}
            [long]$r.Row.ResponseSeconds
        })
        $complete=$false;$completionDisputed=$false;$recurs=$false;$review=$false
        $calendarKeys=$null
        foreach ($l in $e.Links) {
            if ($l.State -cne 'Proven') {
                $review=$true
                if ($l.Kind -ceq 'Completion') {$completionDisputed=$true}
                continue
            }
            if ($l.From.At -gt $last) {$last=$l.From.At}
            if ($l.From.Row.Channel -clike '*Agenda') {
                if ($null -eq $calendarKeys) {$calendarKeys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)}
                $null=$calendarKeys.Add($l.From.Row.Scope+'|'+$l.From.Row.Item)
            }
            if ($l.Kind -ceq 'Completion' -and $items[$l.From.Item].Head.Key -ceq $l.From.Key) {$complete=$true}
            if ($l.Kind -ceq 'Recurrence' -and $l.From.Row.Role -cin @('Identified','Potential') -and
                $l.From.Item -cne $e.Root.Key -and (-not $merge.ContainsKey($l.From.Item) -or $merge[$l.From.Item] -cne $e.Root.Key)) {$recurs=$true}
        }
        $lastLocal=[TimeZoneInfo]::ConvertTimeFromUtc($last,$zone)
        if ($lastLocal -lt $cut) {continue}
        $inactive=$head.Kind -ceq 'Deleted' -or $head.Role -cnotin @('Identified','Potential')
        $complete=$complete -and -not ($inactive -or $completionDisputed)
        $deadline=if ($head.Deadline) {Get-TfiDemandDeadlineUtc $head $zone}
        $elapsed=$null -ne $deadline -and $deadline -le $AsOf
        $phase=if ($inactive -or $review) {'Inconclusive'} elseif ($complete) {'CompletedEvidence'} else {$head.Role}
        $channels=if ($secondaryChannel) {@($primaryChannel,$secondaryChannel | Sort-Object)} else {$primaryChannel}
        [pscustomobject]@{Id=$e.Id;Phase=$phase;Channels=@($channels);Priority=$head.Priority
            Day=[TimeZoneInfo]::ConvertTimeFromUtc($first,$zone).ToString('yyyy-MM-dd');LastDay=$lastLocal.ToString('yyyy-MM-dd')
            Opened=$first.ToString('o');Last=$last.ToString('o')
            AgeSeconds=[long]($AsOf-$first).TotalSeconds;SinceLastSeconds=[long]($AsOf-$last).TotalSeconds
            FollowUp=(-not $complete -and -not $inactive -and ($elapsed -or ($AsOf-$last).TotalHours -ge $Profile.FollowUpHours))
            Response=$response.Count -gt 0;ResponseSeconds=$response;Changed=$changed;Deadline=$head.Deadline;Precision=$head.Precision;DeadlineElapsed=$elapsed
            Completion=$complete;Recurring=$recurs;Review=$review -or $inactive;LinkedOccurrences=if ($null -ne $calendarKeys) {$calendarKeys.Count} else {0};History=$history.ToArray()
            Evidence=@(foreach ($l in $e.Links) {
                [pscustomobject]@{Channel=$l.From.Row.Channel;Kind=$l.Kind;State=$l.State;Revision=$l.From.Row.Revision;At=$l.From.At.ToString('o')}
            })}
    })
    $result.Relations=@(foreach ($g in ($links | Group-Object State)) {[pscustomobject]@{State=$g.Name;Count=$g.Count}})
    $result.Review=@(foreach ($l in $links) {
        if ($l.State -cne 'Proven') {
            [pscustomobject]@{Channel=$l.From.Row.Channel;Kind=$l.Kind;State=$l.State;Revision=$l.From.Row.Revision;At=$l.From.At.ToString('o')}
        }
    })
    if ($null -ne $Calendar) {
        $result.CalendarDays=@(foreach ($d in $Calendar.Days) {
            [pscustomobject]@{Day=$d.Day;Coverage=$d.Coverage;Occupied=$d.OccupiedMinutes;Percent=$d.OccupancyPercent}
        })
    }
    if ($Snapshot.Coverage.Count -eq 0) {$result.State='Unavailable'}
    [pscustomobject]$result
}
