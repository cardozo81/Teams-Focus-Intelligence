Set-StrictMode -Version Latest

function New-TfiNormalizationFailure([string]$Code,[string]$Path) {
    return [pscustomobject]@{
        State='Error';Events=@()
        Error=[pscustomobject]@{SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Não foi possível normalizar o lote; nenhum evento foi entregue.'}
    }
}
function Test-TfiNormalizationShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $members=@($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($member in $members) {
        if ($member.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $member.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function ConvertTo-TfiNormalizationUtc($Value) {
    if ($Value -is [datetime] -and $Value.Kind -eq [DateTimeKind]::Utc) { return $Value }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,7})?Z\z') { return $null }
    $parsed=[datetimeoffset]::MinValue
    if ([datetimeoffset]::TryParseExact($Value,[string[]]@("yyyy-MM-dd'T'HH:mm:ss'Z'","yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'"),[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)) { return $parsed.UtcDateTime }
    return $null
}
function Format-TfiNormalizationUtc([datetime]$Value) {
    return $Value.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiNormalizationHash([string]$Value) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Value))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function Test-TfiNormalizationSnapshotHash([string]$Json,[string]$Version) {
    if ($Version -cnotmatch '\Acfg-[a-f0-9]{64}\z') { return $false }
    # Reconstituir os dois marcadores do ENG-04 nos bytes lógicos do JSON, sem reserializar números ou datas.
    $needle='"ConfigurationVersion":"'+$Version+'"'
    $marker='"ConfigurationVersion":"pending"'
    $original=$Json.Replace($needle,$marker)
    if (($Json.Length-$original.Length) -ne (2*($needle.Length-$marker.Length))) { return $false }
    return ($Version -ceq ('cfg-'+(Get-TfiNormalizationHash $original)))
}
function ConvertTo-TfiCanonicalBatch {
    [CmdletBinding()]
    param($SourceEvents,$SourceCapabilities,$SnapshotJson,$ProcessedAtUtc)
    $ErrorActionPreference='Stop'
    try {
        if ($SourceEvents -isnot [array] -or $SourceEvents.Rank -ne 1 -or $SourceEvents.Count -lt 1 -or $SourceEvents.Count -gt 1000) {
            return (New-TfiNormalizationFailure 'TFI_NRM_BATCH' '$.SourceEvents')
        }
        if ($SnapshotJson -isnot [string] -or $SnapshotJson.Length -lt 1 -or $SnapshotJson.Length -gt 1048576) {
            return (New-TfiNormalizationFailure 'TFI_NRM_SNAPSHOT' '$.Snapshot')
        }
        $processed=ConvertTo-TfiNormalizationUtc $ProcessedAtUtc
        if ($null -eq $processed) { return (New-TfiNormalizationFailure 'TFI_NRM_TIME' '$.ProcessedAtUtc') }
        try {
            if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
                $snapshot=ConvertFrom-Json -InputObject $SnapshotJson -DateKind String -ErrorAction Stop
            } else { $snapshot=ConvertFrom-Json -InputObject $SnapshotJson -ErrorAction Stop }
        } catch { return (New-TfiNormalizationFailure 'TFI_NRM_SNAPSHOT' '$.Snapshot') }
        if (-not (Test-TfiNormalizationShape $snapshot @('SnapshotVersion','BaseConfigurationVersion','LayerVersions','EffectiveConfiguration','ApplicationConfiguration','ChannelProfile','SourceIdentity','DictionaryDigest','RuleDigest','Terms','Rules')) -or
            $snapshot.SnapshotVersion -isnot [string] -or $snapshot.SnapshotVersion -cne '1.0') {
            return (New-TfiNormalizationFailure 'TFI_NRM_SNAPSHOT' '$.Snapshot')
        }
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        $effective=$snapshot.EffectiveConfiguration; $app=$snapshot.ApplicationConfiguration; $profile=$snapshot.ChannelProfile
        if (-not (TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $effective).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) {
            return (New-TfiNormalizationFailure 'TFI_NRM_CONTRACT' '$.Snapshot')
        }
        if ($effective.ConfigurationVersion -cne $app.ConfigurationVersion -or
            -not (Test-TfiNormalizationSnapshotHash $SnapshotJson $effective.ConfigurationVersion)) {
            return (New-TfiNormalizationFailure 'TFI_NRM_SNAPSHOT' '$.Snapshot')
        }
        if ($effective.CommunicationChannel -cne 'Teams' -or $effective.SourceMode -cne 'Synthetic' -or
            $effective.PolicyVersion -cne 'poc-synthetic-01' -or $effective.RuleVersion -cne '1.0' -or $effective.AiEnabled -or $effective.RealCollectionEnabled -or
            -not $profile.Enabled -or $profile.CommunicationChannel -cne $app.CommunicationChannel -or
            $profile.ChannelProfileVersion -cne $app.ChannelProfileVersion -or $effective.ChannelProfileVersion -cne $app.ChannelProfileVersion -or
            $app.SourceMode -cnotin $profile.AllowedSourceModes -or $profile.GreetingScope -cne 'WholeMessage') {
            return (New-TfiNormalizationFailure 'TFI_NRM_POLICY' '$.Snapshot')
        }
        $start=ConvertTo-TfiNormalizationUtc $effective.EffectiveFromUtc
        $end=ConvertTo-TfiNormalizationUtc $effective.EffectiveUntilUtc
        if ($processed -lt $start -or ($null -ne $end -and $processed -ge $end)) {
            return (New-TfiNormalizationFailure 'TFI_NRM_VIGENCY' '$.ProcessedAtUtc')
        }
        $identity=$snapshot.SourceIdentity
        if (-not (Test-TfiNormalizationShape $identity @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','PortVersion','MaxBatchSize','ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes')) -or
            $identity.PortVersion -isnot [string] -or $identity.PortVersion -cne '1.0' -or
            ($identity.MaxBatchSize -isnot [int] -and $identity.MaxBatchSize -isnot [long]) -or
            $identity.MaxBatchSize -lt 1 -or $identity.MaxBatchSize -gt 1000 -or $app.MaxBatchSize -gt $identity.MaxBatchSize) {
            return (New-TfiNormalizationFailure 'TFI_NRM_SNAPSHOT' '$.Snapshot.SourceIdentity')
        }
        $lineage=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $declared=[ordered]@{SchemaVersion='1.0';Availability='Unknown';CoverageStatus='Unknown'}
        foreach ($name in ($lineage+@('ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes'))) { $declared[$name]=$identity.$name }
        if (-not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value ([pscustomobject]$declared)).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value $SourceCapabilities).IsValid) {
            return (New-TfiNormalizationFailure 'TFI_NRM_CONTRACT' '$.SourceCapabilities')
        }
        $cap=$SourceCapabilities
        if ($identity.CommunicationChannel -cne 'Teams' -or $identity.SourceMode -cne 'Synthetic' -or $identity.ClientSurface -cne 'Synthetic' -or
            $identity.InstanceId -cne $effective.InstanceId -or $identity.RequiresAuthorization -or -not $identity.SupportsResume -or
            $cap.RequiresAuthorization -or -not $cap.SupportsResume -or $cap.Availability -cne 'Available' -or $cap.CoverageStatus -ceq 'Unavailable') {
            return (New-TfiNormalizationFailure 'TFI_NRM_POLICY' '$.SourceCapabilities')
        }
        foreach ($name in $lineage) {
            if ($cap.$name -cne $identity.$name) { return (New-TfiNormalizationFailure 'TFI_NRM_LINEAGE' '$.SourceCapabilities') }
        }
        foreach ($kind in $cap.ObservableEventKinds) {
            if ($kind -cnotin $identity.ObservableEventKinds) { return (New-TfiNormalizationFailure 'TFI_NRM_CAPABILITY' '$.SourceCapabilities') }
        }
        foreach ($field in $cap.SupportedFields) {
            if ($field -cnotin $identity.SupportedFields) { return (New-TfiNormalizationFailure 'TFI_NRM_CAPABILITY' '$.SourceCapabilities') }
        }
        foreach ($field in @('EventId','EventRevision','DeliveryId','EventKind','ObservedAtUtc')) {
            if ($field -cnotin $cap.SupportedFields) { return (New-TfiNormalizationFailure 'TFI_NRM_CAPABILITY' '$.SourceCapabilities') }
        }
        if ($SourceEvents.Count -gt $app.MaxBatchSize) { return (New-TfiNormalizationFailure 'TFI_NRM_BATCH' '$.SourceEvents') }
        $fields=@('SchemaVersion','CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','EventId','EventRevision','DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text')
        $events=[Collections.Generic.List[object]]::new()
        # Prova local por lote, jamais transferida da coleta. Forma, linhagem,
        # capacidades, relógios e CanonicalEvent continuam validados por evento.
        $sourceProof=$false
        if ($SourceEvents.Count -ge 3 -and $SourceEvents.Count -le 100) {
            $proof=TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows $SourceEvents -OrdinaryProof
            if (-not $proof.IsValid -and @($proof.Errors|Where-Object Code -CEQ 'TFI_VALIDATOR').Count) {
                return (New-TfiNormalizationFailure 'TFI_NRM_CONTRACT' '$.SourceEvents')
            }
            $sourceProof=$proof.IsValid
        }
        foreach ($event in $SourceEvents) {
            if (-not (Test-TfiNormalizationShape $event $fields) -or
                (-not $sourceProof -and -not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -Value $event).IsValid)) {
                return (New-TfiNormalizationFailure 'TFI_NRM_CONTRACT' '$.SourceEvents')
            }
            foreach ($name in $lineage) {
                if ($event.$name -cne $identity.$name) { return (New-TfiNormalizationFailure 'TFI_NRM_LINEAGE' '$.SourceEvents') }
            }
            if ($event.EventKind -cnotin $cap.ObservableEventKinds -or $event.ConversationKind -cnotin $profile.SupportedConversationKinds -or
                ($null -ne $event.OccurredAtUtc -and 'OccurredAtUtc' -cnotin $cap.SupportedFields) -or
                ($event.Direction -cne 'Unknown' -and 'Direction' -cnotin $cap.SupportedFields) -or
                ($event.ConversationKind -cne 'Unknown' -and 'ConversationKind' -cnotin $cap.SupportedFields) -or
                ($null -ne $event.ConversationId -and 'ConversationId' -cnotin $cap.SupportedFields) -or
                ($event.FormalMention -cin @('Yes','No') -and 'FormalMention' -cnotin $cap.SupportedFields) -or
                ($event.TextStatus -ceq 'Known' -and ('Text' -cnotin $cap.SupportedFields -or 'TextStatus' -cnotin $cap.SupportedFields))) {
                return (New-TfiNormalizationFailure 'TFI_NRM_CAPABILITY' '$.SourceEvents')
            }
            $observed=ConvertTo-TfiNormalizationUtc $event.ObservedAtUtc
            if ($processed -lt $observed) { return (New-TfiNormalizationFailure 'TFI_NRM_TIME' '$.ProcessedAtUtc') }
            $row=[ordered]@{}
            foreach ($field in $fields) {
                $value=$event.$field
                if ($field -cin @('OccurredAtUtc','ObservedAtUtc') -and $value -is [datetime]) { $value=Format-TfiNormalizationUtc $value }
                $row[$field]=$value
            }
            $row.PolicyVersion=$effective.PolicyVersion
            $row.ConfigurationVersion=$effective.ConfigurationVersion
            $row.ChannelProfileVersion=$effective.ChannelProfileVersion
            $row.ProcessedAtUtc=Format-TfiNormalizationUtc $processed
            $canonical=[pscustomobject]$row
            if (-not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $canonical).IsValid) {
                return (New-TfiNormalizationFailure 'TFI_NRM_CONTRACT' '$.CanonicalEvents')
            }
            $events.Add($canonical)
        }
        return [pscustomobject]@{State='Available';Events=$events.ToArray();Error=$null}
    } catch { return (New-TfiNormalizationFailure 'TFI_NRM_INTERNAL' '$') }
}
Export-ModuleMember -Function ConvertTo-TfiCanonicalBatch
