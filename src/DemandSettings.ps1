# Contrato separado dos bundles 1.0/1.1. Validação nativa, sem ativação implícita.
function ConvertTo-TfiDemandProfile($Value) {
    Assert-TfiOutlookFields $Value @('Schema','Version','WindowDays','FollowUpHours','DefaultPeriod','ShowReview','TeamsTopics')
    if ($Value.Schema -cne 'TFI.Demand.Profile/1.0' -or $Value.Version -isnot [string] -or
        $Value.Version -cnotmatch '\A[a-z0-9][a-z0-9.-]{0,47}\z' -or $Value.ShowReview -isnot [bool] -or
        $Value.DefaultPeriod -cnotin @('Day','Week','Month') -or $Value.TeamsTopics -isnot [array]) {throw 'TFI_DEMAND_PROFILE'}
    Assert-TfiSupervisorInt $Value.WindowDays 1 366
    Assert-TfiSupervisorInt $Value.FollowUpHours 1 8760
    $allowed=@('Reports','Documents','Deliveries','Data','Projects','Incidents','Finance','Coordination')
    $topics=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($topic in $Value.TeamsTopics) {
        if ($topic -isnot [string] -or $topic -cnotin $allowed -or -not $topics.Add($topic)) {throw 'TFI_DEMAND_TAXONOMY'}
    }
    $canonical=[ordered]@{Schema=$Value.Schema;Version=$Value.Version;WindowDays=[int]$Value.WindowDays
        FollowUpHours=[int]$Value.FollowUpHours;DefaultPeriod=$Value.DefaultPeriod;ShowReview=$Value.ShowReview
        TeamsTopics=@($topics | Sort-Object -CaseSensitive)}
    $canonical.Fingerprint=Get-TfiOutlookHash (ConvertTo-Json -InputObject $canonical -Compress)
    [pscustomobject]$canonical
}
function Get-TfiDemandKey($Row) {
    '{0}|{1}|{2}|{3}' -f $Row.Channel,$Row.Scope,$Row.Item,$Row.Revision
}
function Read-TfiDemandProfile([string]$Path,[string]$ExpectedFingerprint) {
    $file=Get-Item -LiteralPath $Path
    if ($file.PSIsContainer -or $file.Length -lt 2 -or $file.Length -gt 4096 -or
        ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_DEMAND_PROFILE_FILE'}
    $text=[IO.File]::ReadAllText($file.FullName,[Text.UTF8Encoding]::new($false,$true))
    $value=ConvertFrom-Json -InputObject $text
    $profile=ConvertTo-TfiDemandProfile $value
    if ($ExpectedFingerprint -and $profile.Fingerprint -cne $ExpectedFingerprint) {throw 'TFI_DEMAND_PROFILE_PIN'}
    [pscustomobject]@{Value=$value;Profile=$profile}
}
function ConvertTo-TfiDemandEvidence($Value) {
    Assert-TfiOutlookFields $Value @('Schema','Topics','Links')
    if ($Value.Schema -cne 'TFI.Demand.SyntheticEvidence/1.0' -or $Value.Topics -isnot [array] -or $Value.Topics.Count -gt 512 -or
        $Value.Links -isnot [array] -or $Value.Links.Count -gt 512) {throw 'TFI_DEMAND_EVIDENCE'}
    $refs=@($Value.Topics | ForEach-Object {$_.Ref})+@($Value.Links | ForEach-Object {$_.Source;$_.Target})
    foreach ($r in $refs) {
        Assert-TfiOutlookFields $r @('Channel','Scope','Item','Revision','Fingerprint')
        if ($r.Channel -cnotin @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda') -or
            $r.Scope -isnot [string] -or $r.Scope -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
            $r.Item -isnot [string] -or $r.Item -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
            $r.Fingerprint -isnot [string] -or $r.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z') {throw 'TFI_DEMAND_REFERENCE'}
        Assert-TfiSupervisorInt $r.Revision 1 2147483647
    }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($record in $Value.Topics) {
        Assert-TfiOutlookFields $record @('Ref','Topic')
        if ($record.Ref.Channel -cne 'TeamsMessage' -or $record.Topic -cnotin @('Reports','Documents','Deliveries','Data','Projects','Incidents','Finance','Coordination') -or
            -not $seen.Add((Get-TfiDemandKey $record.Ref)+'|'+$record.Topic)) {throw 'TFI_DEMAND_TOPIC_EVIDENCE'}
    }
    foreach ($link in $Value.Links) {
        Assert-TfiOutlookFields $link @('Source','Target','Kind','Proof')
        $from=Get-TfiDemandKey $link.Source;$to=Get-TfiDemandKey $link.Target
        if ($link.Target.Channel -cnotin @('TeamsMessage','OutlookEmail') -or $from -ceq $to -or
            $link.Kind -cnotin @('Association','SameWork','Completion','Recurrence') -or
            ($link.Kind -cne 'Association' -and $link.Source.Channel -cnotin @('TeamsMessage','OutlookEmail')) -or
            $link.Proof -cnotin @('Explicit','Contextual','Contradictory') -or
            -not $seen.Add($from+'|'+$to+'|'+$link.Kind+'|'+$link.Proof)) {throw 'TFI_DEMAND_LINK'}
    }
    $Value
}
