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
# Um único contexto descartável por instância do módulo. O chamador conserva o JSON confirmado.
$script:confirmed = $null

function New-TfiConContext {
    [pscustomobject]@{
        Ledger = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        Stock = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        SeenRevisions = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        Heads = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        Ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        Groups = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        Zones = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        Versions = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        HasH1 = $false
        HasH2 = $false
        HasH3 = $false
        Reusable = $true
        Windows = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        Fragments = [Collections.Generic.List[string]]::new()
        Partition = $null
        Active = 0
        StateJson = $null
        Bytes = 0L
    }
}

function Get-TfiConDependencyKey($Catalog,$Contracts,$Metrics) {
    # As importações por caminho selecionam os módulos efetivos. Um catálogo ilegível
    # desativa o cache e deixa o validador produzir o erro de domínio do PERF-01.
    try {
        $registry=Join-Path $Contracts.ModuleBase '../../../contracts/v1/registry.json'
        $paths=@($registry,(Join-Path $Contracts.ModuleBase 'TFI.Contracts.psm1'),
            (Join-Path $Metrics.ModuleBase 'TFI.Metrics.psm1'))
        $parts=@($Contracts.ModuleBase,$Metrics.ModuleBase,(ConvertTo-TfiConJson $Catalog))
        foreach ($path in $paths) { $parts+=(Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash }
        # Duas importações podem criar instâncias distintas da mesma implementação.
        # Inclui as definições efetivas das funções privadas e públicas do validador.
        $owner=$Contracts.ExportedCommands['Test-TfiContract'].ScriptBlock.Module
        $functions=@(& $owner {
            foreach ($name in 'Test-TfiContract','Test-TfiMetricBatch','Get-TfiValidationCatalog','Get-TfiContractCatalogText',
                'Get-TfiMembers','Add-TfiError','Test-TfiNumber','ConvertTo-TfiUtc','Test-TfiNode','Test-TfiInvariants') {
                (Get-Item -LiteralPath ("Function:"+$name) -ErrorAction Stop).Definition
            }
        })
        return (Get-TfiConHash (ConvertTo-TfiConJson ($parts+$functions)))
    } catch { return $null }
}

function Test-TfiConTimeZones($Zones) {
    try {
        foreach ($zone in $Zones.Values) {
            if (-not $zone.HasSameRules([TimeZoneInfo]::FindSystemTimeZoneById($zone.Id))) { return $false }
        }
        return $true
    } catch { return $false }
}

function Update-TfiConGroup($Group,$Row,$Method,[int]$Sign) {
    $Group.Population+=$Sign
    if ($Method) { $Group.Methods[$Method]+=$Sign }
    switch -CaseSensitive ($Row.ValueStatus) {
        'Observed' {
            $Group.Observed+=$Sign
            $Group.Numerator+=$Sign * [long]$Row.MetricNumerator
            if ($Group.Prototype.Unit -ceq 'Ratio') { $Group.Denominator+=$Sign * [long]$Row.MetricDenominator }
        }
        'Unknown' { $Group.Unknown+=$Sign }
        'Unavailable' { $Group.Unavailable+=$Sign }
    }
}

function Add-TfiConEnvelope($ctx,$plan,$tx,$m,[bool]$fromState,$MaxEnvelopes,$timers,[switch]$ProjectionOnly) {
    $validate=$plan.Validator
    $tx.Failure=if ($fromState) {'TFI_CON_STATE'} else {'TFI_CON_ENVELOPE'}
    $legacyFields=@('State','Contributions','StockAction','DeliveryId','PreviousRevision','Error')
    $h1=Test-TfiConShape $m ($legacyFields+@('ClassificationVersion','PrimaryCategory'))
    if (($h1 -and ($m.State -cne 'Available' -or $m.ClassificationVersion -isnot [string] -or $m.ClassificationVersion -cnotin @('1.1','1.2','1.3'))) -or
        (-not $h1 -and -not (Test-TfiConShape $m $legacyFields)) -or
        $m.Contributions -isnot [array] -or $null -ne $m.Error -or
        $m.DeliveryId -isnot [string] -or $m.DeliveryId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z') { throw 'ENVELOPE' }
    if ($m.State -cin @('Replay','Rejected')) {
        if ($fromState -or $m.Contributions.Count -ne 0 -or $m.StockAction -cne 'None' -or $null -ne $m.PreviousRevision) { throw 'ENVELOPE' }
        if ($m.State -ceq 'Replay') {
            if ($timers) { $timers.Replay.Start() }
            if (-not $ctx.ledger.ContainsKey($m.DeliveryId)) { throw 'UNKNOWN_REPLAY' }
            $tx.Replays++
            if ($timers) { $timers.Replay.Stop() }
        } else { $tx.Rejected++ }
        return
    }
    if ($m.State -cne 'Available' -or $m.StockAction -cnotin @('None','Replace','Retract') -or
        $m.Contributions.Count -lt 5 -or $m.Contributions.Count -gt 76) { throw 'ENVELOPE' }
    # Normaliza a ordem das propriedades do envelope (o ENG-08 usa objeto não ordenado).
    $version='1.0'; $category=$null
    if ($h1) { $version=$m.ClassificationVersion; $category=$m.PrimaryCategory }
    $m=[pscustomobject][ordered]@{State=$m.State;Contributions=$m.Contributions;StockAction=$m.StockAction;DeliveryId=$m.DeliveryId;PreviousRevision=$m.PreviousRevision;Error=$null}
    if ($h1) {
        $m | Add-Member -NotePropertyName ClassificationVersion -NotePropertyValue $version
        $m | Add-Member -NotePropertyName PrimaryCategory -NotePropertyValue $category
        $ctx.HasH1=$true
        if ($version -ceq '1.2') { $ctx.HasH2=$true }
        if ($version -ceq '1.3') { $ctx.HasH3=$true }
    }
    if ($timers) { $timers.Identity.Start() }
    $fragment=ConvertTo-TfiConJson $m
    $fingerprint=Get-TfiConHash $fragment
    if ($timers) { $timers.Identity.Stop() }
    if ($ctx.ledger.ContainsKey($m.DeliveryId)) {
        if ($timers) { $timers.Replay.Start() }
        if ($fromState -or $ctx.ledger[$m.DeliveryId] -cne $fingerprint) { throw 'DELIVERY_CONFLICT' }
        $tx.Replays++
        if ($timers) { $timers.Replay.Stop() }
        return
    }
    if ($ctx.Fragments.Count -ge $MaxEnvelopes -or ($ctx.ids.Count+$m.Contributions.Count) -gt 40000) { $tx.Failure='TFI_CON_CAPACITY'; throw 'LIMIT' }
    $tx.Failure=if ($fromState) {'TFI_CON_STATE'} else {'TFI_CON_CONTRIBUTION'}
    if ($timers) { $timers.Semantics.Start() }
    $first=$m.Contributions[0]
    $byMetric=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    if ($timers) { $timers.Contract.Start() }
    if (-not (& $validate -Contract MetricContribution -MetricRows $m.Contributions).IsValid) { throw 'CONTRACT' }
    if ($timers) { $timers.Contract.Stop() }
    foreach ($r in $m.Contributions) {
        if ($r.SourceMode -cne 'Synthetic' -or $r.CommunicationChannel -cne 'Teams' -or $r.ClientSurface -cne 'Synthetic' -or
            $r.PolicyVersion -cne 'poc-synthetic-01' -or $r.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z' -or
            $r.Method -cnotin @('RulesOnly','Inconclusive') -or -not $plan.defs.ContainsKey($r.MetricId)) { throw 'POLICY' }
        $d=$plan.defs[$r.MetricId]
        if ($r.MetricVersion -cne $d.Version -or $r.Unit -cne $d.Unit -or $r.TimeBasis -cne $d.TimeBasis) { throw 'VERSION' }
        if ($r.MetricId -cnotlike 'REV_*' -and ($r.MetricId -cnotlike 'CURRENT_*' -or $r.MetricId -cin @('CURRENT_MESSAGE_COUNT','CURRENT_RECEIVED_COUNT','CURRENT_SENT_COUNT','CURRENT_DIRECTION_UNKNOWN_COUNT','CURRENT_DIRECT_COUNT','CURRENT_GROUP_COUNT','CURRENT_CHANNEL_COUNT','CURRENT_CONVERSATION_UNKNOWN_COUNT')) -and $r.Method -cne 'RulesOnly') { throw 'VOLUME_METHOD' }
        foreach ($f in $plan.lineageFields) { if ($r.$f -cne $first.$f) { throw 'LINEAGE' } }
        if ($r.ValueStatus -ceq 'Observed') {
            if ($null -eq $r.MetricNumerator -or $r.MetricNumerator -notin @(0,1)) { throw 'VALUE' }
            if ($r.Unit -ceq 'Ratio') {
                if ($r.MetricDenominator -ne 1 -or $r.MetricValue -ne $r.MetricNumerator) { throw 'RATIO' }
            } elseif ($null -ne $r.MetricDenominator -or $r.MetricValue -ne $r.MetricNumerator) { throw 'COUNT' }
        } elseif ($r.ValueStatus -cnotin @('Unknown','Unavailable') -or $null -ne $r.MetricNumerator -or
            $null -ne $r.MetricDenominator -or $null -ne $r.MetricValue -or $r.MetricId -cnotmatch '^(REV|CURRENT)_(FORMAL_MENTION|TEXT_REFERENCE|DEMAND_SIGNAL|URGENCY_SIGNAL|FAREWELL_SIGNAL|THANKS_SIGNAL|ACK_SIGNAL|RELEVANT_SUBJECT_SIGNAL)_COUNT$') { throw 'UNKNOWN' }
        if ($timers) { $timers.Identity.Start() }
        $parts=@($plan.partitionFields | ForEach-Object { $r.$_ })+@($r.PolicyVersion,$r.ConfigurationVersion,$r.ChannelProfileVersion,$r.EventId,[string]$r.EventRevision,$d.Scope,$d.Id,$d.Version,$r.PeriodStartUtc,$r.PeriodEndUtc,$r.BusinessTimeZone)
        if ($d.Scope -ceq 'DeliveryHistory') { $parts+=@($m.DeliveryId) }
        if ($r.ContributionId -cne ('mc-'+(Get-TfiConHash (ConvertTo-TfiConJson $parts))) -or -not $ctx.ids.Add($r.ContributionId)) { throw 'IDENTITY' }
        if ($timers) { $timers.Identity.Stop() }
        $byMetric.Add($r.MetricId,$r)
    }
    $partition=Get-TfiConKey $first $plan.partitionFields
    if ($null -eq $ctx.Partition) { $ctx.Partition=$partition }
    elseif ($ctx.Partition -cne $partition) { throw 'PARTITION' }
    # Janelas civis diárias, inclusive histórico de horário de verão.
    if ($ctx.Versions.ContainsKey($first.ConfigurationVersion)) {
        if ($ctx.Versions[$first.ConfigurationVersion] -cne $version) { throw 'CLASSIFICATION_VERSION' }
    } else { $ctx.Versions.Add($first.ConfigurationVersion,$version) }
    $categorySet=@('ExclusiveGreeting','OperationalDemand','Inconclusive','ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment')
    if ($version -ceq '1.3') { $categorySet+=@('Informational','Mixed','Social','NonWork') }
    if ($h1 -and (($m.StockAction -ceq 'Replace' -and ($category -isnot [string] -or $category -cnotin $categorySet)) -or
        ($m.StockAction -cne 'Replace' -and $null -ne $category))) { throw 'CLASSIFICATION_CATEGORY' }
    $windowKey=Get-TfiConKey $first @('PeriodStartUtc','PeriodEndUtc','BusinessTimeZone')
    if ($ctx.windows.Add($windowKey)) {
        $start=ConvertTo-TfiConUtc $first.PeriodStartUtc; $end=ConvertTo-TfiConUtc $first.PeriodEndUtc
        $format="yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'"
        if ($first.PeriodStartUtc -cne $start.ToString($format,[Globalization.CultureInfo]::InvariantCulture) -or
            $first.PeriodEndUtc -cne $end.ToString($format,[Globalization.CultureInfo]::InvariantCulture)) { throw 'WINDOW_FORMAT' }
        $tz=[TimeZoneInfo]::FindSystemTimeZoneById($first.BusinessTimeZone)
        $ctx.Zones[$first.BusinessTimeZone]=$tz
        $day=[TimeZoneInfo]::ConvertTimeFromUtc($start,$tz)
        $day=[datetime]::SpecifyKind($day,[DateTimeKind]::Unspecified)
        $next=$day.AddDays(1)
        if ($day.TimeOfDay -ne [timespan]::Zero -or $tz.IsAmbiguousTime($day) -or $tz.IsInvalidTime($day) -or
            $tz.IsAmbiguousTime($next) -or $tz.IsInvalidTime($next) -or
            [TimeZoneInfo]::ConvertTimeToUtc($day,$tz) -ne $start -or [TimeZoneInfo]::ConvertTimeToUtc($next,$tz) -ne $end) { throw 'WINDOW' }
    }
    $tx.Failure=if ($fromState) {'TFI_CON_STATE'} else {'TFI_CON_REVISION'}
    $expected=@($plan.DeliveryIds)
    foreach ($id in $expected) { if (-not $byMetric.ContainsKey($id)) { throw 'MISSING_DELIVERY' } }
    if ($byMetric['DELIVERY_COUNT'].MetricValue -ne 1) { throw 'DELIVERY' }
    $dup=$byMetric['DUPLICATE_COUNT'].MetricValue
    $inc=$byMetric['INTEGRITY_INCONCLUSIVE_COUNT'].MetricValue
    if (($dup+$inc) -gt 1 -or $byMetric['DISTINCT_REVISION_COUNT'].MetricValue -ne (1-$dup)) { throw 'DELIVERY_FLAGS' }
    $event=$first.EventId
    $revisionKey=Get-TfiConKey $first @('EventId','EventRevision')
    $knownRevision=$ctx.seenRevisions.Contains($revisionKey)
    if (($dup -eq 1) -ne $knownRevision) { throw 'DISTINCT_REVISION' }
    $head=$null
    if ($ctx.heads.ContainsKey($event)) { $head=$ctx.heads[$event] }
    $old=$null
    if ($ctx.stock.ContainsKey($event)) { $old=$ctx.stock[$event] }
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
            $expected+=@($plan.StockIds)
            foreach ($id in $expected) { if (-not $byMetric.ContainsKey($id)) { throw 'MISSING_STOCK' } }
            if ($byMetric['CURRENT_MESSAGE_COUNT'].MetricValue -ne 1 -or $byMetric['REV_CLASSIFIED_COUNT'].MetricValue -ne 1 -or $byMetric['CURRENT_CLASSIFIED_COUNT'].MetricValue -ne 1) { throw 'POPULATION' }
            $method=$byMetric['REV_CLASSIFIED_COUNT'].Method
            foreach ($id in @($expected | Where-Object { $_ -clike 'REV_*' })) {
                $a=$byMetric[$id]; $b=$byMetric[('CURRENT_'+$id.Substring(4))]
                foreach ($field in @('MetricNumerator','MetricDenominator','MetricValue','ValueStatus','Method')) { if ($a.$field -cne $b.$field) { throw 'STOCK_HISTORY' } }
                $expectedMethod=if ($id -ceq 'REV_FORMAL_MENTION_COUNT') {'RulesOnly'} else {$method}
                if ($a.Method -cne $expectedMethod) { throw 'METHOD' }
            }
            $extra=0
            if ($h1) {
                $extra=[int]($category -cin @('ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment'))
                if ($byMetric['REV_GREETING_COUNT'].MetricValue -ne [int]($category -ceq 'ExclusiveGreeting') -or
                    $byMetric['REV_DEMAND_COUNT'].MetricValue -ne [int]($category -ceq 'OperationalDemand') -or
                    $byMetric['REV_INCONCLUSIVE_COUNT'].MetricValue -ne [int]($category -ceq 'Inconclusive')) { throw 'CLASSIFICATION_CATEGORY' }
                if ($version -ceq '1.3' -and $category -cin @('Informational','Mixed','Social','NonWork')) {
                    $extra=1
                    if ($method -cne 'RulesOnly' -or $byMetric['REV_PRIORITY_PX_COUNT'].MetricValue -ne 1 -or $byMetric['REV_DEMAND_SIGNAL_COUNT'].ValueStatus -cne 'Unknown' -or $byMetric['REV_FORMAL_MENTION_COUNT'].MetricValue -ne 0 -or $byMetric['REV_TEXT_REFERENCE_COUNT'].MetricValue -ne 0 -or $byMetric['REV_ATTENTION_ALERT_SIM_COUNT'].MetricValue -ne 0 -or ($byMetric['CURRENT_RECEIVED_COUNT'].MetricValue -eq 1 -and $byMetric['REV_ATTENTION_INCONCLUSIVE_SIM_COUNT'].MetricValue -ne 1)) { throw 'CLASSIFICATION_CATEGORY' }
                }
                elseif ($extra -eq 1) {
                    $signal=@{ExclusiveThanks='REV_THANKS_SIGNAL_COUNT';ExclusiveFarewell='REV_FAREWELL_SIGNAL_COUNT';SimpleAcknowledgment='REV_ACK_SIGNAL_COUNT'}
                    if ($method -cne 'RulesOnly' -or $byMetric['REV_PRIORITY_P4_COUNT'].MetricValue -ne 1 -or $byMetric[$signal[$category]].MetricValue -ne 1 -or
                        $byMetric['REV_DEMAND_SIGNAL_COUNT'].MetricValue -ne 0 -or $byMetric['REV_TEXT_REFERENCE_COUNT'].MetricValue -ne 0 -or $byMetric['REV_FORMAL_MENTION_COUNT'].MetricValue -ne 0 -or $byMetric['REV_ATTENTION_ALERT_SIM_COUNT'].MetricValue -ne 0) { throw 'CLASSIFICATION_CATEGORY' }
                }
            }
            if (($byMetric['REV_GREETING_COUNT'].MetricValue+$byMetric['REV_DEMAND_COUNT'].MetricValue+$byMetric['REV_INCONCLUSIVE_COUNT'].MetricValue+$extra) -ne 1 -or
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
    # A projeção durável usa contexto descartável por envelope. Todos os contratos,
    # identidade, revisões, janela e totais já foram verificados; a transação SQLite
    # é responsável pelo estoque, acumuladores e retrações. Não materializar um
    # segundo estoque transitório que nunca será retornado ao chamador.
    if ($ProjectionOnly) { return }
    if ($timers) { $timers.Semantics.Stop(); $timers.Accumulators.Start() }
    $touched=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($m.StockAction -cne 'None' -and $null -ne $old) {
        if ($timers) { $timers.Retraction.Start() }
        foreach ($entry in $old.Rows) {
            Update-TfiConGroup $ctx.Groups[$entry.Key] $entry $entry.Method -1
            $null=$touched.Add($entry.Key)
        }
        if ($timers) { $timers.Retraction.Stop() }
    }
    $current=[Collections.Generic.List[object]]::new()
    foreach ($r in $m.Contributions) {
        $key=Get-TfiConKey $r $plan.GroupFields
        if (-not $ctx.Groups.ContainsKey($key)) {
            $prototype=[ordered]@{}
            foreach ($field in $plan.GroupFields) { $prototype[$field]=$r.$field }
            $ctx.Groups.Add($key,[pscustomobject]@{
                Prototype=[pscustomobject]$prototype; Revision=0L; Population=0
                ValidatedRevision=-1L; ValidatedAt=$null
                Observed=0; Unknown=0; Unavailable=0; Numerator=0L; Denominator=0L
                Methods=@{RulesOnly=0L; Inconclusive=0L}
            })
        }
        $classificationMethod=if ($r.MetricId -clike 'REV_*' -or $r.MetricId -clike 'CURRENT_*') { $method }
        Update-TfiConGroup $ctx.Groups[$key] $r $classificationMethod 1
        $null=$touched.Add($key)
        if ($plan.Defs[$r.MetricId].Scope -ceq 'Current') {
            $current.Add([pscustomobject]@{Key=$key; Method=$classificationMethod; ValueStatus=$r.ValueStatus
                MetricNumerator=$r.MetricNumerator; MetricDenominator=$r.MetricDenominator})
        }
    }
    foreach ($key in $touched) { $ctx.Groups[$key].Revision++ }
    if ($m.StockAction -cne 'None') {
        if ($null -eq $old) { $ctx.Active++ }
        if ($m.StockAction -ceq 'Retract') { $ctx.Active-- }
        $ctx.Stock[$event]=[pscustomobject]@{Revision=$first.EventRevision;Deleted=($m.StockAction -ceq 'Retract');Rows=$current.ToArray()}
    }
    if (-not $knownRevision) {
        $null=$ctx.SeenRevisions.Add($revisionKey)
        if ($null -eq $head -or $first.EventRevision -gt $head.Revision) {
            $ctx.Heads[$event]=[pscustomobject]@{Revision=$first.EventRevision;Applied=($m.StockAction -cne 'None');Deleted=($m.StockAction -ceq 'Retract')}
        }
    }
    $ctx.Ledger.Add($m.DeliveryId,$fingerprint)
    if ($ctx.Fragments.Count -gt 0) { $ctx.Bytes++ }
    $ctx.Fragments.Add($fragment)
    # Entradas públicas podem usar representações numéricas que mudam ao reler JSON.
    # Nesse caso, a chamada seguinte deve passar pelo leitor integral v1.
    if ($ctx.Reusable) {
        try {
            $roundTrip=ConvertTo-TfiConJson (ConvertFrom-TfiConJson $fragment)
            $ctx.Reusable=[string]::Equals($fragment,$roundTrip,[StringComparison]::Ordinal)
        } catch { $ctx.Reusable=$false }
    }
    $ctx.Bytes+=[Text.Encoding]::UTF8.GetByteCount($fragment)
    if (-not $fromState) { $tx.Accepted++ }
    if ($timers) { $timers.Accumulators.Stop() }
}

function Get-TfiConRows($ctx,$GeneratedAtUtc,$validate,$timers,$tx) {
    $pending=[Collections.Generic.List[object]]::new()
    $out=[Collections.Generic.List[object]]::new()
    $keys=[string[]]@($ctx.Groups.Keys)
    [array]::Sort($keys,[StringComparer]::Ordinal)
    for ($i=0;$i -lt $keys.Count;$i++) {
        $key=$keys[$i]
        $g=$ctx.Groups[$key]; $r=$g.Prototype
        $num=$g.Numerator; $den=$g.Denominator
        $observed=$g.Observed; $unknown=$g.Unknown; $unavailable=$g.Unavailable
        $methods=[ordered]@{RulesOnly=$g.Methods.RulesOnly;AiAssisted=0L;HumanReviewed=0L;Inconclusive=$g.Methods.Inconclusive}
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
        if ($g.Population -eq 0) { $limits.Add('RetractedPopulation') }
        if ($r.MetricId -cnotlike 'REV_*' -and $r.MetricId -cnotlike 'CURRENT_*') { $limits.Add('ClassificationBreakdownNotApplicable') }
        $row=[pscustomobject][ordered]@{
            SchemaVersion='1.0';CommunicationChannel=$r.CommunicationChannel;SourceMode=$r.SourceMode;InstanceId=$r.InstanceId
            PeriodStartUtc=$r.PeriodStartUtc;PeriodEndUtc=$r.PeriodEndUtc;BusinessTimeZone=$r.BusinessTimeZone;TimeBasis=$r.TimeBasis
            MetricId=$r.MetricId;MetricVersion=$r.MetricVersion;Unit=$r.Unit;MetricNumerator=$numerator;MetricDenominator=$denominator;MetricValue=$value;ValueStatus=$status
            SourceLineage=@([pscustomobject]@{AdapterId=$r.SourceAdapterId;AdapterVersion=$r.SourceAdapterVersion})
            CoverageStatus='Unknown';CoverageRate=$null;CoverageReferenceId=$null;PeriodStatus='Provisional';CompletenessStatus=$completeness;EvidenceType='Synthetic'
            ClassificationVersion=$ctx.Versions[$r.ConfigurationVersion];PolicyVersion=$r.PolicyVersion;ConfigurationVersion=$r.ConfigurationVersion;ChannelProfileVersion=$r.ChannelProfileVersion
            ClassificationMethodBreakdown=[pscustomobject]$methods;AiStatus='Disabled';AiQualityStatus='NotEvaluated';AiQualityEvaluationRef=$null
            Revision=$g.Revision;SharingScope='Personal';GeneratedAtUtc=$GeneratedAtUtc;LimitationCodes=$limits.ToArray()
        }
        if ($g.ValidatedRevision -ne $g.Revision -or -not [string]::Equals($GeneratedAtUtc,$g.ValidatedAt,[StringComparison]::Ordinal)) {
            $pending.Add($row)
            # O contexto é exclusivo e será descartado se qualquer linha ou a confirmação falhar.
            $g.ValidatedRevision=$g.Revision
            $g.ValidatedAt=$GeneratedAtUtc
        } else { $tx.ReusedOutput++ }
        if ($pending.Count -eq 128 -or ($pending.Count -gt 0 -and $i -eq $keys.Count-1)) {
            if ($timers) { $timers.OutputValidation.Start() }
            if (-not (& $validate -Contract ConsolidatedMetric -MetricRows $pending.ToArray()).IsValid) { throw 'OUTPUT_CONTRACT' }
            if ($timers) { $timers.OutputValidation.Stop() }
            $tx.ValidatedOutput+=$pending.Count
            $pending.Clear()
        }
        $out.Add($row)
    }
    return ,$out.ToArray()
}

function Resolve-TfiConsolidationBatch {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$MetricResults=@(),
        [AllowNull()][string]$StateJson=$null,
        [Parameter(Mandatory=$true)][string]$GeneratedAtUtc,
        [ValidateRange(1,512)][int]$MaxEnvelopes=512,
        [ref]$Telemetry
    )
    $ErrorActionPreference='Stop'
    $tx=@{Failure='TFI_CON_INPUT';Accepted=0;Replays=0;Rejected=0;ReusedOutput=0;ValidatedOutput=0}
    $timers=$null
    $warm=$false
    $confirmedBytes=$null
    $rehydrated=0
    if ($null -ne $Telemetry) {
        $timers=[ordered]@{}
        foreach ($name in 'Total','Initialization','Rehydration','Rebuild','Application','Semantics','Identity','Contract','Retraction','Accumulators','Materialization','OutputValidation','Serialization','Replay') {
            $timers[$name]=[Diagnostics.Stopwatch]::new()
        }
        $timers.Total.Start()
        $timers.Initialization.Start()
        $process=$null
        $cpu=$null
        try {
            $process=[Diagnostics.Process]::GetCurrentProcess()
            $cpu=$process.TotalProcessorTime
        } catch { $cpu=$null }
    }
    try {
        $null=ConvertTo-TfiConUtc $GeneratedAtUtc
        if ($MetricResults.Count -gt 100) { return (New-TfiConError 'TFI_CON_CAPACITY') }
        $contracts=Import-Module (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -PassThru
        $metricsModule=Import-Module (Join-Path $PSScriptRoot '../TFI.Metrics/TFI.Metrics.psd1') -Scope Local -PassThru
        $readCatalog=$metricsModule.ExportedCommands['Get-TfiMetricCatalog']
        $catalog=& $readCatalog
        if ($catalog.CatalogVersion -cne '1.0' -or $catalog.Definitions.Count -ne 76) { return (New-TfiConError 'TFI_CON_VERSION') }
        $defs=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        foreach ($d in $catalog.Definitions) { $defs.Add($d.Id,$d) }
        $partitionFields=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $lineageFields=$partitionFields+@('PolicyVersion','ConfigurationVersion','ChannelProfileVersion','EventId','EventRevision','PeriodStartUtc','PeriodEndUtc','BusinessTimeZone','TimeBasis')
        $groupFields=$partitionFields+@('PolicyVersion','ConfigurationVersion','ChannelProfileVersion','PeriodStartUtc','PeriodEndUtc','BusinessTimeZone','TimeBasis','MetricId','MetricVersion','Unit')
        $plan=@{Validator=$contracts.ExportedCommands['Test-TfiContract'];Defs=$defs;PartitionFields=$partitionFields;LineageFields=$lineageFields;GroupFields=$groupFields
            DeliveryIds=@($catalog.Definitions | Where-Object Scope -ceq 'DeliveryHistory' | ForEach-Object Id)
            StockIds=@($catalog.Definitions | Where-Object { $_.Id -clike 'REV_*' -or $_.Scope -ceq 'Current' } | ForEach-Object Id)}
        $key=Get-TfiConDependencyKey $catalog $contracts $metricsModule
        $warm=$null -ne $key -and $null -ne $script:confirmed -and
            $script:confirmed.DependencyKey -ceq $key -and
            [string]::Equals($script:confirmed.Context.StateJson,$StateJson,[StringComparison]::Ordinal) -and
            (Test-TfiConTimeZones $script:confirmed.Context.Zones)
        if ($timers) { $timers.Initialization.Stop() }
        if ($warm) {
            # Transferência de posse. Nenhuma saída, exceção ou retorno antecipado
            # poderá tornar os índices em preparação visíveis à próxima chamada.
            $ctx=$script:confirmed.Context
            $script:confirmed=$null
            if ($ctx.Fragments.Count -gt $MaxEnvelopes) { return (New-TfiConError 'TFI_CON_CAPACITY') }
        } else {
            $script:confirmed=$null
            $ctx=New-TfiConContext
            $tx.Failure='TFI_CON_STATE'
            if (-not [string]::IsNullOrEmpty($StateJson)) {
                if ($StateJson.Length -gt 33554432) { return (New-TfiConError 'TFI_CON_CAPACITY') }
                if ($timers) { $timers.Rehydration.Start() }
                $state=ConvertFrom-TfiConJson $StateJson
                if (-not (Test-TfiConShape $state @('StateVersion','CatalogVersion','Envelopes')) -or
                    $state.StateVersion -cnotin @('1.0','1.1','1.2','1.3') -or $state.CatalogVersion -cne '1.0' -or $state.Envelopes -isnot [array]) { throw 'STATE' }
                if ($timers) { $timers.Rehydration.Stop(); $timers.Rebuild.Start() }
                if ($state.Envelopes.Count -gt $MaxEnvelopes) { return (New-TfiConError 'TFI_CON_CAPACITY') }
                foreach ($envelope in $state.Envelopes) {
                    Add-TfiConEnvelope $ctx $plan $tx $envelope $true $MaxEnvelopes $timers
                    $rehydrated++
                }
                $expectedState=if ($ctx.HasH3) {'1.3'} elseif ($ctx.HasH2) {'1.2'} elseif ($ctx.HasH1) {'1.1'} else {'1.0'}
                if ($state.StateVersion -cne $expectedState) { throw 'STATE_VERSION' }
                if ($timers) { $timers.Rebuild.Stop() }
            }
        }
        if ($timers) { $timers.Application.Start() }
        foreach ($envelope in $MetricResults) { Add-TfiConEnvelope $ctx $plan $tx $envelope $false $MaxEnvelopes $timers }
        if ($timers) { $timers.Application.Stop(); $timers.Materialization.Start() }
        $tx.Failure='TFI_CON_OUTPUT'
        $rows=Get-TfiConRows $ctx $GeneratedAtUtc $plan.Validator $timers $tx
        if ($timers) { $timers.Materialization.Stop(); $timers.Serialization.Start() }
        $prefix=if ($ctx.HasH3) {'{"StateVersion":"1.3","CatalogVersion":"1.0","Envelopes":['} elseif ($ctx.HasH2) {'{"StateVersion":"1.2","CatalogVersion":"1.0","Envelopes":['} elseif ($ctx.HasH1) {'{"StateVersion":"1.1","CatalogVersion":"1.0","Envelopes":['} else {'{"StateVersion":"1.0","CatalogVersion":"1.0","Envelopes":['}
        $bytes=$prefix.Length+$ctx.Bytes+2
        if ($bytes -gt 33554432) { return (New-TfiConError 'TFI_CON_CAPACITY') }
        if (-not $warm -or $tx.Accepted -gt 0) {
            $ctx.StateJson=[string]::Concat($prefix,[string]::Join(',',$ctx.Fragments.ToArray()),']}')
        }
        if ($timers) { $timers.Serialization.Stop() }
        $result=[pscustomobject]@{State='Available';NextStateJson=$ctx.StateJson;Metrics=$rows;AcceptedCount=$tx.Accepted;ReplayCount=$tx.Replays;RejectedCount=$tx.Rejected;CurrentMessageCount=$ctx.Active;LogicalIdentityCount=$ctx.Heads.Count;DistinctRevisionCount=$ctx.SeenRevisions.Count;Error=$null}
        if ($null -ne $key) {
            $endKey=Get-TfiConDependencyKey $catalog $contracts $metricsModule
            if ($key -cne $endKey) { throw 'DEPENDENCY_CHANGED' }
            if ($ctx.Reusable) { $script:confirmed=@{Context=$ctx;DependencyKey=$key} }
        }
        $confirmedBytes=$bytes
        return $result
    } catch { return (New-TfiConError $tx.Failure) }
    finally {
        if ($timers) {
            foreach ($watch in $timers.Values) { $watch.Stop() }
            $wall=[ordered]@{}
            foreach ($name in $timers.Keys) { $wall[$name]=$timers[$name].Elapsed.TotalMilliseconds }
            $sample=[ordered]@{Warm=$warm;RebuiltEnvelopes=$rehydrated;StateBytes=$confirmedBytes;ReusedOutputRows=$tx.ReusedOutput;ValidatedOutputRows=$tx.ValidatedOutput
                WallMs=[pscustomobject]$wall;ProcessStatus='Unavailable';ProcessCpuMs=$null
                WorkingSetBytes=$null;PeakWorkingSetBytes=$null}
            try {
                if ($null -ne $cpu) {
                    $process.Refresh()
                    $sample.ProcessCpuMs=($process.TotalProcessorTime-$cpu).TotalMilliseconds
                    $sample.WorkingSetBytes=$process.WorkingSet64
                    $sample.PeakWorkingSetBytes=$process.PeakWorkingSet64
                    $sample.ProcessStatus='Available'
                }
            } catch { $sample.ProcessStatus='Unavailable' }
            finally { if ($null -ne $process) { $process.Dispose() } }
            $Telemetry.Value=[pscustomobject]$sample
        }
    }
}
function Get-TfiConsolidatedMetrics {
    [CmdletBinding()]
    param([AllowNull()][string]$StateJson=$null,[Parameter(Mandatory=$true)][string]$GeneratedAtUtc)
    Resolve-TfiConsolidationBatch -StateJson $StateJson -GeneratedAtUtc $GeneratedAtUtc
}
function New-TfiConProjectionPlan($Catalog) {
    if ($Catalog.CatalogVersion -cne '1.0' -or $Catalog.Definitions.Count -ne 76) { throw 'TFI_CON_VERSION' }
    $contracts=Import-Module (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -PassThru
    $defs=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($definition in $Catalog.Definitions) { $defs.Add($definition.Id,$definition) }
    $partition=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
    $window=@('PeriodStartUtc','PeriodEndUtc','BusinessTimeZone','TimeBasis')
    $versions=@('PolicyVersion','ConfigurationVersion','ChannelProfileVersion')
    return @{
        Validator=$contracts.ExportedCommands['Test-TfiContract'];Defs=$defs;PartitionFields=$partition
        LineageFields=$partition+$versions+@('EventId','EventRevision')+$window
        GroupFields=$partition+$versions+$window+@('MetricId','MetricVersion','Unit')
        DeliveryIds=@($Catalog.Definitions | Where-Object Scope -CEQ 'DeliveryHistory' | ForEach-Object Id)
        StockIds=@($Catalog.Definitions | Where-Object { $_.Id -clike 'REV_*' -or $_.Scope -ceq 'Current' } | ForEach-Object Id)
    }
}

function ConvertTo-TfiConsolidationProjection($Envelope,$Plan,$Integrity) {
    $ErrorActionPreference='Stop'
    # Reutiliza a validação do ENG-09 com um contexto descartável de um envelope.
    # O saldo anterior e suas retrações pertencem à transação da porta durável.
    $ctx=New-TfiConContext
    $i=$Integrity.Decision
    $prior=$Integrity.Previous
    if ($null -ne $prior) {
        $ctx.Heads.Add($i.EventId,[pscustomobject]@{Revision=$prior.EventRevision;Applied=$prior.Applied;Deleted=($prior.EventKind -ceq 'Deleted')})
        if ($prior.Applied) {
            $ctx.Stock.Add($i.EventId,[pscustomobject]@{Revision=$prior.EventRevision;Deleted=($prior.EventKind -ceq 'Deleted');Rows=@()})
        }
    }
    if ($i.Decision -ceq 'Duplicate') {
        $null=$ctx.SeenRevisions.Add((Get-TfiConKey $i @('EventId','EventRevision')))
        if ($i.ReasonCode -ceq 'RepeatedDelivery') { $ctx.Ledger.Add($Envelope.DeliveryId,'VerifiedByIntegrity') }
    }
    $tx=@{Replays=0;Rejected=0;Accepted=0;Failure='TFI_CON_ENVELOPE'}
    try { Add-TfiConEnvelope $ctx $Plan $tx $Envelope $false 1 $null -ProjectionOnly }
    catch { throw $tx.Failure }
    $rows=@(foreach ($r in $Envelope.Contributions) {
        [ordered]@{Id=$r.ContributionId;Metric=$r.MetricId;Version=$r.MetricVersion;Scope=$Plan.Defs[$r.MetricId].Scope
            Unit=$r.Unit;Basis=$r.TimeBasis;Start=$r.PeriodStartUtc;End=$r.PeriodEndUtc;Zone=$r.BusinessTimeZone
            Num=$r.MetricNumerator;Den=$r.MetricDenominator;Status=$r.ValueStatus;Method=$r.Method;Policy=$r.PolicyVersion;Profile=$r.ChannelProfileVersion}
    })
    return ,$rows
}
Export-ModuleMember -Function Resolve-TfiConsolidationBatch,Get-TfiConsolidatedMetrics,New-TfiConProjectionPlan,ConvertTo-TfiConsolidationProjection
