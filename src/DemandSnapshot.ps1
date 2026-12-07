function Read-TfiDemandSnapshot($Store,$Settings,[ValidateRange(1,25000)][int]$RevisionLimit=6000) {
    if ($Store.Closed -or $Settings.Schema -cne 'TFI.Multichannel/1.4') {throw 'TFI_DEMAND_SCOPE'}
    $teams=if ($Settings.TeamsEnabled) {$Settings.TeamsSettings.Sources[0].InstanceId} else {''}
    $mail=if ($Settings.Outlook.Enabled) {$Settings.Outlook.InstanceId} else {''}
    $sources=@()
    if ($Settings.Calendar.Enabled) {$sources=@($Settings.Calendar.Sources | Where-Object Enabled | ForEach-Object Id)}
    $evidenceSql=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'DemandSnapshot.sql'),[Text.UTF8Encoding]::new($false,$true))
    & (Get-Module TFI.Persistence) {
        param($s,$query,$p)
        $db=$s.Connection;$tx=Begin-TfiDbTransaction $db $false
        try {
            if ((Invoke-TfiSql $db 'PRAGMA user_version' @{} Scalar $tx) -ne 6) {throw 'TFI_DEMAND_SCOPE'}
            $rows=Invoke-TfiSql $db $query $p Rows $tx
            $coverage=Invoke-TfiSql $db @'
SELECT 'TeamsMessage' AS Channel, availability AS Availability, confirmed AS Frontier, confirmed AS Observations,
       CASE WHEN projected<>confirmed THEN 'ProjectionPending' ELSE coverage END AS Coverage
FROM channel_instance WHERE instance=@teams
UNION ALL
SELECT 'OutlookEmail', availability, position, confirmed, 'Unknown' FROM outlook_instance WHERE instance=@mail
UNION ALL
SELECT 'TeamsAgenda', CASE WHEN min(availability='Available')=1 THEN 'Available' ELSE 'Unavailable' END, NULL,
       (SELECT count(*) FROM cal_observation WHERE source IN (@shared,@independent) AND surface='TeamsAgenda'), 'SeeCalendar'
FROM cal_source WHERE source IN (@shared,@independent) HAVING count(*)>0
UNION ALL
SELECT 'OutlookAgenda', availability, NULL,
       (SELECT count(*) FROM cal_observation WHERE source=@shared AND surface='OutlookAgenda'), 'SeeCalendar' FROM cal_source WHERE source=@shared
'@ $p Rows $tx
            $tx.Commit()
            [pscustomobject]@{Rows=$rows;Coverage=$coverage}
        } finally {$tx.Dispose()}
    } $Store $evidenceSql @{teams=[string]$teams;mail=[string]$mail;limit=1+$RevisionLimit
        shared=$(if ('cal-shared' -cin $sources) {'cal-shared'} else {''})
        independent=$(if ('cal-independent' -cin $sources) {'cal-independent'} else {''})}
}
