function Invoke-TfiPersistenceProjection {
    [CmdletBinding()]
    param($Store,[string]$Instance,[ValidateRange(1,100)][int]$Limit=7,
        [ValidateSet('None','BeforeCommit','AfterCommit')][string]$Fault='None')
    $ErrorActionPreference='Stop'
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    $db=$Store.Connection
    $elapsed=[Diagnostics.Stopwatch]::StartNew()
    $tx=Begin-TfiDbTransaction $db $true
    try {
        $p=@{instance=$Instance;limit=[Math]::Min($Limit,$Store.MaxBatch)}
        $state=Invoke-TfiSql $db 'SELECT confirmed,projected FROM channel_instance WHERE instance=@instance' $p Row $tx
        if ($null -eq $state) { throw 'TFI_DB_PARTITION' }
        $work=Invoke-TfiSql $db 'SELECT * FROM projection_work WHERE instance=@instance ORDER BY seq LIMIT @limit' $p Rows $tx
        $frontier=[long]$state.projected
        if ($work.Count -eq 0) {
            if ($frontier -ne $state.confirmed) { throw 'TFI_DB_PROJECTION_CHAIN' }
            return [pscustomobject]@{Processed=0;Projected=$frontier;Backlog=0;Milliseconds=$elapsed.Elapsed.TotalMilliseconds;MaxDelayMs=0.0}
        }
        Assert-TfiCapacity $Store
        $delay=0.0
        foreach ($item in $work) {
            if ($item.seq -ne $frontier+1 -or $item.seq -gt $state.confirmed) { throw 'TFI_DB_PROJECTION_CHAIN' }
            $op=ConvertFrom-Json -InputObject $item.envelope
            $entry=Invoke-TfiSql $db @'
SELECT o.event,o.revision,o.configuration,c.catalog FROM observation o JOIN config_version c USING(instance,configuration)
WHERE o.instance=@instance AND o.seq=@seq
'@ @{instance=$Instance;seq=$item.seq} Row $tx
            $params=@{instance=$Instance;seq=$item.seq;event=$entry.event;rev=$entry.revision
                previous=$op.Previous;payload=$item.envelope;configuration=$entry.configuration;catalog=$entry.catalog
                category=$op.Category;priority=$op.Priority;group=$op.Group;method=$op.Method}
            if ($null -ne $op.Previous) {
                $active=Invoke-TfiSql $db @'
SELECT count(*) FROM contribution WHERE instance=@instance AND event=@event AND revision=@previous AND scope='Current' AND active=1
'@ $params Scalar $tx
                if ($active -eq 0) { throw 'TFI_DB_PROJECTION_PREVIOUS' }
                Invoke-TfiSql $db @'
WITH prior AS (
 SELECT bucket,detail_bucket,numerator,denominator,status,classification_method
 FROM contribution WHERE instance=@instance AND event=@event AND revision=@previous AND scope='Current' AND active=1
), delta AS (
 SELECT bucket AS key,* FROM prior UNION ALL SELECT detail_bucket AS key,* FROM prior
)
UPDATE accumulator AS a SET population=population-1,
 observed=observed-(d.status='Observed'),unknown=unknown-(d.status='Unknown'),
 unavailable=unavailable-(d.status='Unavailable'),numerator=a.numerator-coalesce(d.numerator,0),
 denominator=a.denominator-coalesce(d.denominator,0),
 rules_only=rules_only-coalesce(d.classification_method='RulesOnly',0),
 inconclusive=inconclusive-coalesce(d.classification_method='Inconclusive',0),revision=a.revision+1
FROM delta d WHERE a.instance=@instance AND a.bucket=d.key
'@ $params Exec $tx
                Invoke-TfiSql $db @'
UPDATE contribution SET active=0 WHERE instance=@instance AND event=@event AND revision=@previous AND scope='Current' AND active=1
'@ $params Exec $tx
            }
            if ($op.Rows.Count -gt 0) {
                Add-TfiProjectionRows $db $params $tx
            }
            Invoke-TfiSql $db 'DELETE FROM projection_work WHERE instance=@instance AND seq=@seq' $params Exec $tx
            $frontier=$item.seq
            $delay=[Math]::Max($delay,([datetimeoffset]::UtcNow-[datetimeoffset]::Parse($item.committed_utc)).TotalMilliseconds)
        }
        Invoke-TfiSql $db 'UPDATE channel_instance SET projected=@seq WHERE instance=@instance' @{instance=$Instance;seq=$frontier} Exec $tx
        if ($Fault -ceq 'BeforeCommit') { throw 'TFI_DB_PROJECTION_BEFORE_COMMIT' }
        $tx.Commit()
        if ($Fault -ceq 'AfterCommit') { throw 'TFI_DB_PROJECTION_AFTER_COMMIT' }
        return [pscustomobject]@{Processed=$work.Count;Projected=$frontier;Backlog=$state.confirmed-$frontier
            Milliseconds=$elapsed.Elapsed.TotalMilliseconds;MaxDelayMs=$delay}
    } finally { $tx.Dispose() }
}
function Add-TfiProjectionRows($Db,[hashtable]$Params,$Tx) {
    # Materializa dimensões do catálogo e recortes derivados em chaves distintas.
    $rowSet=@'
WITH rows AS (
 SELECT value->>'$.Id' AS id,value->>'$.Metric' AS metric,value->>'$.Version' AS metric_version,
    value->>'$.Scope' AS scope,value->>'$.Unit' AS unit,value->>'$.Basis' AS basis,
    value->>'$.Start' AS first_utc,value->>'$.End' AS last_utc,value->>'$.Zone' AS zone,
    value->>'$.Num' AS num,value->>'$.Den' AS den,value->>'$.Status' AS status,
    value->>'$.Method' AS metric_method, value->>'$.Policy' AS policy,value->>'$.Profile' AS profile,
    CASE WHEN value->>'$.Metric' GLOB 'REV_*' OR value->>'$.Metric' GLOB 'CURRENT_*' THEN @method END AS cls_method
 FROM json_each(@payload,'$.Rows')
), keyed AS (
 SELECT *,json_array(0,first_utc,last_utc,zone,basis,metric,metric_version,unit,@configuration,policy,profile,@catalog) AS bucket,
 json_array(1,first_utc,last_utc,zone,basis,metric,metric_version,unit,@configuration,policy,profile,@catalog,@category,@priority,@group,metric_method) AS detail
 FROM rows
)
'@
    Invoke-TfiSql $Db ($rowSet+"
INSERT INTO contribution
SELECT @instance,id,@seq,@event,@rev,scope,bucket,detail,num,den,status,cls_method,1 FROM keyed
") $Params Exec $Tx
    Invoke-TfiSql $Db ($rowSet+"
, groups AS (
 SELECT *,bucket AS key,0 AS detailed FROM keyed
 UNION ALL SELECT *,detail AS key,1 AS detailed FROM keyed
)
INSERT INTO accumulator(instance,bucket,first_utc,last_utc,metric,metric_version,scope,unit,time_basis,zone,
 configuration,policy,profile,catalog,category,priority,group_id,metric_method,detail,population,observed,unknown,unavailable,
 numerator,denominator,rules_only,inconclusive,revision)
SELECT @instance,g.key,first_utc,last_utc,metric,metric_version,scope,unit,basis,zone,
 @configuration,policy,profile,@catalog,CASE WHEN detailed=1 THEN @category END,
 CASE WHEN detailed=1 THEN @priority END,CASE WHEN detailed=1 THEN @group END,CASE WHEN detailed=1 THEN metric_method END,detailed,1,
 status='Observed',status='Unknown',status='Unavailable',coalesce(num,0),coalesce(den,0),
 coalesce(cls_method='RulesOnly',0),coalesce(cls_method='Inconclusive',0),1
FROM groups g WHERE true
ON CONFLICT(instance,bucket) DO UPDATE SET population=population+1,observed=observed+excluded.observed,
 unknown=unknown+excluded.unknown,unavailable=unavailable+excluded.unavailable,numerator=numerator+excluded.numerator,
 denominator=denominator+excluded.denominator,rules_only=rules_only+excluded.rules_only,inconclusive=inconclusive+excluded.inconclusive,
 revision=accumulator.revision+CASE WHEN @previous IS NOT NULL AND EXISTS (
    SELECT 1 FROM contribution c WHERE c.instance=@instance AND c.event=@event AND c.revision=@previous
    AND c.scope='Current' AND (c.bucket=excluded.bucket OR c.detail_bucket=excluded.bucket)
 ) THEN 0 ELSE 1 END
") $Params Exec $Tx
}
function Get-TfiPersistenceIndicators {
    [CmdletBinding()]
    param($Store,[string]$Instance,[string]$Metric,[string]$Group,[string]$Category,[string]$Priority,
        [string]$Scope,[string]$Configuration,[string]$Method,[datetimeoffset]$From,[datetimeoffset]$Until,
        [switch]$Detail,[switch]$SnapshotSummary,[ValidateRange(1,500)][int]$PageSize=100,$PageToken)
    $ErrorActionPreference='Stop'
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    $p=@{instance=$Instance;metric=$null;group=$null;category=$null;priority=$null;scope=$null;configuration=$null
        from=$null;until=$null;method=$null;detail=[int]($Detail -or $Group -or $Category -or $Priority -or $Method)
        floor='';afterMetric='';afterBucket='';limit=$PageSize+1}
    foreach ($field in @('Metric','Group','Category','Priority','Scope','Configuration','Method')) {
        if ($PSBoundParameters.ContainsKey($field)) { $p[$field]=(Get-Variable -Name $field -ValueOnly) }
    }
    if ($p.method -and $p.method -cnotin @('RulesOnly','Inconclusive')) { throw 'TFI_DB_QUERY_METHOD' }
    if ($PSBoundParameters.ContainsKey('From')) { $p.from=Get-TfiUtc $From }
    if ($PSBoundParameters.ContainsKey('Until')) { $p.until=Get-TfiUtc $Until }
    if ($p.from -and $p.until -and $p.from -cge $p.until) { throw 'TFI_DB_QUERY_PERIOD' }
    $queryKey=ConvertTo-TfiDbJson @($p.instance,$p.metric,$p.group,$p.category,$p.priority,$p.scope,$p.configuration,$p.method,$p.from,$p.until,$p.detail)
    $db=$Store.Connection
    $tx=Begin-TfiDbTransaction $db $false
    try {
        $frontier=Invoke-TfiSql $db 'SELECT i.*,d.database_id FROM channel_instance i CROSS JOIN database_identity d WHERE i.instance=@instance' $p Row $tx
        if ($null -eq $frontier) { throw 'TFI_DB_PARTITION' }
        if ($null -ne $PageToken) {
            if ($null -eq $PageToken.PSObject.Properties['DatabaseId'] -or $PageToken.DatabaseId -cne $frontier.database_id -or
                $PageToken.Query -cne $queryKey -or $PageToken.Projected -ne $frontier.projected -or
                $PageToken.Generation -ne $frontier.generation) { throw 'TFI_DB_QUERY_STALE_PAGE' }
            $p.floor=$PageToken.Start; $p.afterMetric=$PageToken.Metric; $p.afterBucket=$PageToken.Bucket
        }
        $rows=Invoke-TfiSql $db @'
SELECT a.*,
 CASE WHEN unknown>0 THEN 'Unknown' WHEN unavailable>0 THEN 'Unavailable'
      WHEN unit='Ratio' AND denominator=0 THEN 'NotApplicable' ELSE 'Observed' END AS value_status,
 CASE WHEN unknown>0 OR unavailable>0 THEN NULL WHEN unit='Ratio' THEN 1.0*numerator/nullif(denominator,0)
      ELSE numerator END AS metric_value,
 CASE WHEN unknown>0 OR unavailable>0 OR (unit='Ratio' AND denominator=0) THEN NULL ELSE numerator END AS metric_numerator,
 CASE WHEN unit='Ratio' AND unknown=0 AND unavailable=0 THEN nullif(denominator,0) END AS metric_denominator,
 CASE WHEN observed>0 AND (unknown>0 OR unavailable>0) THEN 'Partial'
      WHEN unknown=0 AND unavailable>0 THEN 'Unavailable' ELSE 'Unknown' END AS completeness
FROM accumulator a WHERE instance=@instance AND detail=@detail
 AND (first_utc,metric,bucket)>(@floor,@afterMetric,@afterBucket)
 AND (@metric IS NULL OR metric=@metric) AND (@scope IS NULL OR scope=@scope)
 AND (@group IS NULL OR group_id=@group) AND (@category IS NULL OR category=@category)
 AND (@priority IS NULL OR priority=@priority) AND (@configuration IS NULL OR configuration=@configuration)
 AND (@method IS NULL OR metric_method=@method)
 AND (@from IS NULL OR last_utc>@from) AND (@until IS NULL OR first_utc<@until)
ORDER BY first_utc,metric,bucket LIMIT @limit
'@ $p Rows $tx
        $summary=$null; $classificationVersions=@()
        if ($SnapshotSummary -and $null -eq $PageToken) {
            $p.projected=$frontier.projected
            # Uma linha por configuração, somente resultados de revisões já projetadas.
            $versionRows=Invoke-TfiSql $db @'
SELECT r.configuration, min(d.classification_version) AS classification_version,
       count(DISTINCT d.classification_version) AS methods
FROM derived d JOIN revision r USING(instance,event,revision)
WHERE r.instance=@instance AND r.seq<=@projected AND d.classification_version IS NOT NULL
GROUP BY r.configuration ORDER BY r.configuration
'@ $p Rows $tx
            $classificationVersions=@(foreach ($v in $versionRows) {
                if ($v.methods -ne 1 -or $v.classification_version -cnotin @('1.0','1.1','1.2','1.3')) { throw 'TFI_DB_CLASSIFICATION_VERSION' }
                [pscustomobject]@{Configuration=$v.configuration;ClassificationVersion=$v.classification_version}
            })
            $summary=[pscustomobject](Invoke-TfiSql $db @"
SELECT
 (SELECT count(*) FROM observation WHERE instance=@instance AND seq<=@projected) AS Observations,
 (SELECT count(*) FROM delivery WHERE instance=@instance AND seq<=@projected) AS Deliveries,
 (SELECT count(*) FROM revision WHERE instance=@instance AND seq<=@projected) AS Revisions,
 (SELECT count(DISTINCT event) FROM revision WHERE instance=@instance AND seq<=@projected) AS Identities,
 (SELECT count(*) FROM simulated_alert a JOIN revision r USING(instance,event,revision)
  WHERE r.instance=@instance AND r.seq<=@projected) AS SimulatedIntents,
 (SELECT max(observed_utc) FROM observation WHERE instance=@instance AND seq<=@projected) AS LastObservedUtc,
 (SELECT max(processed_utc) FROM observation WHERE instance=@instance AND seq<=@projected) AS LastProcessedUtc,
 (SELECT max(occurred_utc) FROM revision WHERE instance=@instance AND seq<=@projected) AS LastKnownOccurredUtc,
 (SELECT max(at_utc) FROM cursor_transition WHERE instance=@instance) AS LastTransitionUtc
"@ $p Row $tx)
        }
        $pending=Invoke-TfiSql $db 'SELECT committed_utc FROM projection_work WHERE instance=@instance ORDER BY seq LIMIT 1' $p Scalar $tx
        $gaps=Invoke-TfiSql $db "SELECT count(*) FROM cursor_transition WHERE instance=@instance AND source_state='GapAcknowledged'" $p Scalar $tx
        $next=$null
        if ($rows.Count -gt $PageSize) {
            $rows=$rows[0..($PageSize-1)]
            $last=$rows[-1]
            $next=[pscustomobject]@{DatabaseId=$frontier.database_id;Query=$queryKey;Projected=$frontier.projected;Generation=$frontier.generation
                Start=$last.first_utc;Metric=$last.metric;Bucket=$last.bucket}
        }
        $tx.Commit()
        [pscustomobject]@{Channel=$frontier.channel;Instance=$Instance;Adapter=$frontier.adapter;AdapterVersion=$frontier.adapter_version
            DatabaseId=$frontier.database_id;Generation=$frontier.generation;Summary=$summary;ClassificationVersions=$classificationVersions
            Critical=$frontier.confirmed;Analytical=$frontier.projected;Backlog=$frontier.confirmed-$frontier.projected
            SourceAvailability=$frontier.availability;SourceCoverage=$frontier.coverage;AcknowledgedGaps=$gaps;CoverageStatus='Unknown';CoverageRate=$null
            AiStatus='Disabled';AiQualityStatus='NotEvaluated';OldestPendingUtc=$pending
            DelayMs=if ($pending) { ([datetimeoffset]::UtcNow-[datetimeoffset]::Parse($pending)).TotalMilliseconds } else {0.0}
            Rows=@($rows | ForEach-Object { [pscustomobject]$_ });NextPage=$next}
    } finally { $tx.Dispose() }
}
