# Expansão sintética de planejamento, sem efeitos no estoque observado.
function Expand-TfiCalendarPlans($Catalog,[datetime]$Left,[datetime]$Right,$Zone,[string[]]$Observed=@()) {
    Assert-TfiOutlookFields $Catalog @('Schema','Rules')
    if ($Catalog.Schema -cne 'TFI.Calendar.Plans/1.0' -or $Catalog.Rules -isnot [array] -or $Catalog.Rules.Count -gt 16 -or
        ($Right-$Left).Days -notin 1..31) { throw 'TFI_CAL_PLAN_LIMIT' }
    $latest=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($rule in $Catalog.Rules) {
        Assert-TfiOutlookFields $rule @('Series','Version','Start','Time','Duration','Frequency','Interval','Weekdays','MonthDay','Ordinal','Count','Until','Category','Exceptions')
        Assert-TfiCalId $rule.Series
        $start=Get-TfiCalDay $rule.Start
        $null=Get-TfiCalMinute $rule.Time
        foreach ($field in @('Version','Duration','Interval')) { if ($rule.$field -isnot [int]) { throw 'TFI_CAL_PLAN_RULE' } }
        if ($rule.Version -lt 1 -or -not $seen.Add($rule.Series+'|'+$rule.Version) -or $rule.Duration -notin 1..1440 -or
            $rule.Interval -notin 1..31 -or $rule.Frequency -cnotin @('Daily','Weekly','MonthDay','MonthOrdinal') -or
            $rule.Category -cnotin @('Routine','Project','Focus') -or $rule.Weekdays -isnot [array] -or $rule.Weekdays.Count -gt 7 -or
            @($rule.Weekdays | Sort-Object -Unique).Count -ne $rule.Weekdays.Count -or
            $rule.Exceptions -isnot [array] -or $rule.Exceptions.Count -gt 32) { throw 'TFI_CAL_PLAN_RULE' }
        foreach ($day in $rule.Weekdays) { if ($day -isnot [int] -or $day -notin 0..6) { throw 'TFI_CAL_PLAN_RULE' } }
        switch -CaseSensitive ($rule.Frequency) {
            'Daily' { if ($rule.Weekdays.Count -ne 0 -or $null -ne $rule.MonthDay -or $null -ne $rule.Ordinal) { throw 'TFI_CAL_PLAN_RULE' } }
            'Weekly' { if ($rule.Weekdays.Count -eq 0 -or $null -ne $rule.MonthDay -or $null -ne $rule.Ordinal) { throw 'TFI_CAL_PLAN_RULE' } }
            'MonthDay' { if ($rule.MonthDay -isnot [int] -or $rule.MonthDay -notin (@(-1)+@(1..31)) -or $rule.Weekdays.Count -ne 0 -or $null -ne $rule.Ordinal) { throw 'TFI_CAL_PLAN_RULE' } }
            'MonthOrdinal' { if ($rule.Ordinal -isnot [int] -or $rule.Ordinal -notin @(-1,1,2,3,4,5) -or $rule.Weekdays.Count -ne 1 -or $null -ne $rule.MonthDay) { throw 'TFI_CAL_PLAN_RULE' } }
        }
        if ($null -ne $rule.Count -and ($rule.Count -isnot [int] -or $rule.Count -notin 1..2048)) { throw 'TFI_CAL_PLAN_RULE' }
        if ($null -ne $rule.Until -and (Get-TfiCalDay $rule.Until) -lt $start) { throw 'TFI_CAL_PLAN_RULE' }
        if (-not $latest.ContainsKey($rule.Series) -or $latest[$rule.Series].Version -lt $rule.Version) { $latest[$rule.Series]=$rule }
    }
    $seriesNumber=0
    $skipped=0
    $emitted=0
    $leftUtc=Get-TfiCalLocalBoundary $Left 0 $Zone
    $planned=@(foreach ($key in ($latest.Keys | Sort-Object)) {
        $rule=$latest[$key]
        $seriesNumber++
        $start=Get-TfiCalDay $rule.Start
        $minute=Get-TfiCalMinute $rule.Time
        $until=if ($null -eq $rule.Until) {[datetime]::MaxValue} else {Get-TfiCalDay $rule.Until}
        $monday=$start.AddDays(-(([int]$start.DayOfWeek+6)%7))
        $exceptions=@{};$matched=@{}
        $limit=$Right
        foreach ($exception in $rule.Exceptions) {
            Assert-TfiOutlookFields $exception @('Anchor','Action','Date','Time','ObservedKey')
            $anchor=Get-TfiCalDay $exception.Anchor
            if ($anchor -lt $start -or $exceptions.ContainsKey($exception.Anchor) -or
                $exception.Action -cnotin @('Cancel','Move','Observed')) { throw 'TFI_CAL_PLAN_EXCEPTION' }
            if ($exception.Action -ceq 'Move') {
                $null=Get-TfiCalDay $exception.Date
                $null=Get-TfiCalMinute $exception.Time
            } elseif ($null -ne $exception.Date -or $null -ne $exception.Time) { throw 'TFI_CAL_PLAN_EXCEPTION' }
            if ($exception.Action -ceq 'Observed') {
                if ($exception.ObservedKey -isnot [string] -or $exception.ObservedKey -cnotin $Observed) { throw 'TFI_CAL_PLAN_EXCEPTION' }
            } elseif ($null -ne $exception.ObservedKey) { throw 'TFI_CAL_PLAN_EXCEPTION' }
            $exceptions[$exception.Anchor]=$exception
            if ($anchor -ge $limit) { $limit=$anchor.AddDays(1) }
        }
        $count=0
        for ($d=$start;$d -lt $limit -and $d -le $until;$d=$d.AddDays(1)) {
            if (($d-$start).Days -gt 3660) { throw 'TFI_CAL_PLAN_LIMIT' }
            $dayOfWeek=[int]$d.DayOfWeek
            $months=12*($d.Year-$start.Year)+$d.Month-$start.Month
            $last=[datetime]::DaysInMonth($d.Year,$d.Month)
            $include=switch -CaseSensitive ($rule.Frequency) {
                'Daily' { ($d-$start).Days%$rule.Interval -eq 0 }
                'Weekly' { $dayOfWeek -in $rule.Weekdays -and [math]::Floor(($d-$monday).Days/7)%$rule.Interval -eq 0 }
                'MonthDay' { $months%$rule.Interval -eq 0 -and $d.Day -eq $(if ($rule.MonthDay -eq -1) {$last} else {$rule.MonthDay}) }
                'MonthOrdinal' {
                    $months%$rule.Interval -eq 0 -and $dayOfWeek -in $rule.Weekdays -and
                    $(if ($rule.Ordinal -eq -1) {$d.Day+7 -gt $last} else {[math]::Ceiling($d.Day/7) -eq $rule.Ordinal})
                }
            }
            if (-not $include) { continue }
            $count++
            if ($null -ne $rule.Count -and $count -gt $rule.Count) { break }
            $anchor=$d.ToString('yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)
            $target=$d;$clock=$minute;$exception=$exceptions[$anchor]
            if ($null -ne $exception) {
                $matched[$anchor]=$true
                if ($exception.Action -cin @('Cancel','Observed')) { continue }
                $target=Get-TfiCalDay $exception.Date
                $clock=Get-TfiCalMinute $exception.Time
            }
            if ($target.AddDays(2) -le $Left -or $target -ge $Right) { continue }
            try {
                $a=Get-TfiCalLocalBoundary $target $clock $Zone
                $b=Get-TfiCalLocalBoundary $target ($clock+$rule.Duration) $Zone
            } catch {
                if ($_.Exception.Message -ne 'TFI_CAL_DST_BOUNDARY') { throw }
                $skipped++
                continue
            }
            if ($b -gt $a -and $b -gt $leftUtc) {
                if ((++$emitted) -gt 512) { throw 'TFI_CAL_PLAN_LIMIT' }
                [pscustomobject]@{Start=([DateTimeOffset]$a).ToUnixTimeSeconds();End=([DateTimeOffset]$b).ToUnixTimeSeconds()
                    Series=$seriesNumber;Version=$rule.Version;Exception=($null -ne $exception);Category=$rule.Category
                    AllDay=($clock -eq 0 -and $rule.Duration -eq 1440)}
            }
        }
        if ($exceptions.Count -ne $matched.Count) { throw 'TFI_CAL_PLAN_EXCEPTION' }
    })
    [pscustomobject]@{Events=$planned;Unresolved=$skipped}
}

function Get-TfiCalendarPlanProjection([datetime]$Start,[datetime]$End,$Zone) {
    $file=Join-Path $PSScriptRoot '../synthetic-data/calendar/plans.v1.json'
    $encoding=[Text.UTF8Encoding]::new($false,$true)
    $catalog=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file,$encoding))
    Expand-TfiCalendarPlans $catalog $Start $End $Zone
}
