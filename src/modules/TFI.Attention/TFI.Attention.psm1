Set-StrictMode -Version Latest

# Último estado emitido por esta instância do módulo. A composição continua dona do estado.
$script:attentionCache=$null

function Get-TfiAttentionDependencies($Module) {
    try {
        # Liga a prova ao validador carregado e ao conteúdo efetivo do registro.
        return (& $Module {
            $parts=@(Get-TfiContractCatalogText)
            foreach ($name in 'Test-TfiContract','Get-TfiValidationCatalog','Get-TfiContractCatalogText',
                'Get-TfiMembers','Add-TfiError','Test-TfiNumber','ConvertTo-TfiUtc','Test-TfiNode','Test-TfiInvariants') {
                $parts+=(Get-Item -LiteralPath ("Function:"+$name) -ErrorAction Stop).Definition
            }
            [string]::Join([string][char]0,[string[]]$parts)
        })
    } catch { return $null }
}

function Get-TfiAttentionAlertKey($Row,[string]$Kind,[string]$Id,[string]$Priority) {
    # A identidade e o episódio ocupam espaços distintos. O prefixo de tamanho
    # evita colisões mesmo se um identificador contiver o separador.
    $policy=[string]$Row.PolicyVersion
    $cfg=[string]$Row.ConfigurationVersion
    $profile=[string]$Row.ChannelProfileVersion
    return "$($policy.Length):$policy$($cfg.Length):$cfg$($profile.Length):$profile$Kind$Priority$Id"
}

function Add-TfiAttentionIndex($Cache,$Row) {
    # Somente valores escalares próprios entram nas cabeças. A saída é do chamador.
    $Cache.Heads[$Row.EventId]=[pscustomobject]@{
        EventRevision=$Row.EventRevision;ReasonCode=$Row.ReasonCode;PolicyVersion=$Row.PolicyVersion
        ConfigurationVersion=$Row.ConfigurationVersion;ChannelProfileVersion=$Row.ChannelProfileVersion
    }
    if ($Row.Decision -ceq 'Alert') {
        $null=$Cache.Alerts.Add((Get-TfiAttentionAlertKey $Row 'Event' $Row.EventId $Row.Priority))
        if ($null -ne $Row.EpisodeId) {
            $null=$Cache.Alerts.Add((Get-TfiAttentionAlertKey $Row 'Episode' $Row.EpisodeId $Row.Priority))
        }
    }
    $Cache.Count++
}

function Test-TfiAttentionAlert($Cache,$Event,$Episode,[string]$Priority) {
    foreach ($priorPriority in @('P1','P2')) {
        if ($priorPriority -ceq 'P2' -and $Priority -ceq 'P1') { break }
        if ($Cache.Alerts.Contains((Get-TfiAttentionAlertKey $Event 'Event' $Event.EventId $priorPriority)) -or
            ($null -ne $Episode -and $Cache.Alerts.Contains((Get-TfiAttentionAlertKey $Event 'Episode' $Episode $priorPriority)))) { return $true }
    }
    return $false
}

function Set-TfiAttentionPhase($Sample,[string]$Phase,[ref]$Start) {
    $now=[Diagnostics.Stopwatch]::GetTimestamp()
    $Sample.PhaseMs[$Phase]+=1000.0*($now-$Start.Value)/[Diagnostics.Stopwatch]::Frequency
    $Start.Value=$now
}

function Test-TfiAttentionDependencyStamp($Module,[string]$Expected) {
    return [string]::Equals($Expected,(Get-TfiAttentionDependencies $Module),[StringComparison]::Ordinal)
}

function Test-TfiAttentionShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $members=@($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($m in $members) {
        if ($m.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $m.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Get-TfiAttentionHash([string]$Text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Text))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function ConvertTo-TfiAttentionUtc($Value) {
    if ($Value -is [datetime]) {
        if ($Value.Kind -ne [DateTimeKind]::Utc) { throw 'UTC inválido.' }
        return $Value
    }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,7})?Z\z') { throw 'UTC inválido.' }
    return [datetimeoffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}

function New-TfiAttentionError([string]$Code,[string]$Path) {
    return [pscustomobject]@{State='Error';Attention=$null;NextStateJson=$null;Error=[pscustomobject]@{
        SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Decisão de atenção rejeitada; conservar o estado anterior.'}}
}
function Test-TfiAttentionRecordSemantics($Row) {
    switch -CaseSensitive ($Row.ReasonCode) {
        'ExclusiveProtocol' { return ($Row.Decision -ceq 'Suppress' -and $Row.Priority -ceq 'P4') }
        'SentCommunication' { return ($Row.Decision -ceq 'Suppress') }
        'DirectionUnknown' { return ($Row.Decision -ceq 'Inconclusive') }
        'ClassificationUncertain' { return ($Row.Decision -ceq 'Inconclusive') }
        'UnsupportedPriority' { return ($Row.Decision -ceq 'Inconclusive' -and $Row.Priority -ceq 'P0') }
        'DemandUrgent' { return ($Row.Decision -ceq 'Alert' -and $Row.Priority -ceq 'P1') }
        'DemandRecommended' { return ($Row.Decision -ceq 'Alert' -and $Row.Priority -ceq 'P2') }
        'FocusActive' { return ($Row.Decision -ceq 'Defer' -and $Row.Priority -ceq 'P2') }
        'FocusUnknown' { return ($Row.Decision -ceq 'Defer' -and $Row.Priority -ceq 'P2') }
        'LowPriority' { return ($Row.Decision -ceq 'Defer' -and $Row.Priority -ceq 'P3') }
        'RepeatedAttention' { return ($Row.Decision -ceq 'Suppress' -and $Row.Priority -cin @('P1','P2')) }
        'DeletedRevision' { return ($Row.Decision -ceq 'Suppress' -and $Row.Priority -ceq 'PX' -and $null -eq $Row.EpisodeId -and $Row.EventRevision -ge 2) }
        default { return $false }
    }
}
function Get-TfiAttentionDecision {
    [CmdletBinding()]
    param($CanonicalEvent,$IntegrityRecord,$Classification,$SnapshotJson,$Context,$StateJson=$null,$MaxTrackedRevisions=10000,[ref]$Telemetry)
    $ErrorActionPreference='Stop'
    $sample=$null
    if ($null -ne $Telemetry) {
        $start=[Diagnostics.Stopwatch]::GetTimestamp()
        $phaseStart=$start
        $sample=[ordered]@{Warm=$false;RecordsRebuilt=0;HistoricalValidationsReused=0;ContractValidations=0;EarlierAlertReused=$false;StateBytes=0
            PhaseMs=[ordered]@{InputValidation=0.0;SnapshotValidation=0.0;Dependencies=0.0;Deserialization=0.0;HistoryValidation=0.0
                Indexes=0.0;RevisionAndIdentity=0.0;Decision=0.0;OutputContract=0.0;Serialization=0.0}}
    }
    try {
        $e=$CanonicalEvent; $c=$Classification
        $partition=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $common=@('SchemaVersion')+$partition+@('EventId','EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')
        $eventFields=$common+@('DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text')
        $clsFields=$common+@('ClassificationVersion','PrimaryCategory','SecondaryCategories','Relevance','Urgency','Involvement','Responsibility','ActionRequired','Priority','Method','EvidenceType','HeuristicConfidence','AiStatus','ReasonCodes','LimitationCodes')
        $intFields=$common+@('Decision','ReasonCode')
        $decisionFields=$common+@('EpisodeId','Priority','Decision','ReasonCode')
        $reasons=@('ExclusiveProtocol','SentCommunication','DirectionUnknown','ClassificationUncertain','UnsupportedPriority','DemandUrgent','DemandRecommended','FocusActive','FocusUnknown','LowPriority','RepeatedAttention','DeletedRevision')
        $contractsModule=Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -PassThru -ErrorAction Stop
        $validate=$contractsModule.ExportedCommands['Test-TfiContract']
        if (-not (Test-TfiAttentionShape $e $eventFields) -or -not (& $validate -Contract CanonicalEvent -Value $e).IsValid -or
            -not (Test-TfiAttentionShape $IntegrityRecord @('DeliveryId','Decision','Previous')) -or
            -not (Test-TfiAttentionShape $IntegrityRecord.Decision $intFields) -or
            -not (& $validate -Contract IntegrityDecision -Value $IntegrityRecord.Decision).IsValid) {
            return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Input')
        }
        if ($e.CommunicationChannel -cne 'Teams' -or $e.SourceMode -cne 'Synthetic' -or $e.ClientSurface -cne 'Synthetic' -or $e.PolicyVersion -cne 'poc-synthetic-01') {
            return (New-TfiAttentionError 'TFI_ATN_POLICY' '$.Input')
        }
        $i=$IntegrityRecord.Decision
        if ($IntegrityRecord.DeliveryId -cne $e.DeliveryId) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Integrity') }
        foreach ($name in $common) {
            if ($name -ceq 'ProcessedAtUtc') {
                if ((ConvertTo-TfiAttentionUtc $e.$name) -ne (ConvertTo-TfiAttentionUtc $i.$name)) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Integrity') }
            } elseif ($e.$name -cne $i.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Integrity') }
        }
        if ($MaxTrackedRevisions -isnot [int] -and $MaxTrackedRevisions -isnot [long]) { return (New-TfiAttentionError 'TFI_ATN_LIMIT' '$.State') }
        if ($MaxTrackedRevisions -lt 1 -or $MaxTrackedRevisions -gt 10000) { return (New-TfiAttentionError 'TFI_ATN_LIMIT' '$.State') }
        if (-not (Test-TfiAttentionShape $Context @('FocusState','EpisodeId')) -or $Context.FocusState -isnot [string] -or
            $Context.FocusState -cnotin @('Active','Inactive','Unknown') -or
            ($null -ne $Context.EpisodeId -and ($Context.EpisodeId -isnot [string] -or $Context.EpisodeId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or $null -eq $e.ConversationId))) {
            return (New-TfiAttentionError 'TFI_ATN_CONTEXT' '$.Context')
        }
        if ($sample) { $sample.ContractValidations+=2; Set-TfiAttentionPhase $sample 'InputValidation' ([ref]$phaseStart) }
        # Verificação do snapshot vinculado, sem reanalisar conteúdo ou recalcular classificação.
        if ($SnapshotJson -isnot [string] -or $SnapshotJson.Length -lt 1 -or $SnapshotJson.Length -gt 1048576 -or $e.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z') {
            return (New-TfiAttentionError 'TFI_ATN_SNAPSHOT' '$.Snapshot')
        }
        $needle='"ConfigurationVersion":"'+$e.ConfigurationVersion+'"'; $marker='"ConfigurationVersion":"pending"'
        $original=$SnapshotJson.Replace($needle,$marker)
        if (($SnapshotJson.Length-$original.Length) -ne (2*($needle.Length-$marker.Length)) -or $e.ConfigurationVersion -cne ('cfg-'+(Get-TfiAttentionHash $original))) {
            return (New-TfiAttentionError 'TFI_ATN_SNAPSHOT' '$.Snapshot')
        }
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $s=ConvertFrom-Json -InputObject $SnapshotJson -DateKind String }
        else { $s=ConvertFrom-Json -InputObject $SnapshotJson }
        if (-not (Test-TfiAttentionShape $s @('SnapshotVersion','BaseConfigurationVersion','LayerVersions','EffectiveConfiguration','ApplicationConfiguration','ChannelProfile','SourceIdentity','DictionaryDigest','RuleDigest','Terms','Rules')) -or $s.SnapshotVersion -cne '1.0') { return (New-TfiAttentionError 'TFI_ATN_SNAPSHOT' '$.Snapshot') }
        $cfg=$s.EffectiveConfiguration; $app=$s.ApplicationConfiguration; $profile=$s.ChannelProfile
        if (-not (& $validate -Contract EffectiveConfiguration -Value $cfg).IsValid -or
            -not (& $validate -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (& $validate -Contract ChannelProfile -Value $profile).IsValid) { return (New-TfiAttentionError 'TFI_ATN_SNAPSHOT' '$.Snapshot') }
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','PolicyVersion','ConfigurationVersion','ChannelProfileVersion')) {
            if ($cfg.$name -cne $e.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Snapshot') }
        }
        if (-not (Test-TfiAttentionShape $s.SourceIdentity @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','PortVersion','MaxBatchSize','ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes'))) { return (New-TfiAttentionError 'TFI_ATN_SNAPSHOT' '$.Snapshot.SourceIdentity') }
        foreach ($name in $partition) {
            if ($s.SourceIdentity.$name -cne $e.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Snapshot') }
        }
        if ($cfg.AiEnabled -or $cfg.RealCollectionEnabled -or $app.AiEnabled -or $app.RealCollectionEnabled -or -not $profile.Enabled -or
            $cfg.RuleVersion -cne '1.0' -or $profile.CommunicationChannel -cne 'Teams' -or 'Synthetic' -cnotin $profile.AllowedSourceModes -or $profile.GreetingScope -cne 'WholeMessage' -or $s.SourceIdentity.PortVersion -cne '1.0' -or
            $s.SourceIdentity.ReadOnly -isnot [bool] -or $s.SourceIdentity.RequiresAuthorization -isnot [bool] -or $profile.ChannelProfileVersion -cne $e.ChannelProfileVersion -or $s.SourceIdentity.ReadOnly -ne $true -or
            $s.SourceIdentity.RequiresAuthorization -ne $false) { return (New-TfiAttentionError 'TFI_ATN_POLICY' '$.Snapshot') }
        foreach ($name in @('CommunicationChannel','SourceMode','ConfigurationVersion','ChannelProfileVersion')) {
            if ($app.$name -cne $e.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Snapshot') }
        }
        $at=ConvertTo-TfiAttentionUtc $e.ProcessedAtUtc
        if ($at -lt (ConvertTo-TfiAttentionUtc $e.ObservedAtUtc) -or $at -lt (ConvertTo-TfiAttentionUtc $cfg.EffectiveFromUtc) -or
            ($null -ne $cfg.EffectiveUntilUtc -and $at -ge (ConvertTo-TfiAttentionUtc $cfg.EffectiveUntilUtc))) {
            return (New-TfiAttentionError 'TFI_ATN_VIGENCY' '$.Input')
        }
        if ($sample) { $sample.ContractValidations+=3; Set-TfiAttentionPhase $sample 'SnapshotValidation' ([ref]$phaseStart) }
        $stamp=Get-TfiAttentionDependencies $contractsModule
        $contextKey=ConvertTo-Json -InputObject @($partition | ForEach-Object { $e.$_ }) -Compress
        $cache=$script:attentionCache
        $warm=$null -ne $cache -and $null -ne $stamp -and [object]::ReferenceEquals($cache.ContractsModule,$contractsModule) -and
            [string]::Equals($cache.DependencyStamp,$stamp,[StringComparison]::Ordinal) -and
            [string]::Equals($cache.Partition,$contextKey,[StringComparison]::Ordinal) -and
            [string]::Equals($cache.SnapshotJson,$SnapshotJson,[StringComparison]::Ordinal) -and
            $StateJson -is [string] -and [string]::Equals($cache.StateJson,$StateJson,[StringComparison]::Ordinal)
        if ($sample) { $sample.Warm=$warm; Set-TfiAttentionPhase $sample 'Dependencies' ([ref]$phaseStart) }
        if (-not $warm) {
            $cache=[pscustomobject]@{
                ContractsModule=$contractsModule;DependencyStamp=$stamp;Partition=$contextKey;SnapshotJson=$SnapshotJson
                Heads=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
                Alerts=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);Count=0
                StateJson=$null;Records=$null
            }
        }
        $heads=$cache.Heads
        $records=$cache.Records
        if ($warm) {
            if ($cache.Count -gt $MaxTrackedRevisions) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
            if ($sample) { $sample.HistoricalValidationsReused=$cache.Count }
        } elseif ($null -ne $StateJson) {
            $records=[Collections.Generic.List[object]]::new()
            if ($StateJson -isnot [string] -or $StateJson.Length -lt 1 -or $StateJson.Length -gt 16777216) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
            if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $state=ConvertFrom-Json -InputObject $StateJson -DateKind String }
            else { $state=ConvertFrom-Json -InputObject $StateJson }
            if (-not (Test-TfiAttentionShape $state @('StateVersion','Records')) -or $state.StateVersion -cne '1.0' -or
                $state.Records -isnot [array] -or $state.Records.Rank -ne 1 -or $state.Records.Count -gt $MaxTrackedRevisions) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
            if ($sample) { Set-TfiAttentionPhase $sample 'Deserialization' ([ref]$phaseStart) }
            foreach ($r in $state.Records) {
                if ($sample) { $sample.ContractValidations++ }
                if (-not (Test-TfiAttentionShape $r $decisionFields) -or -not (& $validate -Contract AttentionDecision -Value $r).IsValid -or
                    $r.ReasonCode -cnotin $reasons -or $r.PolicyVersion -cne 'poc-synthetic-01' -or $r.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z' -or
                    ($null -ne $r.EpisodeId -and $r.EpisodeId -cnotmatch '\Aep-[a-f0-9]{64}\z') -or
                    -not (Test-TfiAttentionRecordSemantics $r)) {
                    return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State')
                }
                foreach ($name in $partition) {
                    if ($r.$name -cne $e.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.State') }
                }
                if ($heads.ContainsKey($r.EventId)) {
                    if ($r.EventRevision -le $heads[$r.EventId].EventRevision -or $heads[$r.EventId].ReasonCode -ceq 'DeletedRevision') {
                        return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State')
                    }
                } elseif ($r.EventRevision -ne 1) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
                if ($sample) { Set-TfiAttentionPhase $sample 'HistoryValidation' ([ref]$phaseStart) }
                Add-TfiAttentionIndex $cache $r
                $records.Add($r)
                if ($sample) { $sample.RecordsRebuilt++; Set-TfiAttentionPhase $sample 'Indexes' ([ref]$phaseStart) }
            }
        }
        if ($sample) {
            $sample.StateBytes=if ($null -eq $StateJson) { 0 } else { [Text.Encoding]::UTF8.GetByteCount($StateJson) }
        }
        $unchanged=$null
        if ($i.Decision -ceq 'Duplicate') {
            if ($null -ne $c) { return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Classification') }
            if ($i.ReasonCode -cnotin @('RepeatedDelivery','RepeatedRevision','StaleRevision')) { return (New-TfiAttentionError 'TFI_ATN_INTEGRITY' '$.Integrity') }
            $prior=$IntegrityRecord.Previous
            if (-not (Test-TfiAttentionShape $prior @('EventRevision','EventKind','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','Applied')) -or $prior.Applied -isnot [bool]) { return (New-TfiAttentionError 'TFI_ATN_INTEGRITY' '$.Integrity') }
            if ($prior.Applied) {
                if (-not $heads.ContainsKey($e.EventId)) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
                foreach ($name in @('EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion')) {
                    if ($prior.$name -cne $heads[$e.EventId].$name) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
                }
            }
            $unchanged=[pscustomobject]@{State='Duplicate';Attention=$null;NextStateJson=$StateJson;Error=$null}
        }
        elseif ($i.Decision -cin @('Rejected','Inconclusive')) {
            if ($null -ne $c) { return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Classification') }
            if (($i.Decision -ceq 'Rejected' -and $i.ReasonCode -cnotin @('InvalidRevisionKind','DeliveryConflict','RevisionConflict','IdentityConflict','AfterDeletion')) -or
                ($i.Decision -ceq 'Inconclusive' -and $i.ReasonCode -cnotin @('MissingBaseline','UnseenStaleRevision'))) {
                return (New-TfiAttentionError 'TFI_ATN_INTEGRITY' '$.Integrity')
            }
            $unchanged=[pscustomobject]@{State=$i.Decision;Attention=$null;NextStateJson=$StateJson;Error=$null}
        }
        if ($null -ne $unchanged) {
            if ($sample) { Set-TfiAttentionPhase $sample 'RevisionAndIdentity' ([ref]$phaseStart) }
            if ($null -ne $stamp -and -not (Test-TfiAttentionDependencyStamp $contractsModule $stamp)) {
                $script:attentionCache=$null
                return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State')
            }
            if (-not $warm -and $null -ne $StateJson -and $null -ne $stamp) {
                $cache.StateJson=$StateJson
                $cache.Records=$records
                $script:attentionCache=$cache
            }
            if ($sample) { Set-TfiAttentionPhase $sample 'Dependencies' ([ref]$phaseStart) }
            return $unchanged
        }
        if ($i.Decision -cnotin @('Accepted','Correction')) { return (New-TfiAttentionError 'TFI_ATN_INTEGRITY' '$.Integrity') }
        if ($i.Decision -ceq 'Accepted') {
            if ($e.EventKind -cne 'Created' -or $e.EventRevision -ne 1 -or $i.ReasonCode -cne 'NewEvent' -or $heads.ContainsKey($e.EventId) -or $null -ne $IntegrityRecord.Previous) {
                return (New-TfiAttentionError 'TFI_ATN_STATE' '$.Integrity')
            }
        } else {
            $previous=$IntegrityRecord.Previous
            if ($e.EventKind -cnotin @('Edited','Deleted') -or -not $heads.ContainsKey($e.EventId) -or
                -not (Test-TfiAttentionShape $previous @('EventRevision','EventKind','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','Applied')) -or
                $previous.Applied -isnot [bool] -or -not $previous.Applied -or $previous.EventKind -cnotin @('Created','Edited') -or
                $heads[$e.EventId].ReasonCode -ceq 'DeletedRevision' -or $e.EventRevision -le $heads[$e.EventId].EventRevision) {
                return (New-TfiAttentionError 'TFI_ATN_STATE' '$.Integrity')
            }
            $expectedReason=if ($e.EventKind -ceq 'Edited') {'EditedRevision'} else {'DeletedRevision'}
            if ($e.EventRevision -gt ($previous.EventRevision+1)) { $expectedReason+='Gap' }
            if ($i.ReasonCode -cne $expectedReason) { return (New-TfiAttentionError 'TFI_ATN_INTEGRITY' '$.Integrity') }
            foreach ($name in @('EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion')) {
                if ($previous.$name -cne $heads[$e.EventId].$name) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.Integrity') }
            }
        }
        if ($cache.Count -ge $MaxTrackedRevisions) { return (New-TfiAttentionError 'TFI_ATN_LIMIT' '$.State') }
        if ($sample) { Set-TfiAttentionPhase $sample 'RevisionAndIdentity' ([ref]$phaseStart) }
        $episode=$null
        if ($null -ne $Context.EpisodeId) {
            $parts=@($partition | ForEach-Object { $e.$_ })+@($e.ConversationId,$e.PolicyVersion,$e.ConfigurationVersion,$e.ChannelProfileVersion,$Context.EpisodeId)
            $episode='ep-'+(Get-TfiAttentionHash (ConvertTo-Json -InputObject $parts -Compress))
        }
        $priority='PX'; $decision='Inconclusive'; $reason='ClassificationUncertain'
        if ($e.EventKind -ceq 'Deleted') {
            if ($null -ne $c) { return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Classification') }
            $decision='Suppress'; $reason='DeletedRevision'; $episode=$null
        } else {
            if ($sample) { $sample.ContractValidations++ }
            if (-not (Test-TfiAttentionShape $c $clsFields) -or -not (& $validate -Contract ClassificationResult -Value $c).IsValid) {
                return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Classification')
            }
            foreach ($name in $common) {
                if ($name -ceq 'ProcessedAtUtc') {
                    if ((ConvertTo-TfiAttentionUtc $c.$name) -ne $at) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Classification') }
                } elseif ($c.$name -cne $e.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Classification') }
            }
            $h3=$null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h3-product-1.0'
            $h2=$h3 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h2-product-1.0')
            $h1=$h2 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h1-product-1.0')
            $expectedVersion=if ($h3) {'1.3'} elseif ($h2) {'1.2'} elseif ($h1) {'1.1'} else {'1.0'}
            $expectedRule=if ($h3) {'ClassificationRulesV1_3'} elseif ($h2) {'ClassificationRulesV1_2'} elseif ($h1) {'ClassificationRulesV1_1'} else {'ClassificationRulesV1'}
            $proofMap=@{ExclusiveThanks='ExclusiveThanksProven';ExclusiveFarewell='ExclusiveFarewellProven';SimpleAcknowledgment='SimpleAcknowledgmentProven'}
            $detectedMap=@{ExclusiveThanks='ThanksDetected';ExclusiveFarewell='FarewellDetected';SimpleAcknowledgment='AcknowledgmentDetected'}
            if ($c.ClassificationVersion -cne $expectedVersion -or $c.AiStatus -cne 'Disabled' -or $c.Responsibility -cne 'Unknown' -or $c.Method -cnotin @('RulesOnly','Inconclusive') -or $expectedRule -cnotin $c.ReasonCodes) {
                return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification')
            }
            $contentMap=@{Informational='InformationalProven';Mixed='MixedProven';Social='SocialProven';NonWork='NonWorkProven'}
            $allowed=@('ExclusiveGreeting','OperationalDemand','Inconclusive','ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment')
            if ($h3) { $allowed+=@('Informational','Mixed','Social','NonWork') }
            if ($h1 -and ($c.PrimaryCategory -cnotin $allowed -or
                'ClassificationRulesV1' -cin $c.ReasonCodes -or 'LexicalMethodV1' -cin $c.ReasonCodes)) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            if (($h2 -and ('ClassificationRulesV1_1' -cin $c.ReasonCodes -or 'LexicalMethodV1_1' -cin $c.ReasonCodes -or (-not $h3 -and 'LexicalMethodV1_2' -cnotin $c.ReasonCodes))) -or
                (-not $h2 -and ('ClassificationRulesV1_2' -cin $c.ReasonCodes -or 'LexicalMethodV1_2' -cin $c.ReasonCodes -or 'ImplicitDemandProven' -cin $c.ReasonCodes -or 'DemandOptionalAmbiguous' -cin $c.LimitationCodes)) -or
                ($h2 -and $c.PrimaryCategory -ceq 'OperationalDemand' -and ('DemandOptionalAmbiguous' -cin $c.LimitationCodes -or
                    ('ImplicitDemandProven' -cin $c.ReasonCodes -and ($e.ConversationKind -cne 'Direct' -or $e.Direction -cnotin @('Received','Sent') -or $e.FormalMention -cne 'No'))))) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            $h3Codes=@('InformationalProven','MixedProven','SocialProven','NonWorkProven')+@('LexicalMethodV1_3','ClassificationRulesV1_3','IndependentDemandProven')
            if ((-not $h3 -and @($c.ReasonCodes | Where-Object { $_ -cin $h3Codes }).Count -gt 0) -or
                ($h3 -and ('LexicalMethodV1_3' -cnotin $c.ReasonCodes -or 'LexicalMethodV1_2' -cin $c.ReasonCodes -or 'ClassificationRulesV1_2' -cin $c.ReasonCodes))) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            if ($contentMap.ContainsKey($c.PrimaryCategory)) {
                if (-not $h3 -or $contentMap[$c.PrimaryCategory] -cnotin $c.ReasonCodes -or @($contentMap.Values | Where-Object { $_ -cin $c.ReasonCodes }).Count -ne 1 -or
                    @($c.ReasonCodes | Where-Object { $_ -cin @('DemandTermMatched','DemandDetected','UrgencyDetected','PersonalAlias','CollectiveReference','RelevantSubject','TechnicalDetected','ExclusiveThanksProven','ExclusiveFarewellProven','SimpleAcknowledgmentProven','ImplicitDemandProven','IndependentDemandProven') }).Count -gt 0 -or $e.TextStatus -cne 'Known' -or $e.FormalMention -cne 'No' -or $e.Direction -cnotin @('Received','Sent') -or
                    $c.Priority -cne 'PX' -or $c.ActionRequired -cne 'Unknown' -or $c.Method -cne 'RulesOnly' -or 'RuleMatched' -cnotin $c.ReasonCodes -or 'EvidenceConflict' -cin $c.LimitationCodes) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            }
            if ($h3 -and 'IndependentDemandProven' -cin $c.ReasonCodes -and ($c.Urgency -cne 'Unknown' -or $c.Priority -ceq 'P1' -or $e.ConversationKind -cne 'Direct' -or $e.Direction -cnotin @('Received','Sent') -or $e.FormalMention -cne 'No')) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            if (-not $h1 -and $proofMap.ContainsKey($c.PrimaryCategory)) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            $protocolProof=$false
            if ($h1 -and $proofMap.ContainsKey($c.PrimaryCategory)) {
                $detected=$detectedMap[$c.PrimaryCategory]
                $protocolProof=$proofMap[$c.PrimaryCategory] -cin $c.ReasonCodes -and $detected -cin $c.ReasonCodes -and
                    @($proofMap.Values | Where-Object { $_ -cin $c.ReasonCodes }).Count -eq 1 -and
                    @($c.ReasonCodes | Where-Object { $_ -cin (@('DemandDetected','DemandTermMatched','PersonalAlias','CollectiveReference','RelevantSubject','UrgencyDetected','TechnicalDetected')+@(@('GreetingDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected') | Where-Object { $_ -cne $detected })) }).Count -eq 0
                if (-not $protocolProof -or $e.TextStatus -cne 'Known' -or $e.FormalMention -cne 'No' -or $c.Priority -cne 'P4' -or $c.Method -cne 'RulesOnly' -or $c.ActionRequired -cne 'None' -or 'EvidenceConflict' -cin $c.LimitationCodes -or 'RuleMatched' -cnotin $c.ReasonCodes) { return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification') }
            }
            $priority=$c.Priority
            if ($e.Direction -ceq 'Unknown') { $reason='DirectionUnknown' }
            elseif ($e.Direction -ceq 'Sent') { $decision='Suppress'; $reason='SentCommunication' }
            elseif ($c.PrimaryCategory -ceq 'ExclusiveGreeting' -and $c.Priority -ceq 'P4' -and $c.Method -ceq 'RulesOnly' -and $c.ActionRequired -ceq 'None' -and
                $e.TextStatus -ceq 'Known' -and $e.FormalMention -ceq 'No' -and 'NeutralRemainder' -cin $c.ReasonCodes -and 'GreetingDetected' -cin $c.ReasonCodes -and
                'EvidenceConflict' -cnotin $c.LimitationCodes -and 'DirectionReceived' -cin $c.ReasonCodes -and 'RuleMatched' -cin $c.ReasonCodes -and
                @($c.ReasonCodes | Where-Object { $_ -cin @('DemandDetected','DemandTermMatched','PersonalAlias','CollectiveReference','RelevantSubject','UrgencyDetected','TechnicalDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected') }).Count -eq 0) { $decision='Suppress'; $reason='ExclusiveProtocol' }
            elseif ($protocolProof -and 'DirectionReceived' -cin $c.ReasonCodes) { $decision='Suppress'; $reason='ExclusiveProtocol' }
            elseif ($priority -ceq 'P0') { $reason='UnsupportedPriority' }
            elseif ($c.PrimaryCategory -ceq 'OperationalDemand' -and $c.Method -ceq 'RulesOnly' -and $c.ActionRequired -ceq 'Recommended' -and
                $e.TextStatus -ceq 'Known' -and 'DemandDetected' -cin $c.ReasonCodes -and 'RuleMatched' -cin $c.ReasonCodes -and 'DirectionReceived' -cin $c.ReasonCodes -and
                'EvidenceConflict' -cnotin $c.LimitationCodes) {
                if ($priority -ceq 'P1' -and $c.Relevance -ceq 'High' -and $c.Urgency -ceq 'High' -and 'UrgencyDetected' -cin $c.ReasonCodes -and $null -ne $c.HeuristicConfidence -and $c.HeuristicConfidence -ge $cfg.PriorityThreshold) {
                    $decision='Alert'; $reason='DemandUrgent'
                } elseif ($priority -ceq 'P2' -and $null -ne $c.HeuristicConfidence -and $c.HeuristicConfidence -ge $cfg.PriorityThreshold) {
                    if ($Context.FocusState -ceq 'Inactive') { $decision='Alert'; $reason='DemandRecommended' }
                    elseif ($Context.FocusState -ceq 'Active') { $decision='Defer'; $reason='FocusActive' }
                    else { $decision='Defer'; $reason='FocusUnknown' }
                } elseif ($priority -ceq 'P3') { $decision='Defer'; $reason='LowPriority' }
            }
            if ($decision -ceq 'Alert' -and (Test-TfiAttentionAlert $cache $e $episode $priority)) {
                $decision='Suppress'; $reason='RepeatedAttention'
                if ($sample) { $sample.EarlierAlertReused=$true }
            }
        }
        if ($sample) { Set-TfiAttentionPhase $sample 'Decision' ([ref]$phaseStart); $sample.ContractValidations++ }
        $row=[ordered]@{}
        foreach ($name in $common) { $row[$name]=$e.$name }
        $row.ProcessedAtUtc=$at.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $row.EpisodeId=$episode; $row.Priority=$priority; $row.Decision=$decision; $row.ReasonCode=$reason
        $result=[pscustomobject]$row
        if (-not (& $validate -Contract AttentionDecision -Value $result).IsValid) { return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Attention') }
        if ($sample) { Set-TfiAttentionPhase $sample 'OutputContract' ([ref]$phaseStart) }
        if ($warm -and $null -eq $records) {
            # O prefixo veio de nossa própria serialização v1 e é idêntico ao estado fornecido.
            $fragment=ConvertTo-Json -InputObject $result -Depth 8 -Compress
            $next=$StateJson.Substring(0,$StateJson.Length-2)+','+$fragment+']}'
        } else {
            # Na leitura fria, preservar a normalização integral feita pelo caminho anterior.
            $confirmed=if ($null -eq $records) { ,@($result) } else { ,($records.ToArray()+@($result)) }
            $next=ConvertTo-Json -InputObject ([pscustomobject][ordered]@{StateVersion='1.0';Records=$confirmed}) -Depth 8 -Compress
        }
        if ($next.Length -gt 16777216) { return (New-TfiAttentionError 'TFI_ATN_LIMIT' '$.State') }
        if ($sample) { Set-TfiAttentionPhase $sample 'Serialization' ([ref]$phaseStart) }
        if ($null -ne $stamp) {
            if (-not (Test-TfiAttentionDependencyStamp $contractsModule $stamp)) {
                $script:attentionCache=$null
                return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State')
            }
            if ($sample) { Set-TfiAttentionPhase $sample 'Dependencies' ([ref]$phaseStart) }
            # Desvincular antes de alterar índices compartilhados. Uma falha na publicação
            # perde apenas a aceleração. O estado anterior continua com o chamador.
            $script:attentionCache=$null
            Add-TfiAttentionIndex $cache $result
            $cache.StateJson=$next
            $cache.Records=$null
            $script:attentionCache=$cache
            if ($sample) { Set-TfiAttentionPhase $sample 'Indexes' ([ref]$phaseStart) }
        }
        if ($sample) { $sample.StateBytes=[Text.Encoding]::UTF8.GetByteCount($next) }
        if ($e.EventKind -ceq 'Deleted') { return [pscustomobject]@{State='Deleted';Attention=$null;NextStateJson=$next;Error=$null} }
        return [pscustomobject]@{State='Available';Attention=$result;NextStateJson=$next;Error=$null}
    } catch { return (New-TfiAttentionError 'TFI_ATN_INTERNAL' '$') }
    finally {
        if ($sample) {
            $sample.TotalMs=1000.0*([Diagnostics.Stopwatch]::GetTimestamp()-$start)/[Diagnostics.Stopwatch]::Frequency
            $sample.PhaseMs=[pscustomobject]$sample.PhaseMs
            $Telemetry.Value=[pscustomobject]$sample
        }
    }
}
Export-ModuleMember -Function Get-TfiAttentionDecision
