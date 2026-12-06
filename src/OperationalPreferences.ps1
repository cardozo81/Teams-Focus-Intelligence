. (Join-Path $PSScriptRoot 'FollowupSynthetic.ps1')

function ConvertTo-TfiOperationalPreferences($Value,[string]$Revision) {
    Assert-TfiSupervisorShape $Value @('Channels','Groups','Priorities','QuietHours')
    Assert-TfiSupervisorShape $Value.Channels @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')
    foreach ($channel in $Value.Channels.PSObject.Properties) {
        if ($channel.Value -isnot [string] -or $channel.Value -cnotin @('Observe','Prioritize','Mute')) {throw 'TFI_OP_PREFERENCES'}
    }
    $quiet=$Value.QuietHours
    if ($null -ne $quiet) {
        Assert-TfiSupervisorShape $quiet @('StartMinute','EndMinute')
        Assert-TfiSupervisorInt $quiet.StartMinute 0 1439
        Assert-TfiSupervisorInt $quiet.EndMinute 0 1439
        if ($quiet.StartMinute -eq $quiet.EndMinute) {throw 'TFI_OP_QUIET_HOURS'}
    }
    $policy=ConvertTo-TfiFollowupPolicy ([pscustomobject]@{
        Schema='TFI.Followup/1.0';Version=$Revision;Channel='Teams';Instance='demo-01';Groups=$Value.Groups
        Sound=[pscustomobject]@{Enabled=$false;FocusState='Unknown';Quiet=$false;StartMinute=0;EndMinute=1440
            MinIntervalSeconds=15;Priorities=$Value.Priorities;Reasons=@()}
    })
    [pscustomobject]@{Value=$Value;Followup=$policy}
}

function Get-TfiOperationalSimulation($Store,$Preferences,$Health,[datetime]$AtUtc) {
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $local=[TimeZoneInfo]::ConvertTimeFromUtc($AtUtc,$zone)
    $minute=$local.Hour*60+$local.Minute
    $quiet=$Preferences.Value.QuietHours
    $silent=$false
    if ($null -ne $quiet) {
        $silent=if ($quiet.StartMinute -lt $quiet.EndMinute) {$minute -ge $quiet.StartMinute -and $minute -lt $quiet.EndMinute}
            else {$minute -ge $quiet.StartMinute -or $minute -lt $quiet.EndMinute}
    }
    $groups=Get-TfiFollowupPresentation $Preferences.Followup $AtUtc
    $muted=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($group in $groups.Groups) {
        if ($group.Preference -ceq 'DoNotFollow') {$null=$muted.Add($group.Group)}
    }
    $signals=& (Get-Module TFI.Persistence) {
        param($s)
        Invoke-TfiSql $s.Connection @'
WITH mail AS (
  SELECT r.*, max(revision) OVER (PARTITION BY instance,message) head FROM outlook_revision r
), calendar AS (
  SELECT r.*, max(revision) OVER (PARTITION BY calendar_key,occurrence) head FROM cal_revision r
), agenda AS (
  SELECT DISTINCT o.surface,r.calendar_key,r.occurrence FROM calendar r
  JOIN cal_observation o USING(calendar_key,occurrence,revision)
  WHERE r.revision=r.head AND r.attention='Review' AND o.surface IN ('TeamsAgenda','OutlookAgenda')
    AND o.disposition IN ('Accepted','Correction','Duplicate','Replay')
)
SELECT 'TeamsMessage' channel,g.group_id,d.priority,count(*) signals
FROM simulated_alert a JOIN derived d USING(instance,event,revision)
JOIN logical_event g ON g.instance=a.instance AND g.event=a.event AND g.head=a.revision
JOIN revision r USING(instance,event,revision)
WHERE r.kind<>'Deleted' GROUP BY g.group_id,d.priority
UNION ALL
SELECT 'OutlookEmail',NULL,priority,count(*) FROM mail WHERE revision=head AND attention='Alert' AND kind<>'Deleted' GROUP BY priority
UNION ALL
SELECT surface,NULL,'P2',count(*) FROM agenda GROUP BY surface
'@ @{} Rows
    } $Store
    $byChannel=@{TeamsMessage=@('TeamsMessage');OutlookEmail=@('OutlookEmail')
        TeamsAgenda=@('cal-shared','cal-independent');OutlookAgenda=@('cal-shared')}
    $result=@(foreach ($channel in @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')) {
        $mode=$Preferences.Value.Channels.$channel
        $frontiers=@($Health.Sources | Where-Object {$_.Source -cin $byChannel[$channel] -and $_.State -cne 'Disabled'})
        $total=$null;$eligible=$null
        if (@($frontiers | Where-Object {$_.Processed -gt 0}).Count -gt 0) {
            $total=0L;$eligible=0L
            foreach ($row in $signals) {
                if ($row.channel -cne $channel) {continue}
                $total+=$row.signals
                if ($mode -ceq 'Prioritize' -and -not $silent -and $row.priority -cin $Preferences.Value.Priorities -and -not $muted.Contains([string]$row.group_id)) {
                    $eligible+=$row.signals
                }
            }
        }
        [pscustomobject]@{Channel=$channel;Mode=$mode;Signals=$total;Eligible=$eligible}
    })
    [pscustomobject]@{LocalTime=$local.ToString('dd/MM/yyyy HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)
        Quiet=$silent;Priorities=$Preferences.Value.Priorities;Groups=$groups;Channels=$result}
}
