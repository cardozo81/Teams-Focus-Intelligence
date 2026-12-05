Set-StrictMode -Version Latest

function Assert-TfiInsightKey($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[A-Za-z0-9_.:-]{1,160}\z') { throw 'TFI_INSIGHTS_CONTRACT' }
    $Value
}

function ConvertTo-TfiInsightUtc($Value) {
    if ($null -eq $Value) { return $null }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?Z\z') { throw 'TFI_INSIGHTS_CONTRACT' }
    [datetimeoffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture).UtcDateTime
}

function Get-TfiInsightSignature($Page,[string]$Instance) {
    if ($Page.Instance -cne $Instance -or $Page.DatabaseId -cnotmatch '\A[0-9a-f]{32}\z' -or
        $Page.Generation -lt 0 -or $Page.Analytical -lt 0 -or $Page.Critical -lt $Page.Analytical -or
        $Page.Backlog -ne ($Page.Critical-$Page.Analytical)) { throw 'TFI_INSIGHTS_CONTRACT' }
    @($Page.DatabaseId,$Page.Instance,$Page.Generation,$Page.Critical,$Page.Analytical) -join '|'
}

function Read-TfiInsightPages($Read,[string]$Instance,[int]$Size,[bool]$Detail,[string]$Expected='') {
    $rows=[Collections.Generic.List[object]]::new()
    $tokens=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $first=$null
    $token=$null
    for ($i=0;$i -lt 256;$i++) {
        $page=& $Read @{Instance=$Instance;PageSize=$Size;Detail=$Detail;SnapshotSummary=(-not $Detail -and $i -eq 0);PageToken=$token}
        $signature=Get-TfiInsightSignature $page $Instance
        if ($i -eq 0) {
            $first=$page
            if (-not $Expected) { $Expected=$signature }
        }
        if ($signature -cne $Expected) { throw 'TFI_DB_QUERY_STALE_PAGE' }
        foreach ($row in $page.Rows) { $rows.Add($row) }
        $token=$page.NextPage
        if ($null -eq $token) { return [pscustomobject]@{First=$first;Signature=$signature;Rows=$rows.ToArray()} }
        if (-not $tokens.Add((ConvertTo-Json -InputObject $token -Compress -Depth 6))) { throw 'TFI_INSIGHTS_PAGE_CYCLE' }
    }
    throw 'TFI_INSIGHTS_PAGE_LIMIT'
}

function ConvertTo-TfiInsightRows($Rows,$Definitions,$Zone,[bool]$Detail) {
    foreach ($r in $Rows) {
        if (-not $Definitions.ContainsKey($r.metric) -or $r.value_status -cnotin @('Observed','Unknown','Unavailable','NotApplicable') -or
            $r.completeness -cnotin @('Partial','Unavailable','Unknown')) { throw 'TFI_INSIGHTS_CONTRACT' }
        $def=$Definitions[$r.metric]
        if ($def.Version -cne $r.metric_version -or $def.Unit -cne $r.unit -or $def.Scope -cne $r.scope -or
            $def.TimeBasis -cne $r.time_basis) { throw 'TFI_INSIGHTS_CONTRACT' }
        $start=ConvertTo-TfiInsightUtc $r.first_utc
        $end=ConvertTo-TfiInsightUtc $r.last_utc
        if ($start -ge $end -or $r.population -ne ($r.observed+$r.unknown+$r.unavailable)) { throw 'TFI_INSIGHTS_CONTRACT' }
        if ($r.value_status -ceq 'Observed') {
            if ($null -eq $r.metric_value -or $null -eq $r.metric_numerator -or
                ($r.unit -ceq 'Ratio' -and $r.metric_denominator -le 0)) { throw 'TFI_INSIGHTS_CONTRACT' }
        } elseif ($null -ne $r.metric_value -or $null -ne $r.metric_numerator -or $null -ne $r.metric_denominator) {
            throw 'TFI_INSIGHTS_CONTRACT'
        }
        $category=$null; $priority=$null; $group=$null; $method=$null
        if ($Detail) {
            if ($null -ne $r.category) { $category=Assert-TfiInsightKey $r.category }
            if ($null -ne $r.priority) { $priority=Assert-TfiInsightKey $r.priority }
            if ($null -ne $r.group_id) { $group=Assert-TfiInsightKey $r.group_id }
            if ($null -ne $r.metric_method) { $method=Assert-TfiInsightKey $r.metric_method }
        }
        $zoneId=[TimeZoneInfo]::FindSystemTimeZoneById([string]$r.zone).Id
        [pscustomobject]@{
            Metric=$def.Id;MetricVersion=$def.Version;Scope=$def.Scope;Unit=$def.Unit;Basis=$def.TimeBasis
            StartUtc=$r.first_utc;EndUtc=$r.last_utc;Day=[TimeZoneInfo]::ConvertTimeFromUtc($start,$Zone).ToString('yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)
            Zone=$zoneId;Configuration=(Assert-TfiInsightKey $r.configuration);Policy=(Assert-TfiInsightKey $r.policy)
            Profile=(Assert-TfiInsightKey $r.profile);Catalog=(Assert-TfiInsightKey $r.catalog)
            Status=$r.value_status;Completeness=$r.completeness;Value=$r.metric_value;Numerator=$r.metric_numerator;Denominator=$r.metric_denominator
            Population=$r.population;Observed=$r.observed;Unknown=$r.unknown;Unavailable=$r.unavailable;Revision=$r.revision
            RulesOnly=$r.rules_only;Inconclusive=$r.inconclusive;Category=$category;Priority=$priority;Group=$group;Method=$method
        }
    }
}

function Measure-TfiInsightMetric {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Rows)
    if ($Rows.Count -eq 0) { return [pscustomobject]@{State='Unavailable';Value=$null;Numerator=$null;Denominator=$null} }
    $first=$Rows[0]
    foreach ($r in $Rows) {
        foreach ($field in @('Metric','MetricVersion','Scope','Unit','Basis','Zone','Configuration','Policy','Profile','Catalog')) {
            if ($r.$field -cne $first.$field) { return [pscustomobject]@{State='Incompatible';Value=$null;Numerator=$null;Denominator=$null} }
        }
    }
    foreach ($state in @('Unknown','Unavailable')) {
        if ($state -cin $Rows.Status) { return [pscustomobject]@{State=$state;Value=$null;Numerator=$null;Denominator=$null} }
    }
    $num=0L; $den=0L
    foreach ($r in $Rows) {
        $num+=[long]$r.Numerator
        $den+=[long]$r.Denominator
    }
    if ($first.Unit -ceq 'Ratio') {
        if ($den -eq 0) { return [pscustomobject]@{State='NotApplicable';Value=$null;Numerator=$null;Denominator=$null} }
        return [pscustomobject]@{State='Observed';Value=([double]$num/$den);Numerator=$num;Denominator=$den}
    }
    [pscustomobject]@{State='Observed';Value=$num;Numerator=$num;Denominator=$null}
}

function Get-TfiInsightsSnapshot {
    [CmdletBinding()]
    param([Parameter(Mandatory)][scriptblock]$ReadPage,[Parameter(Mandatory)][scriptblock]$ReadDiagnostics,
        [Parameter(Mandatory)]$Catalog,[Parameter(Mandatory)][string]$Instance,
        [ValidateRange(1,500)][int]$PageSize=250,[ValidateRange(1,4)][int]$Attempts=3)
    $ErrorActionPreference='Stop'
    $null=Assert-TfiInsightKey $Instance
    $definitions=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($def in $Catalog.Definitions) { $definitions.Add($def.Id,$def) }
    $describe=@(foreach ($def in $Catalog.Definitions) {
        [pscustomobject]@{Metric=$def.Id;Version=$def.Version;Unit=$def.Unit;Scope=$def.Scope;Method=$def.Aggregation
            Label=$def.Description;Population=$def.Population;Basis=$def.TimeBasis}
    })
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    for ($try=1;$try -le $Attempts;$try++) {
        try {
            $series=Read-TfiInsightPages $ReadPage $Instance $PageSize $false
            $detail=Read-TfiInsightPages $ReadPage $Instance $PageSize $true $series.Signature
            $diagnostics=& $ReadDiagnostics
            $last=& $ReadPage @{Instance=$Instance;PageSize=1}
            if ((Get-TfiInsightSignature $last $Instance) -cne $series.Signature) { throw 'TFI_DB_QUERY_STALE_PAGE' }
        } catch {
            if ($_.Exception.GetBaseException().Message -ceq 'TFI_DB_QUERY_STALE_PAGE') { continue }
            throw
        }
        $p=$series.First
        if ($null -eq $p.Summary -or $p.Summary.Observations -ne $p.Analytical -or
            $p.SourceAvailability -cnotin @('Unknown','Unavailable','Available') -or
            $p.SourceCoverage -cnotin @('Known','Unknown','Partial','Unavailable') -or $p.CoverageStatus -cne 'Unknown' -or
            $p.AiStatus -cne 'Disabled' -or $p.AiQualityStatus -cne 'NotEvaluated') { throw 'TFI_INSIGHTS_CONTRACT' }
        $times=[ordered]@{}
        foreach ($field in @('LastKnownOccurredUtc','LastObservedUtc','LastProcessedUtc','LastTransitionUtc')) {
            $null=ConvertTo-TfiInsightUtc $p.Summary.$field
            $times[$field]=$p.Summary.$field
        }
        $classificationVersions=@()
        if ($null -ne $p.PSObject.Properties['ClassificationVersions']) {
            $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $classificationVersions=@(foreach ($v in $p.ClassificationVersions) {
                $key=Assert-TfiInsightKey $v.Configuration
                if (-not $seen.Add($key) -or $v.ClassificationVersion -cnotin @('1.0','1.1','1.2','1.3')) { throw 'TFI_INSIGHTS_CONTRACT' }
                [pscustomobject]@{Configuration=$key;ClassificationVersion=$v.ClassificationVersion}
            })
        }
        return [pscustomobject]@{
            ClassificationVersions=$classificationVersions
            Schema='TFI.Insights/1.0';State=if ($p.Backlog -gt 0) {'Partial'} elseif ($p.Analytical -eq 0) {'Empty'} else {'Available'}
            SnapshotUtc=[datetime]::UtcNow.ToString('o',[Globalization.CultureInfo]::InvariantCulture);DisplayZone='America/Sao_Paulo'
            Origin=[pscustomobject]@{Channel=(Assert-TfiInsightKey $p.Channel);Mode='Synthetic';Instance=$Instance
                Adapter=(Assert-TfiInsightKey $p.Adapter);AdapterVersion=(Assert-TfiInsightKey $p.AdapterVersion)}
            Frontier=[pscustomobject]@{Generation=$p.Generation;Critical=$p.Critical;Analytical=$p.Analytical;Backlog=$p.Backlog;DelayMs=$p.DelayMs}
            Quality=[pscustomobject]@{Availability=$p.SourceAvailability;SourceCoverage=$p.SourceCoverage;Coverage=$p.CoverageStatus
                AcknowledgedGaps=$p.AcknowledgedGaps;Ai=$p.AiStatus;AiQuality=$p.AiQualityStatus;ComparisonAllowed=$false}
            Summary=[pscustomobject]@{Observations=$p.Summary.Observations;Deliveries=$p.Summary.Deliveries;Identities=$p.Summary.Identities
                Revisions=$p.Summary.Revisions;SimulatedIntents=$p.Summary.SimulatedIntents}
            Times=[pscustomobject]$times
            Diagnostics=[pscustomobject]@{Provider=(Assert-TfiInsightKey $diagnostics.Provider);Version=(Assert-TfiInsightKey $diagnostics.Version)
                Journal=(Assert-TfiInsightKey $diagnostics.Journal);Schema=$diagnostics.Schema;DatabaseBytes=$diagnostics.DatabaseBytes;WalBytes=$diagnostics.WalBytes
                AdmissionBlocked=$diagnostics.Capacity.AdmissionBlocked;RecoveryBlocked=$diagnostics.Capacity.RecoveryBlocked}
            CatalogVersion=(Assert-TfiInsightKey $Catalog.CatalogVersion);Catalog=$describe
            Rows=@(ConvertTo-TfiInsightRows $series.Rows $definitions $zone $false)
            Detail=@(ConvertTo-TfiInsightRows $detail.Rows $definitions $zone $true)
        }
    }
    [pscustomobject]@{Schema='TFI.Insights/1.0';State='Unavailable';Reason='SnapshotUnstable'}
}
Export-ModuleMember -Function Get-TfiInsightsSnapshot,Measure-TfiInsightMetric
