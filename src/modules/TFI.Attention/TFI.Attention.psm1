Set-StrictMode -Version Latest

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
    param($CanonicalEvent,$IntegrityRecord,$Classification,$SnapshotJson,$Context,$StateJson=$null,$MaxTrackedRevisions=10000)
    $ErrorActionPreference='Stop'
    try {
        $e=$CanonicalEvent; $c=$Classification
        $partition=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $common=@('SchemaVersion')+$partition+@('EventId','EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')
        $eventFields=$common+@('DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text')
        $clsFields=$common+@('ClassificationVersion','PrimaryCategory','SecondaryCategories','Relevance','Urgency','Involvement','Responsibility','ActionRequired','Priority','Method','EvidenceType','HeuristicConfidence','AiStatus','ReasonCodes','LimitationCodes')
        $intFields=$common+@('Decision','ReasonCode')
        $decisionFields=$common+@('EpisodeId','Priority','Decision','ReasonCode')
        $reasons=@('ExclusiveProtocol','SentCommunication','DirectionUnknown','ClassificationUncertain','UnsupportedPriority','DemandUrgent','DemandRecommended','FocusActive','FocusUnknown','LowPriority','RepeatedAttention','DeletedRevision')
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        if (-not (Test-TfiAttentionShape $e $eventFields) -or -not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $e).IsValid -or
            -not (Test-TfiAttentionShape $IntegrityRecord @('DeliveryId','Decision','Previous')) -or
            -not (Test-TfiAttentionShape $IntegrityRecord.Decision $intFields) -or
            -not (TFI.Contracts\Test-TfiContract -Contract IntegrityDecision -Value $IntegrityRecord.Decision).IsValid) {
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
        if (-not (TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $cfg).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) { return (New-TfiAttentionError 'TFI_ATN_SNAPSHOT' '$.Snapshot') }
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
        $records=[Collections.Generic.List[object]]::new()
        $heads=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        if ($null -ne $StateJson) {
            if ($StateJson -isnot [string] -or $StateJson.Length -lt 1 -or $StateJson.Length -gt 16777216) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
            if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $state=ConvertFrom-Json -InputObject $StateJson -DateKind String }
            else { $state=ConvertFrom-Json -InputObject $StateJson }
            if (-not (Test-TfiAttentionShape $state @('StateVersion','Records')) -or $state.StateVersion -cne '1.0' -or
                $state.Records -isnot [array] -or $state.Records.Rank -ne 1 -or $state.Records.Count -gt $MaxTrackedRevisions) { return (New-TfiAttentionError 'TFI_ATN_STATE' '$.State') }
            foreach ($r in $state.Records) {
                if (-not (Test-TfiAttentionShape $r $decisionFields) -or -not (TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $r).IsValid -or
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
                $heads[$r.EventId]=$r; $records.Add($r)
            }
        }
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
            return [pscustomobject]@{State='Duplicate';Attention=$null;NextStateJson=$StateJson;Error=$null}
        }
        if ($i.Decision -cin @('Rejected','Inconclusive')) {
            if ($null -ne $c) { return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Classification') }
            if (($i.Decision -ceq 'Rejected' -and $i.ReasonCode -cnotin @('InvalidRevisionKind','DeliveryConflict','RevisionConflict','IdentityConflict','AfterDeletion')) -or
                ($i.Decision -ceq 'Inconclusive' -and $i.ReasonCode -cnotin @('MissingBaseline','UnseenStaleRevision'))) {
                return (New-TfiAttentionError 'TFI_ATN_INTEGRITY' '$.Integrity')
            }
            return [pscustomobject]@{State=$i.Decision;Attention=$null;NextStateJson=$StateJson;Error=$null}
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
        if ($records.Count -ge $MaxTrackedRevisions) { return (New-TfiAttentionError 'TFI_ATN_LIMIT' '$.State') }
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
            if (-not (Test-TfiAttentionShape $c $clsFields) -or -not (TFI.Contracts\Test-TfiContract -Contract ClassificationResult -Value $c).IsValid) {
                return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Classification')
            }
            foreach ($name in $common) {
                if ($name -ceq 'ProcessedAtUtc') {
                    if ((ConvertTo-TfiAttentionUtc $c.$name) -ne $at) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Classification') }
                } elseif ($c.$name -cne $e.$name) { return (New-TfiAttentionError 'TFI_ATN_LINEAGE' '$.Classification') }
            }
            if ($c.ClassificationVersion -cne '1.0' -or $c.AiStatus -cne 'Disabled' -or $c.Responsibility -cne 'Unknown' -or $c.Method -cnotin @('RulesOnly','Inconclusive') -or 'ClassificationRulesV1' -cnotin $c.ReasonCodes) {
                return (New-TfiAttentionError 'TFI_ATN_METHOD' '$.Classification')
            }
            $priority=$c.Priority
            if ($e.Direction -ceq 'Unknown') { $reason='DirectionUnknown' }
            elseif ($e.Direction -ceq 'Sent') { $decision='Suppress'; $reason='SentCommunication' }
            elseif ($c.PrimaryCategory -ceq 'ExclusiveGreeting' -and $c.Priority -ceq 'P4' -and $c.Method -ceq 'RulesOnly' -and $c.ActionRequired -ceq 'None' -and
                $e.TextStatus -ceq 'Known' -and $e.FormalMention -ceq 'No' -and 'NeutralRemainder' -cin $c.ReasonCodes -and 'GreetingDetected' -cin $c.ReasonCodes -and
                'EvidenceConflict' -cnotin $c.LimitationCodes -and 'DirectionReceived' -cin $c.ReasonCodes -and 'RuleMatched' -cin $c.ReasonCodes -and
                @($c.ReasonCodes | Where-Object { $_ -cin @('DemandDetected','DemandTermMatched','PersonalAlias','CollectiveReference','RelevantSubject','UrgencyDetected','TechnicalDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected') }).Count -eq 0) { $decision='Suppress'; $reason='ExclusiveProtocol' }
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
            if ($decision -ceq 'Alert') {
                foreach ($r in $records) {
                    $samePolicy=$r.PolicyVersion -ceq $e.PolicyVersion -and $r.ConfigurationVersion -ceq $e.ConfigurationVersion -and $r.ChannelProfileVersion -ceq $e.ChannelProfileVersion
                    $sameEpisode=$null -ne $episode -and $r.EpisodeId -ceq $episode
                    if ($samePolicy -and $r.Decision -ceq 'Alert' -and ($r.EventId -ceq $e.EventId -or $sameEpisode) -and
                        ($r.Priority -ceq 'P1' -or $r.Priority -ceq $priority)) {
                        $decision='Suppress'; $reason='RepeatedAttention'; break
                    }
                }
            }
        }
        $row=[ordered]@{}
        foreach ($name in $common) { $row[$name]=$e.$name }
        $row.ProcessedAtUtc=$at.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $row.EpisodeId=$episode; $row.Priority=$priority; $row.Decision=$decision; $row.ReasonCode=$reason
        $result=[pscustomobject]$row
        if (-not (TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $result).IsValid) { return (New-TfiAttentionError 'TFI_ATN_CONTRACT' '$.Attention') }
        $records.Add($result)
        $next=ConvertTo-Json -InputObject ([pscustomobject][ordered]@{StateVersion='1.0';Records=$records.ToArray()}) -Depth 8 -Compress
        if ($next.Length -gt 16777216) { return (New-TfiAttentionError 'TFI_ATN_LIMIT' '$.State') }
        if ($e.EventKind -ceq 'Deleted') { return [pscustomobject]@{State='Deleted';Attention=$null;NextStateJson=$next;Error=$null} }
        return [pscustomobject]@{State='Available';Attention=$result;NextStateJson=$next;Error=$null}
    } catch { return (New-TfiAttentionError 'TFI_ATN_INTERNAL' '$') }
}
Export-ModuleMember -Function Get-TfiAttentionDecision
