function ConvertTo-TfiDbJson($Value) { ConvertTo-Json -InputObject $Value -Depth 16 -Compress }
function Assert-TfiDbCursor([string]$Cursor) {
    if ($Cursor.Length -gt 2048 -or $Cursor -match '[\x00-\x1f]') { throw 'TFI_DB_CURSOR_FORMAT' }
}
function Get-TfiPersistenceState($Store,[string]$Instance) {
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    Invoke-TfiSql $Store.Connection 'SELECT * FROM channel_instance WHERE instance=@instance' @{instance=$Instance} Row
}
function Initialize-TfiPersistenceInstance($Store,$SourceIdentity,[string]$InitialCursor='', $InitialUtc=$null) {
    $ErrorActionPreference='Stop'
    if ($SourceIdentity.InstanceId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
        $SourceIdentity.CommunicationChannel -cne 'Teams' -or $SourceIdentity.SourceMode -cne 'Synthetic' -or
        $SourceIdentity.ClientSurface -cne 'Synthetic') { throw 'TFI_DB_PARTITION' }
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    $existing=Get-TfiPersistenceState $Store $SourceIdentity.InstanceId
    if ($null -ne $existing) {
        if ($existing.adapter -cne $SourceIdentity.SourceAdapterId -or
            $existing.adapter_version -cne $SourceIdentity.SourceAdapterVersion) { throw 'TFI_DB_PARTITION' }
        return $existing
    }
    Assert-TfiCapacity $Store
    Assert-TfiDbCursor $InitialCursor
    $db=$Store.Connection
    $p=@{instance=$SourceIdentity.InstanceId;adapter=$SourceIdentity.SourceAdapterId
        version=$SourceIdentity.SourceAdapterVersion;cursor=$InitialCursor;utc=(Get-TfiUtc $InitialUtc)}
    $tx=Begin-TfiDbTransaction $db $true
    try {
        Invoke-TfiSql $db @'
INSERT INTO channel_instance(instance,channel,mode,adapter,adapter_version,surface,initial_cursor,initial_utc,cursor)
VALUES(@instance,'Teams','Synthetic',@adapter,@version,'Synthetic',@cursor,@utc,@cursor)
ON CONFLICT(instance) DO NOTHING
'@ $p Exec $tx
        $state=Invoke-TfiSql $db 'SELECT * FROM channel_instance WHERE instance=@instance' $p Row $tx
        if ($state.adapter -cne $p.adapter -or $state.adapter_version -cne $p.version) { throw 'TFI_DB_PARTITION' }
        $tx.Commit()
        return $state
    } finally { $tx.Dispose() }
}
function Get-TfiPersistenceHistory($Store,[string]$Instance,[long]$Generation,[object[]]$Events) {
    $ErrorActionPreference='Stop'
    if ($Store.Closed -or $Events.Count -gt $Store.MaxBatch) { throw 'TFI_DB_BATCH_LIMIT' }
    $db=$Store.Connection
    $tx=Begin-TfiDbTransaction $db $false
    try {
        $found=Invoke-TfiSql $db 'SELECT generation FROM channel_instance WHERE instance=@instance' @{instance=$Instance} Scalar $tx
        if ($null -eq $found -or $found -ne $Generation) { throw 'TFI_DB_CURSOR_CHANGED' }
        $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($event in $Events) {
            $null=$keys.Add($event.EventId)
            $prior=Invoke-TfiSql $db 'SELECT event FROM delivery WHERE instance=@instance AND delivery=@delivery' @{
                instance=$Instance;delivery=$event.DeliveryId} Scalar $tx
            if ($prior) { $null=$keys.Add($prior) }
        }
        $revisions=[Collections.Generic.List[object]]::new()
        $attention=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $deliveryCount=0
        foreach ($key in $keys) {
            $slice=@{instance=$Instance;event=$key;limit=2001}
            $rows=Invoke-TfiSql $db @'
SELECT r.*,c.policy,c.profile FROM revision r JOIN config_version c USING(instance,configuration)
WHERE r.instance=@instance AND r.event=@event ORDER BY r.seq LIMIT @limit
'@ $slice Rows $tx
            $deliveries=Invoke-TfiSql $db @'
SELECT revision,delivery FROM delivery WHERE instance=@instance AND event=@event ORDER BY seq LIMIT @limit
'@ $slice Rows $tx
            $deliveryCount+=$deliveries.Count
            if ($deliveryCount -gt 2000 -or $rows.Count -gt 2000) { throw 'TFI_DB_HISTORY_LIMIT' }
            $byRevision=@{}
            foreach ($delivery in $deliveries) {
                if (-not $byRevision.ContainsKey($delivery.revision)) {
                    $byRevision[$delivery.revision]=[Collections.Generic.List[string]]::new()
                }
                $byRevision[$delivery.revision].Add($delivery.delivery)
            }
            foreach ($row in $rows) {
                $revisions.Add([pscustomobject][ordered]@{
                    EventId=$row.event;EventRevision=$row.revision;Fingerprint=$row.fingerprint;EventKind=$row.kind
                    ConversationId=$row.conversation;Direction=$row.direction;ConversationKind=$row.conversation_kind
                    PolicyVersion=$row.policy;ConfigurationVersion=$row.configuration;ChannelProfileVersion=$row.profile
                    Applied=[bool]$row.applied;DeliveryIds=$byRevision[$row.revision].ToArray()
                })
            }
            $a=Invoke-TfiSql $db 'SELECT attention_json FROM derived WHERE instance=@instance AND event=@event ORDER BY revision LIMIT @limit' $slice Rows $tx
            $attention.Add($key,@($a | ForEach-Object { ConvertFrom-Json -InputObject $_.attention_json }))
        }
        $tx.Commit()
        return [pscustomobject]@{Revisions=$revisions.ToArray();Attention=$attention}
    } finally { $tx.Dispose() }
}
function Save-TfiPersistenceBatch {
    [CmdletBinding()]
    param($Store,$Expected,$Snapshot,[string]$CatalogVersion,[AllowEmptyCollection()][object[]]$Changes,
        [string]$NextCursor,[ValidateSet('Available','Completed','Unavailable','GapAcknowledged')][string]$SourceState,
        [ValidateSet('Known','Partial','Unknown','Unavailable')][string]$Coverage,
        [ValidateSet('None','BeforeCommit','AfterCommit')][string]$Fault='None')
    $ErrorActionPreference='Stop'
    if ($Store.Closed) { throw 'TFI_DB_CLOSED' }
    Assert-TfiDbCursor $NextCursor
    if ($SourceState -cin @('Unavailable','GapAcknowledged') -and $Changes.Count -ne 0) { throw 'TFI_DB_BATCH_STATE' }
    if ($Changes.Count -gt $Store.MaxBatch -or ($Changes.Count -gt 0 -and $Expected.cursor -ceq $NextCursor)) { throw 'TFI_DB_BATCH_LIMIT' }
    $db=$Store.Connection
    $id=@{instance=$Expected.instance}
    $tx=Begin-TfiDbTransaction $db $true
    try {
        $current=Invoke-TfiSql $db 'SELECT * FROM channel_instance WHERE instance=@instance' $id Row $tx
        if ($null -eq $current -or $current.generation -ne $Expected.generation -or $current.cursor -cne $Expected.cursor) { throw 'TFI_DB_CURSOR_CHANGED' }
        if ($current.confirmed-$current.projected+$Changes.Count -gt $Store.MaxBacklog) { throw 'TFI_DB_BACKLOG' }
        if ($SourceState -ceq 'Unavailable' -and $NextCursor -cne $current.cursor) { throw 'TFI_DB_CURSOR_UNAVAILABLE' }
        if ($NextCursor -cne $current.cursor -and
            ($NextCursor -ceq $current.initial_cursor -or (Invoke-TfiSql $db 'SELECT 1 FROM cursor_transition WHERE instance=@instance AND next_cursor=@cursor' @{
                instance=$id.instance;cursor=$NextCursor} Scalar $tx))) { throw 'TFI_DB_CURSOR_CYCLE' }
        $pending=Invoke-TfiSql $db 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar $tx
        $pending+=$Changes.Count
        Assert-TfiCapacity $Store -Admission -Pending $pending
        $now=Get-TfiNow
        if ($Changes.Count -gt 0) {
            $cfg=$Snapshot.EffectiveConfiguration
            $h3=$null -ne $Snapshot.LayerVersions.PSObject.Properties['ProductDefault'] -and $Snapshot.LayerVersions.ProductDefault -ceq 'sem03h3-product-1.0'
            $h2=$h3 -or ($null -ne $Snapshot.LayerVersions.PSObject.Properties['ProductDefault'] -and $Snapshot.LayerVersions.ProductDefault -ceq 'sem03h2-product-1.0')
            $h1=$h2 -or ($null -ne $Snapshot.LayerVersions.PSObject.Properties['ProductDefault'] -and $Snapshot.LayerVersions.ProductDefault -ceq 'sem03h1-product-1.0')
            $version=if ($h3) {'1.3'} elseif ($h2) {'1.2'} elseif ($h1) {'1.1'} else {'1.0'}
            foreach ($change in $Changes) {
                if ($change.Values.configuration -cne $cfg.ConfigurationVersion -or
                    ($null -ne $change.Values.classification_version -and $change.Values.classification_version -cne $version)) { throw 'TFI_DB_CLASSIFICATION_VERSION' }
            }
            # O snapshot vinculado pelo hash é validado pelos motores; evitar varredura histórica a cada chegada.
            # A consulta de resumo confere a unicidade de versão por configuração projetada.
            Invoke-TfiSql $db @'
INSERT INTO config_version VALUES(@instance,@configuration,@policy,@profile,@dictionary,@rule,@zone,@start,@end,@catalog)
ON CONFLICT(instance,configuration) DO NOTHING
'@ @{
                instance=$id.instance;configuration=$cfg.ConfigurationVersion;policy=$cfg.PolicyVersion;profile=$cfg.ChannelProfileVersion
                dictionary=$Snapshot.DictionaryDigest;rule=$Snapshot.RuleDigest;zone=$Snapshot.ApplicationConfiguration.BusinessTimeZone
                start=(Get-TfiUtc $cfg.EffectiveFromUtc);end=(Get-TfiUtc $cfg.EffectiveUntilUtc);catalog=$CatalogVersion} Exec $tx
        }
        $seq=[long]$current.confirmed
        foreach ($change in $Changes) {
            $seq++
            $p=$change.Values.Clone()
            $p.instance=$id.instance; $p.seq=$seq; $p.coverage=$Coverage; $p.committed=$now
            if ($change.AddRevision) {
                Invoke-TfiSql $db 'INSERT INTO logical_event(instance,event) VALUES(@instance,@event) ON CONFLICT(instance,event) DO NOTHING' $p Exec $tx
                Invoke-TfiSql $db @'
INSERT INTO revision VALUES(@instance,@event,@revision,@seq,@fingerprint,@kind,@conversation,@direction,@conversation_kind,
@configuration,@applied,@occurred,@text_status)
'@ $p Exec $tx
                Invoke-TfiSql $db @'
UPDATE logical_event SET head=CASE WHEN head IS NULL OR head<@revision THEN @revision ELSE head END,
group_id=coalesce(group_id,@group_id),direction=coalesce(direction,nullif(@direction,'Unknown')),
conversation_kind=coalesce(conversation_kind,nullif(@conversation_kind,'Unknown'))
WHERE instance=@instance AND event=@event
'@ $p Exec $tx
            }
            if ($change.AddDelivery) {
                Invoke-TfiSql $db 'INSERT INTO delivery VALUES(@instance,@delivery,@event,@revision,@seq)' $p Exec $tx
            }
            Invoke-TfiSql $db @'
INSERT INTO observation VALUES(@instance,@seq,@delivery,@event,@revision,@configuration,@coverage,@observed,@processed,@decision,@reason)
'@ $p Exec $tx
            if ($null -ne $p.attention_json) {
                Invoke-TfiSql $db @'
INSERT INTO derived VALUES(@instance,@event,@revision,@analysis_state,@analysis_json,@category,@priority,@method,@classification_version,'Disabled',@attention_json,@conversation)
'@ $p Exec $tx
                if ($change.Alert) { Invoke-TfiSql $db 'INSERT INTO simulated_alert(instance,event,revision) VALUES(@instance,@event,@revision)' $p Exec $tx }
            }
            Invoke-TfiSql $db 'INSERT INTO projection_work VALUES(@instance,@seq,@committed,@envelope)' $p Exec $tx
        }
        $availability=if ($SourceState -cin @('Unavailable','GapAcknowledged')) {'Unavailable'} else {'Available'}
        $advance=$NextCursor -cne $current.cursor
        $generation=$current.generation+[int]($advance -or $current.availability -cne $availability -or $current.coverage -cne $Coverage)
        $data=@{instance=$id.instance;generation=$generation;confirmed=$seq;cursor=$NextCursor;prior=$current.cursor
            availability=$availability;coverage=$Coverage;at=$now;state=$SourceState}
        if ($advance) {
            Invoke-TfiSql $db 'INSERT INTO cursor_transition VALUES(@instance,@generation,@prior,@cursor,@confirmed,@at,@state)' $data Exec $tx
        }
        Invoke-TfiSql $db @'
UPDATE channel_instance SET cursor=@cursor,generation=@generation,confirmed=@confirmed,coverage=@coverage,availability=@availability
WHERE instance=@instance
'@ $data Exec $tx
        if ($SourceState -cin @('Unavailable','GapAcknowledged') -and $generation -ne $current.generation) {
            Invoke-TfiSql $db "INSERT INTO telemetry(instance,stage,status,at_utc) VALUES(@instance,'Collect',@state,@at)" $data Exec $tx
        }
        Assert-TfiCapacity $Store -Admission -Pending $pending
        if ($Fault -ceq 'BeforeCommit') { throw 'TFI_DB_CRITICAL_BEFORE_COMMIT' }
        $tx.Commit()
        if ($Fault -ceq 'AfterCommit') { throw 'TFI_DB_CRITICAL_AFTER_COMMIT' }
        return [pscustomobject]@{State=$SourceState;Generation=$generation;Confirmed=$seq;Projected=$current.projected;Cursor=$NextCursor}
    } finally { $tx.Dispose() }
}
