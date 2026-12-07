Set-StrictMode -Version Latest

function ConvertTo-TfiPipelineJson($Value) { ConvertTo-Json -InputObject $Value -Depth 16 -Compress }
function ConvertTo-TfiPipelineUtc($Value) {
    if ($null -eq $Value) { return $null }
    $at=[datetimeoffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal)
    return $at.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Assert-TfiEngineResult($Result) {
    if ($null -ne $Result.Error) {
        if ($Result.Error.Code -cmatch '\ATFI_[A-Z0-9_]+\z') { throw $Result.Error.Code }
        throw 'TFI_PIPELINE_ENGINE'
    }
}

function New-TfiPersistentSession {
    [CmdletBinding()]
    param($Store,[hashtable]$Configuration,$SourcePort,[scriptblock]$ReadBatch,[string]$InitialCursor='',
        $InitialUtc=$null,[hashtable]$PersistencePort)
    $ErrorActionPreference='Stop'
    $engines=@{}
    foreach ($name in @('Collection','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention','Metrics','Consolidation')) {
        $module=Import-Module (Join-Path $PSScriptRoot "../TFI.$name/TFI.$name.psd1") -Scope Local -PassThru
        $engines[$name]=$module.ExportedCommands
    }
    if ($null -eq $PersistencePort) {
        $module=Import-Module (Join-Path $PSScriptRoot '../TFI.Persistence/TFI.Persistence.psd1') -Scope Local -PassThru
        $PersistencePort=@{
            Initialize=$module.ExportedCommands['Initialize-TfiPersistenceInstance']
            State=$module.ExportedCommands['Get-TfiPersistenceState']
            History=$module.ExportedCommands['Get-TfiPersistenceHistory']
            Commit=$module.ExportedCommands['Save-TfiPersistenceBatch']
        }
    }
    $settings=$Configuration.Clone()
    $settings.SourcePort=$SourcePort
    $resolved=& $engines.Configuration['Resolve-TfiConfiguration'] @settings
    Assert-TfiEngineResult $resolved
    $snapshot=ConvertFrom-Json -InputObject $resolved.SnapshotJson
    $catalog=& $engines.Metrics['Get-TfiMetricCatalog']
    $plan=& $engines.Consolidation['New-TfiConProjectionPlan'] $catalog
    $null=& $PersistencePort.Initialize $Store $snapshot.SourceIdentity $InitialCursor $InitialUtc
    [pscustomobject]@{Store=$Store;Port=$PersistencePort;SourcePort=$SourcePort;ReadBatch=$ReadBatch;Engines=$engines
        Snapshot=$snapshot;SnapshotJson=$resolved.SnapshotJson;ProjectionPlan=$plan;CatalogVersion=$catalog.CatalogVersion}
}

# Perfil opt-in de engenharia: apenas agregados numéricos, sem conteúdo de mensagens.
# Cada intervalo é exclusivo; o custo do próprio instrumento fica fora da medição seguinte.
function Complete-TfiPipelineStage([hashtable]$Profile,[string]$Name,[long]$Started) {
    $elapsed=1000.0*([Diagnostics.Stopwatch]::GetTimestamp()-$Started)/[Diagnostics.Stopwatch]::Frequency
    if (-not $Profile.ContainsKey($Name)) {
        $Profile[$Name]=[pscustomobject]@{Count=0L;TotalMs=0.0;MaxMs=0.0}
    }
    $sample=$Profile[$Name]
    $sample.Count++
    $sample.TotalMs+=$elapsed
    $sample.MaxMs=[math]::Max($sample.MaxMs,$elapsed)
    [Diagnostics.Stopwatch]::GetTimestamp()
}

function Invoke-TfiPersistentBatch {
    [CmdletBinding()]
    param($Session,[Parameter(Mandatory)]$ProcessedAtUtc,[ValidateRange(1,100)][int]$BatchSize=7,
        [switch]$AcknowledgeSyntheticGap,[ValidateSet('None','BeforeCommit','AfterCommit')][string]$Fault='None',[hashtable]$StageProfile=$null)
    $ErrorActionPreference='Stop'
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $s=$Session
    $snap=$s.Snapshot
    $id=$snap.SourceIdentity.InstanceId
    if ($null -ne $StageProfile) {$tick=[Diagnostics.Stopwatch]::GetTimestamp()}
    $state=& $s.Port.State $s.Store $id
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'State' $tick}
    if ($null -eq $state) { throw 'TFI_PIPELINE_PARTITION' }
    $read=@{ApplicationConfiguration=$snap.ApplicationConfiguration;ChannelProfile=$snap.ChannelProfile;SourcePort=$s.SourcePort
        ReadBatch=$s.ReadBatch;Cursor=$state.cursor;RequestedBatchSize=[Math]::Min($BatchSize,$s.Store.MaxBatch)}
    $batch=& $s.Engines.Collection['Get-TfiCollectionBatch'] @read
    Assert-TfiEngineResult $batch
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Collection' $tick}
    $next=$batch.NextCursor
    $sourceState=$batch.State
    if ($batch.State -ceq 'Unavailable') {
        if ($AcknowledgeSyntheticGap) { $sourceState='GapAcknowledged' }
        else { $next=$state.cursor }
    }
    $events=$batch.Events
    if ($state.initial_utc) {
        $events=@($events | Where-Object { (ConvertTo-TfiPipelineUtc $_.ObservedAtUtc) -cge $state.initial_utc })
    }
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'SourcePolicy' $tick}
    $changes=@()
    if ($events.Count -gt 0) {
        $normalize=@{SourceEvents=$events;SourceCapabilities=$batch.Capabilities;SnapshotJson=$s.SnapshotJson;ProcessedAtUtc=$ProcessedAtUtc}
        $normalized=& $s.Engines.Normalization['ConvertTo-TfiCanonicalBatch'] @normalize
        Assert-TfiEngineResult $normalized
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Normalization' $tick}
        $changes=@(Get-TfiPersistentChanges $s $state $normalized.Events $StageProfile)
    }
    if ($null -ne $StageProfile) {$tick=[Diagnostics.Stopwatch]::GetTimestamp()}
    $commitWatch=[Diagnostics.Stopwatch]::StartNew()
    $commit=@{Store=$s.Store;Expected=$state;Snapshot=$snap;CatalogVersion=$s.CatalogVersion;Changes=$changes
        NextCursor=$next;SourceState=$sourceState;Coverage=$batch.Capabilities.CoverageStatus;Fault=$Fault}
    $result=& $s.Port.Commit @commit
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Commit' $tick}
    [pscustomobject]@{State=$result.State;Complete=$batch.IsComplete -and $sourceState -cin @('Available','Completed','GapAcknowledged')
        Observations=$changes.Count;Confirmed=$result.Confirmed;Projected=$result.Projected;Generation=$result.Generation
        CriticalMs=$commitWatch.Elapsed.TotalMilliseconds;TotalMs=$clock.Elapsed.TotalMilliseconds}
}

function Get-TfiPersistentChanges($Session,$State,$Events,[hashtable]$StageProfile=$null) {
    $s=$Session
    if ($null -ne $StageProfile) {$tick=[Diagnostics.Stopwatch]::GetTimestamp()}
    $history=& $s.Port.History $s.Store $State.instance $State.generation $Events
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'History' $tick}
    $partition=[ordered]@{}
    foreach ($field in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')) {
        $partition[$field]=$Events[0].$field
    }
    $ledger=ConvertTo-TfiPipelineJson ([ordered]@{StateVersion='1.0';Partition=$partition;Revisions=$history.Revisions})
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'LedgerPreparation' $tick}
    $resolved=& $s.Engines.Integrity['Resolve-TfiIntegrityBatch'] -CanonicalEvents $Events -StateJson $ledger
    Assert-TfiEngineResult $resolved
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Integrity' $tick}
    $existing=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $durable=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($row in $history.Revisions) { $null=$existing.Add($row.EventId+'|'+$row.EventRevision) }
    foreach ($row in (ConvertFrom-Json -InputObject $resolved.NextStateJson).Revisions) {
        foreach ($delivery in $row.DeliveryIds) { $durable.Add($delivery,$row) }
    }
    $context=[pscustomobject]@{FocusState='Inactive';EpisodeId=$null}
    if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'LedgerIndex' $tick}
    for ($index=0;$index -lt $Events.Count;$index++) {
        $e=$Events[$index]
        $decision=$resolved.Decisions[$index]
        if ($decision.Decision.Decision -ceq 'Rejected') { throw ('TFI_PIPELINE_CONFLICT_'+$decision.Decision.ReasonCode) }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'EventDispatch' $tick}
        $analysis=& $s.Engines.MessageAnalysis['Get-TfiMessageAnalysis'] $e $decision $s.SnapshotJson
        Assert-TfiEngineResult $analysis
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'MessageAnalysis' $tick}
        $analysisJson=$null
        if ($null -ne $analysis.Analysis) {
            $a=$analysis.Analysis
            $analysisJson=ConvertTo-TfiPipelineJson ([ordered]@{FormalMention=$a.FormalMention;TextReference=$a.TextReference
                ExclusiveGreeting=$a.ExclusiveGreeting;DemandSignal=$a.DemandSignal})
        }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'AnalysisSerialization' $tick}
        $classification=$null
        if ($analysis.State -ceq 'Available') {
            $classified=& $s.Engines.Classification['Get-TfiMessageClassification'] $analysis.Analysis $e $s.SnapshotJson
            Assert-TfiEngineResult $classified
            $classification=$classified.Classification
        }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Classification' $tick}
        $priorAttention=$null
        if ($history.Attention[$e.EventId].Count -gt 0) {
            $priorAttention=ConvertTo-TfiPipelineJson ([ordered]@{StateVersion='1.0';Records=$history.Attention[$e.EventId]})
        }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'AttentionStatePreparation' $tick}
        $attention=& $s.Engines.Attention['Get-TfiAttentionDecision'] $e $decision $classification $s.SnapshotJson $context $priorAttention
        Assert-TfiEngineResult $attention
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Attention' $tick}
        $attentionRow=$null
        if ($attention.State -cin @('Available','Deleted')) {
            $attentionRow=(ConvertFrom-Json -InputObject $attention.NextStateJson).Records[-1]
            $history.Attention[$e.EventId]+=@($attentionRow)
        }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'AttentionStateMaterialization' $tick}
        $metric=& $s.Engines.Metrics['Get-TfiMetricContributions'] $e $decision $analysis.Analysis $classification $attention.Attention $s.SnapshotJson
        Assert-TfiEngineResult $metric
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'Metrics' $tick}
        $group=if ($e.ConversationKind -ceq 'Group') { $e.ConversationId } else { $null }
        $category=$null; $priority=$null; $method=$null; $classificationVersion=$null
        if ($null -ne $classification) {
            $category=$classification.PrimaryCategory; $priority=$classification.Priority
            $method=$classification.Method; $classificationVersion=$classification.ClassificationVersion
        }
        $h3=$null -ne $s.Snapshot.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.Snapshot.LayerVersions.ProductDefault -ceq 'sem03h3-product-1.0'
        $h2=$h3 -or ($null -ne $s.Snapshot.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.Snapshot.LayerVersions.ProductDefault -ceq 'sem03h2-product-1.0')
        $h1=$h2 -or ($null -ne $s.Snapshot.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.Snapshot.LayerVersions.ProductDefault -ceq 'sem03h1-product-1.0')
        $expectedVersion=if ($h3) {'1.3'} elseif ($h2) {'1.2'} elseif ($h1) {'1.1'} else {'1.0'}
        if ($metric.State -ceq 'Available' -and $h1) {
            if ($null -eq $metric.PSObject.Properties['ClassificationVersion'] -or $metric.ClassificationVersion -cne $expectedVersion -or
                $metric.PrimaryCategory -cne $category -or ($null -ne $classificationVersion -and $classificationVersion -cne $expectedVersion)) { throw 'TFI_PIPELINE_CLASSIFICATION_VERSION' }
        }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'ClassificationVersionCheck' $tick}
        $rows=& $s.Engines.Consolidation['ConvertTo-TfiConsolidationProjection'] $metric $s.ProjectionPlan $decision
        $envelope=ConvertTo-TfiPipelineJson ([ordered]@{Rows=$rows;Previous=$metric.PreviousRevision
            Category=$category;Priority=$priority;Group=$group;Method=$method})
        if ($envelope.Length -gt 50000) { throw 'TFI_PIPELINE_PROJECTION_LIMIT' }
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'ConsolidationEnvelope' $tick}
        $addDelivery=$metric.State -cne 'Replay'
        $revision=$durable[$e.DeliveryId]
        $added=$addDelivery -and $existing.Add($e.EventId+'|'+$e.EventRevision)
        $change=[pscustomobject]@{AddDelivery=$addDelivery;AddRevision=$added;Alert=($null -ne $attentionRow -and $attentionRow.Decision -ceq 'Alert')
            Values=@{event=$e.EventId;revision=$e.EventRevision;delivery=$e.DeliveryId;fingerprint=$revision.Fingerprint
                configuration=$e.ConfigurationVersion;kind=$e.EventKind;conversation=$e.ConversationId;direction=$e.Direction
                conversation_kind=$e.ConversationKind;group_id=$group;applied=$revision.Applied
                occurred=(ConvertTo-TfiPipelineUtc $e.OccurredAtUtc);observed=(ConvertTo-TfiPipelineUtc $e.ObservedAtUtc)
                processed=(ConvertTo-TfiPipelineUtc $e.ProcessedAtUtc);text_status=$e.TextStatus
                decision=$decision.Decision.Decision;reason=$decision.Decision.ReasonCode;envelope=$envelope
                analysis_state=$analysis.State;analysis_json=$analysisJson;category=$category;priority=$priority;method=$method;classification_version=$classificationVersion
                attention_json=if ($null -ne $attentionRow) { ConvertTo-TfiPipelineJson $attentionRow } else { $null } }}
        if ($null -ne $StageProfile) {$tick=Complete-TfiPipelineStage $StageProfile 'ChangeMaterialization' $tick}
        $change
    }
}
Export-ModuleMember -Function New-TfiPersistentSession,Invoke-TfiPersistentBatch
