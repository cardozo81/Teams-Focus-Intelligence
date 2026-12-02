Set-StrictMode -Version Latest

# Estado candidato autocontido; nenhuma persistência ou efeito na importação.
function Test-TfiConShape($Value,[string[]]$Names) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $props=@($Value.PSObject.Properties)
    if ($props.Count -ne $Names.Count) { return $false }
    foreach ($p in $props) {
        if ($p.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $p.Name -cnotin $Names) { return $false }
    }
    return $true
}
function ConvertTo-TfiConJson($Value) { ConvertTo-Json -InputObject $Value -Depth 16 -Compress }
function ConvertFrom-TfiConJson([string]$Text) {
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        ConvertFrom-Json -InputObject $Text -DateKind String
    } else { ConvertFrom-Json -InputObject $Text }
}
function Get-TfiConHash([string]$Text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Text))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function ConvertTo-TfiConUtc($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,7})?Z\z') { throw 'UTC' }
    [datetimeoffset]::ParseExact($Value,[string[]]@("yyyy-MM-dd'T'HH:mm:ss'Z'","yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'"),[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}
function Get-TfiConKey($Row,[string[]]$Fields) {
    ConvertTo-TfiConJson @($Fields | ForEach-Object { $Row.$_ })
}
function New-TfiConError([string]$Code) {
    [pscustomobject]@{State='Error';NextStateJson=$null;Metrics=@();AcceptedCount=0;ReplayCount=0;RejectedCount=0;CurrentMessageCount=$null;LogicalIdentityCount=$null;DistinctRevisionCount=$null;Error=[pscustomobject]@{
        SchemaVersion='1.0';Code=$Code;Path='$';Message='Consolidação rejeitada; conservar os estados e o cursor anteriores.'}}
}
function Resolve-TfiConsolidationBatch {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$MetricResults=@(),
        [AllowNull()][string]$StateJson=$null,
        [Parameter(Mandatory=$true)][string]$GeneratedAtUtc,
        [ValidateRange(1,512)][int]$MaxEnvelopes=512
    )
    $ErrorActionPreference='Stop'
    $failure='TFI_CON_INPUT'
    try {
        $null=ConvertTo-TfiConUtc $GeneratedAtUtc
        if ($MetricResults.Count -gt 100) { return (New-TfiConError 'TFI_CON_CAPACITY') }
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Metrics/TFI.Metrics.psd1') -Scope Local -ErrorAction Stop
        $catalog=TFI.Metrics\Get-TfiMetricCatalog
        if ($catalog.CatalogVersion -cne '1.0' -or $catalog.Definitions.Count -ne 76) { return (New-TfiConError 'TFI_CON_VERSION') }
        $defs=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        foreach ($d in $catalog.Definitions) { $defs.Add($d.Id,$d) }
        $partitionFields=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $lineageFields=$partitionFields+@('PolicyVersion','ConfigurationVersion','ChannelProfileVersion','EventId','EventRevision','PeriodStartUtc','PeriodEndUtc','BusinessTimeZone','TimeBasis')
        $groupFields=$partitionFields+@('PolicyVersion','ConfigurationVersion','ChannelProfileVersion','PeriodStartUtc','PeriodEndUtc','BusinessTimeZone','TimeBasis','MetricId','MetricVersion','Unit')
        $ledger=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $stock=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $seenRevisions=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $heads=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $groups=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $archive=[Collections.Generic.List[object]]::new()
        $windows=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $sourcePartition=$null
        $accepted=0; $replays=0; $rejected=0
        $prior=@()
        $failure='TFI_CON_STATE'
        if (-not [string]::IsNullOrEmpty($StateJson)) {
            if ($StateJson.Length -gt 33554432) { return (New-TfiConError 'TFI_CON_CAPACITY') }
            $state=ConvertFrom-TfiConJson $StateJson
            if (-not (Test-TfiConShape $state @('StateVersion','CatalogVersion','Envelopes')) -or
                $state.StateVersion -cne '1.0' -or $state.CatalogVersion -cne '1.0' -or $state.Envelopes -isnot [array]) { throw 'STATE' }
            $prior=@($state.Envelopes)
        }
        if ($prior.Count -gt $MaxEnvelopes) { return (New-TfiConError 'TFI_CON_CAPACITY') }
        # Reconstrói índices a partir do estado candidato. Entradas nunca são modificadas.
        $all=@($prior)+@($MetricResults)
        for ($i=0;$i -lt $all.Count;$i++) {
            $fromState=$i -lt $prior.Count
            $failure=if ($fromState) {'TFI_CON_STATE'} else {'TFI_CON_ENVELOPE'}
            $m=$all[$i]
            if (-not (Test-TfiConShape $m @('State','Contributions','StockAction','DeliveryId','PreviousRevision','Error')) -or
                $m.Contributions -isnot [array] -or $null -ne $m.Error -or
                $m.DeliveryId -isnot [string] -or $m.DeliveryId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z') { throw 'ENVELOPE' }
            if ($m.State -cin @('Replay','Rejected')) {
                if ($fromState -or $m.Contributions.Count -ne 0 -or $m.StockAction -cne 'None' -or $null -ne $m.PreviousRevision) { throw 'ENVELOPE' }
                if ($m.State -ceq 'Replay') {
                    if (-not $ledger.ContainsKey($m.DeliveryId)) { throw 'UNKNOWN_REPLAY' }
                    $replays++
                } else { $rejected++ }
                continue
            }
            if ($m.State -cne 'Available' -or $m.StockAction -cnotin @('None','Replace','Retract') -or
                $m.Contributions.Count -lt 5 -or $m.Contributions.Count -gt 76) { throw 'ENVELOPE' }
            # Normaliza a ordem das propriedades do envelope (o ENG-08 usa objeto não ordenado).
            $m=[pscustomobject][ordered]@{State=$m.State;Contributions=$m.Contributions;StockAction=$m.StockAction;DeliveryId=$m.DeliveryId;PreviousRevision=$m.PreviousRevision;Error=$null}
            $fingerprint=Get-TfiConHash (ConvertTo-TfiConJson $m)
            if ($ledger.ContainsKey($m.DeliveryId)) {
                if ($fromState -or $ledger[$m.DeliveryId] -cne $fingerprint) { throw 'DELIVERY_CONFLICT' }
                $replays++; continue
            }
            if ($archive.Count -ge $MaxEnvelopes -or ($ids.Count+$m.Contributions.Count) -gt 40000) { return (New-TfiConError 'TFI_CON_CAPACITY') }
            $failure=if ($fromState) {'TFI_CON_STATE'} else {'TFI_CON_CONTRIBUTION'}
            $first=$m.Contributions[0]
            $byMetric=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            foreach ($r in $m.Contributions) {
                if (-not (TFI.Contracts\Test-TfiContract -Contract MetricContribution -Value $r).IsValid) { throw 'CONTRACT' }
                if ($r.SourceMode -cne 'Synthetic' -or $r.CommunicationChannel -cne 'Teams' -or $r.ClientSurface -cne 'Synthetic' -or
                    $r.PolicyVersion -cne 'poc-synthetic-01' -or $r.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z' -or
                    $r.Method -cnotin @('RulesOnly','Inconclusive') -or -not $defs.ContainsKey($r.MetricId)) { throw 'POLICY' }
                $d=$defs[$r.MetricId]
                if ($r.MetricVersion -cne $d.Version -or $r.Unit -cne $d.Unit -or $r.TimeBasis -cne $d.TimeBasis) { throw 'VERSION' }
                if ($r.MetricId -cnotlike 'REV_*' -and ($r.MetricId -cnotlike 'CURRENT_*' -or $r.MetricId -cin @('CURRENT_MESSAGE_COUNT','CURRENT_RECEIVED_COUNT','CURRENT_SENT_COUNT','CURRENT_DIRECTION_UNKNOWN_COUNT','CURRENT_DIRECT_COUNT','CURRENT_GROUP_COUNT','CURRENT_CHANNEL_COUNT','CURRENT_CONVERSATION_UNKNOWN_COUNT')) -and $r.Method -cne 'RulesOnly') { throw 'VOLUME_METHOD' }
                foreach ($f in $lineageFields) { if ($r.$f -cne $first.$f) { throw 'LINEAGE' } }
                if ($r.ValueStatus -ceq 'Observed') {
                    if ($null -eq $r.MetricNumerator -or $r.MetricNumerator -notin @(0,1)) { throw 'VALUE' }
                    if ($r.Unit -ceq 'Ratio') {
                        if ($r.MetricDenominator -ne 1 -or $r.MetricValue -ne $r.MetricNumerator) { throw 'RATIO' }
                    } elseif ($null -ne $r.MetricDenominator -or $r.MetricValue -ne $r.MetricNumerator) { throw 'COUNT' }
                } elseif ($r.ValueStatus -cnotin @('Unknown','Unavailable') -or $null -ne $r.MetricNumerator -or
                    $null -ne $r.MetricDenominator -or $null -ne $r.MetricValue -or $r.MetricId -cnotmatch '^(REV|CURRENT)_(FORMAL_MENTION|TEXT_REFERENCE|DEMAND_SIGNAL|URGENCY_SIGNAL|FAREWELL_SIGNAL|THANKS_SIGNAL|ACK_SIGNAL|RELEVANT_SUBJECT_SIGNAL)_COUNT$') { throw 'UNKNOWN' }
                $parts=@($partitionFields | ForEach-Object { $r.$_ })+@($r.PolicyVersion,$r.ConfigurationVersion,$r.ChannelProfileVersion,$r.EventId,[string]$r.EventRevision,$d.Scope,$d.Id,$d.Version,$r.PeriodStartUtc,$r.PeriodEndUtc,$r.BusinessTimeZone)
                if ($d.Scope -ceq 'DeliveryHistory') { $parts+=@($m.DeliveryId) }
                if ($r.ContributionId -cne ('mc-'+(Get-TfiConHash (ConvertTo-TfiConJson $parts))) -or -not $ids.Add($r.ContributionId)) { throw 'IDENTITY' }
                $byMetric.Add($r.MetricId,$r)
            }
            $partition=Get-TfiConKey $first $partitionFields
            if ($null -eq $sourcePartition) { $sourcePartition=$partition }
            elseif ($sourcePartition -cne $partition) { throw 'PARTITION' }
            # Janelas civis diárias, inclusive histórico de horário de verão.
            $windowKey=Get-TfiConKey $first @('PeriodStartUtc','PeriodEndUtc','BusinessTimeZone')
            if ($windows.Add($windowKey)) {
                $start=ConvertTo-TfiConUtc $first.PeriodStartUtc; $end=ConvertTo-TfiConUtc $first.PeriodEndUtc
                $format="yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'"
                if ($first.PeriodStartUtc -cne $start.ToString($format,[Globalization.CultureInfo]::InvariantCulture) -or
                    $first.PeriodEndUtc -cne $end.ToString($format,[Globalization.CultureInfo]::InvariantCulture)) { throw 'WINDOW_FORMAT' }
                $tz=[TimeZoneInfo]::FindSystemTimeZoneById($first.BusinessTimeZone)
                $day=[TimeZoneInfo]::ConvertTimeFromUtc($start,$tz)
                $day=[datetime]::SpecifyKind($day,[DateTimeKind]::Unspecified)
                $next=$day.AddDays(1)
                if ($day.TimeOfDay -ne [timespan]::Zero -or $tz.IsAmbiguousTime($day) -or $tz.IsInvalidTime($day) -or
                    $tz.IsAmbiguousTime($next) -or $tz.IsInvalidTime($next) -or
                    [TimeZoneInfo]::ConvertTimeToUtc($day,$tz) -ne $start -or [TimeZoneInfo]::ConvertTimeToUtc($next,$tz) -ne $end) { throw 'WINDOW' }
            }
            $failure=if ($fromState) {'TFI_CON_STATE'} else {'TFI_CON_REVISION'}
            $expected=@($catalog.Definitions | Where-Object { $_.Scope -ceq 'DeliveryHistory' } | ForEach-Object { $_.Id })
            foreach ($id in $expected) { if (-not $byMetric.ContainsKey($id)) { throw 'MISSING_DELIVERY' } }
            if ($byMetric['DELIVERY_COUNT'].MetricValue -ne 1) { throw 'DELIVERY' }
            $dup=$byMetric['DUPLICATE_COUNT'].MetricValue
            $inc=$byMetric['INTEGRITY_INCONCLUSIVE_COUNT'].MetricValue
            if (($dup+$inc) -gt 1 -or $byMetric['DISTINCT_REVISION_COUNT'].MetricValue -ne (1-$dup)) { throw 'DELIVERY_FLAGS' }
            $event=$first.EventId
            $revisionKey=Get-TfiConKey $first @('EventId','EventRevision')
            $knownRevision=$seenRevisions.Contains($revisionKey)
            if (($dup -eq 1) -ne $knownRevision) { throw 'DISTINCT_REVISION' }
            $head=$null
            if ($heads.ContainsKey($event)) { $head=$heads[$event] }
            $old=$null
            if ($stock.ContainsKey($event)) { $old=$stock[$event] }
            $method=$null
            if ($m.StockAction -ceq 'None') {
                if ($null -ne $m.PreviousRevision -or ($dup+$inc) -ne 1) { throw 'NO_ACTION' }
                if ($inc -eq 1 -and $null -ne $head -and $first.EventRevision -gt $head.Revision -and ($head.Applied -or $head.Deleted)) { throw 'INCONCLUSIVE_REVISION' }
                if ($inc -eq 1 -and $null -eq $head -and $first.EventRevision -eq 1) { throw 'MISSING_CREATION' }
            } else {
                if (($dup+$inc) -ne 0) { throw 'APPLIED_FLAGS' }
                $expected+=@('CAPTURED_COUNT','CORRECTION_COUNT','EDIT_COUNT','DELETE_COUNT')
                $creation=$null -eq $m.PreviousRevision
                if ($creation) {
                    if ($null -ne $head -or $null -ne $old -or $first.EventRevision -ne 1 -or $m.StockAction -cne 'Replace') { throw 'CREATION' }
                    $expected+=@('RECEIVED_COUNT','SENT_COUNT','DIRECTION_UNKNOWN_COUNT','DIRECT_COUNT','GROUP_COUNT','CHANNEL_COUNT','CONVERSATION_UNKNOWN_COUNT')
                } elseif (($m.PreviousRevision -isnot [int] -and $m.PreviousRevision -isnot [long]) -or
                    $null -eq $old -or $null -eq $head -or -not $head.Applied -or $old.Deleted -or $head.Revision -ne $old.Revision -or $old.Revision -ne $m.PreviousRevision -or $first.EventRevision -le $old.Revision) { throw 'PREVIOUS_REVISION' }
                foreach ($id in $expected) { if (-not $byMetric.ContainsKey($id)) { throw 'MISSING_REVISION' } }
                if ($byMetric['CAPTURED_COUNT'].MetricValue -ne [int]$creation -or $byMetric['CORRECTION_COUNT'].MetricValue -ne [int](-not $creation) -or
                    $byMetric['EDIT_COUNT'].MetricValue -ne [int](-not $creation -and $m.StockAction -ceq 'Replace') -or
                    $byMetric['DELETE_COUNT'].MetricValue -ne [int]($m.StockAction -ceq 'Retract')) { throw 'REVISION_FLAGS' }
                if ($m.StockAction -ceq 'Replace') {
                    $expected+=@($catalog.Definitions | Where-Object { $_.Id -clike 'REV_*' -or $_.Scope -ceq 'Current' } | ForEach-Object { $_.Id })
                    foreach ($id in $expected) { if (-not $byMetric.ContainsKey($id)) { throw 'MISSING_STOCK' } }
                    if ($byMetric['CURRENT_MESSAGE_COUNT'].MetricValue -ne 1 -or $byMetric['REV_CLASSIFIED_COUNT'].MetricValue -ne 1 -or $byMetric['CURRENT_CLASSIFIED_COUNT'].MetricValue -ne 1) { throw 'POPULATION' }
                    $method=$byMetric['REV_CLASSIFIED_COUNT'].Method
                    foreach ($id in @($expected | Where-Object { $_ -clike 'REV_*' })) {
                        $a=$byMetric[$id]; $b=$byMetric[('CURRENT_'+$id.Substring(4))]
                        foreach ($field in @('MetricNumerator','MetricDenominator','MetricValue','ValueStatus','Method')) { if ($a.$field -cne $b.$field) { throw 'STOCK_HISTORY' } }
                        $expectedMethod=if ($id -ceq 'REV_FORMAL_MENTION_COUNT') {'RulesOnly'} else {$method}
                        if ($a.Method -cne $expectedMethod) { throw 'METHOD' }
                    }
                    if (($byMetric['REV_GREETING_COUNT'].MetricValue+$byMetric['REV_DEMAND_COUNT'].MetricValue+$byMetric['REV_INCONCLUSIVE_COUNT'].MetricValue) -ne 1 -or
                        $byMetric['REV_METHOD_RULES_COUNT'].MetricValue -ne [int]($method -ceq 'RulesOnly') -or
                        $byMetric['REV_METHOD_INCONCLUSIVE_COUNT'].MetricValue -ne [int]($method -ceq 'Inconclusive') -or
                        $byMetric['REV_INCONCLUSIVE_COUNT'].MetricValue -ne [int]($method -ceq 'Inconclusive') -or
                        $byMetric['REV_EXCLUSIVE_GREETING_RATE'].MetricNumerator -ne $byMetric['REV_GREETING_COUNT'].MetricValue -or
                        $byMetric['REV_INCONCLUSIVE_RATE'].MetricNumerator -ne $byMetric['REV_INCONCLUSIVE_COUNT'].MetricValue) { throw 'CLASSIFICATION' }
                    $priority=0; foreach ($p in @('P0','P1','P2','P3','P4','PX')) { $priority+=$byMetric[('REV_PRIORITY_'+$p+'_COUNT')].MetricValue }
                    $attention=0; foreach ($a in @('ALERT','DEFER','SUPPRESS','INCONCLUSIVE')) { $attention+=$byMetric[('REV_ATTENTION_'+$a+'_SIM_COUNT')].MetricValue }
                    if ($priority -ne 1 -or $attention -ne 1) { throw 'CLASSIFICATION_TOTAL' }
                    $direction=0; $conversation=0
                    foreach ($id in @('RECEIVED_COUNT','SENT_COUNT','DIRECTION_UNKNOWN_COUNT','DIRECT_COUNT','GROUP_COUNT','CHANNEL_COUNT','CONVERSATION_UNKNOWN_COUNT')) {
                        $v=$byMetric[('CURRENT_'+$id)].MetricValue
                        if ($id -cin @('RECEIVED_COUNT','SENT_COUNT','DIRECTION_UNKNOWN_COUNT')) { $direction+=$v } else { $conversation+=$v }
                        if ($creation -and $byMetric[$id].MetricValue -ne $v) { throw 'VOLUME' }
                    }
                    if ($direction -ne 1 -or $conversation -ne 1) { throw 'VOLUME_TOTAL' }
                }
            }
            if ($byMetric.Count -ne $expected.Count) { throw 'METRIC_SET' }
            foreach ($id in $expected) { if (-not $byMetric.ContainsKey($id)) { throw 'METRIC_SET' } }
            # Somente agora aplica ao candidato local; falhas não retornam estado intermediário.
            $touched=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            if ($m.StockAction -cne 'None' -and $null -ne $old) {
                foreach ($r in $old.Rows) {
                    $key=Get-TfiConKey $r $groupFields
                    if (-not $groups[$key].Members.Remove($r.ContributionId)) { throw 'RETRACTION' }
                    $null=$touched.Add($key)
                }
            }
            $current=[Collections.Generic.List[object]]::new()
            foreach ($r in $m.Contributions) {
                $key=Get-TfiConKey $r $groupFields
                if (-not $groups.ContainsKey($key)) {
                    $groups.Add($key,[pscustomobject]@{Prototype=$r;Revision=0L;Members=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)})
                }
                $classificationMethod=if ($r.MetricId -clike 'REV_*' -or $r.MetricId -clike 'CURRENT_*') {$method} else {$null}
                $groups[$key].Members.Add($r.ContributionId,[pscustomobject]@{Row=$r;ClassificationMethod=$classificationMethod})
                $null=$touched.Add($key)
                if ($defs[$r.MetricId].Scope -ceq 'Current') { $current.Add($r) }
            }
            foreach ($key in $touched) { $groups[$key].Revision++ }
            if ($m.StockAction -cne 'None') {
                $stock[$event]=[pscustomobject]@{Revision=$first.EventRevision;Deleted=($m.StockAction -ceq 'Retract');Rows=$current.ToArray()}
            }
            if (-not $knownRevision) {
                $null=$seenRevisions.Add($revisionKey)
                if ($null -eq $head -or $first.EventRevision -gt $head.Revision) {
                    $heads[$event]=[pscustomobject]@{Revision=$first.EventRevision;Applied=($m.StockAction -cne 'None');Deleted=($m.StockAction -ceq 'Retract')}
                }
            }
            $ledger.Add($m.DeliveryId,$fingerprint); $archive.Add($m)
            if (-not $fromState) { $accepted++ }
        }
        $failure='TFI_CON_OUTPUT'
        $out=[Collections.Generic.List[object]]::new()
        $keys=[string[]]@($groups.Keys); [array]::Sort($keys,[StringComparer]::Ordinal)
        foreach ($key in $keys) {
            $g=$groups[$key]; $r=$g.Prototype
            $num=0L; $den=0L; $observed=0; $unknown=0; $unavailable=0
            $methods=[ordered]@{RulesOnly=0L;AiAssisted=0L;HumanReviewed=0L;Inconclusive=0L}
            foreach ($member in $g.Members.Values) {
                $v=$member.Row
                if ($null -ne $member.ClassificationMethod) { $methods[$member.ClassificationMethod]++ }
                switch -CaseSensitive ($v.ValueStatus) {
                    'Observed' { $observed++; $num+=[long]$v.MetricNumerator; if ($r.Unit -ceq 'Ratio') { $den+=[long]$v.MetricDenominator } }
                    'Unknown' { $unknown++ }
                    'Unavailable' { $unavailable++ }
                }
            }
            $limits=[Collections.Generic.List[string]]::new()
            $limits.Add('CoverageNotMeasured'); $limits.Add('SourceCompletenessUnknown'); $limits.Add('SyntheticOnly')
            $status='Observed'; $value=$num; $numerator=$num; $denominator=$null; $completeness='Unknown'
            if ($unknown -gt 0 -or $unavailable -gt 0) {
                $status=if ($unknown -gt 0) {'Unknown'} else {'Unavailable'}
                $value=$null; $numerator=$null
                $completeness=if ($observed -gt 0) {'Partial'} elseif ($unknown -gt 0) {'Unknown'} else {'Unavailable'}
                $limits.Add('ContributionValueIncomplete')
            } elseif ($r.Unit -ceq 'Ratio') {
                if ($den -eq 0) { $status='NotApplicable'; $value=$null; $numerator=$null; $limits.Add('EmptyDenominator') }
                else { $denominator=$den; $value=[double]$num/[double]$den }
            }
            if ($g.Members.Count -eq 0) { $limits.Add('RetractedPopulation') }
            if ($r.MetricId -cnotlike 'REV_*' -and $r.MetricId -cnotlike 'CURRENT_*') { $limits.Add('ClassificationBreakdownNotApplicable') }
            $row=[pscustomobject][ordered]@{
                SchemaVersion='1.0';CommunicationChannel=$r.CommunicationChannel;SourceMode=$r.SourceMode;InstanceId=$r.InstanceId
                PeriodStartUtc=$r.PeriodStartUtc;PeriodEndUtc=$r.PeriodEndUtc;BusinessTimeZone=$r.BusinessTimeZone;TimeBasis=$r.TimeBasis
                MetricId=$r.MetricId;MetricVersion=$r.MetricVersion;Unit=$r.Unit;MetricNumerator=$numerator;MetricDenominator=$denominator;MetricValue=$value;ValueStatus=$status
                SourceLineage=@([pscustomobject]@{AdapterId=$r.SourceAdapterId;AdapterVersion=$r.SourceAdapterVersion})
                CoverageStatus='Unknown';CoverageRate=$null;CoverageReferenceId=$null;PeriodStatus='Provisional';CompletenessStatus=$completeness;EvidenceType='Synthetic'
                ClassificationVersion='1.0';PolicyVersion=$r.PolicyVersion;ConfigurationVersion=$r.ConfigurationVersion;ChannelProfileVersion=$r.ChannelProfileVersion
                ClassificationMethodBreakdown=[pscustomobject]$methods;AiStatus='Disabled';AiQualityStatus='NotEvaluated';AiQualityEvaluationRef=$null
                Revision=$g.Revision;SharingScope='Personal';GeneratedAtUtc=$GeneratedAtUtc;LimitationCodes=$limits.ToArray()
            }
            if (-not (TFI.Contracts\Test-TfiContract -Contract ConsolidatedMetric -Value $row).IsValid) { throw 'OUTPUT_CONTRACT' }
            $out.Add($row)
        }
        $next=ConvertTo-TfiConJson ([pscustomobject][ordered]@{StateVersion='1.0';CatalogVersion='1.0';Envelopes=$archive.ToArray()})
        if ([Text.UTF8Encoding]::new($false,$true).GetByteCount($next) -gt 33554432) { return (New-TfiConError 'TFI_CON_CAPACITY') }
        $active=0; foreach ($s in $stock.Values) { if (-not $s.Deleted) { $active++ } }
        return [pscustomobject]@{State='Available';NextStateJson=$next;Metrics=$out.ToArray();AcceptedCount=$accepted;ReplayCount=$replays;RejectedCount=$rejected;CurrentMessageCount=$active;LogicalIdentityCount=$heads.Count;DistinctRevisionCount=$seenRevisions.Count;Error=$null}
    } catch { return (New-TfiConError $failure) }
}
function Get-TfiConsolidatedMetrics {
    [CmdletBinding()]
    param([AllowNull()][string]$StateJson=$null,[Parameter(Mandatory=$true)][string]$GeneratedAtUtc)
    Resolve-TfiConsolidationBatch -StateJson $StateJson -GeneratedAtUtc $GeneratedAtUtc
}
Export-ModuleMember -Function Resolve-TfiConsolidationBatch,Get-TfiConsolidatedMetrics
