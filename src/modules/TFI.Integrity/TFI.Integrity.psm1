Set-StrictMode -Version Latest

function New-TfiIntegrityFailure([string]$Code,[string]$Path) {
    return [pscustomobject]@{
        State='Error';Decisions=@();NextStateJson=$null
        Error=[pscustomobject]@{SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Lote de integridade rejeitado; conservar o estado anterior.'}
    }
}
function Test-TfiIntegrityShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $members=@($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($member in $members) {
        if ($member.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $member.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Test-TfiIntegrityId($Value) {
    return ($Value -is [string] -and $Value -cmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z')
}
function Test-TfiIntegrityRevision($Value) {
    return (($Value -is [int] -or $Value -is [long]) -and $Value -ge 1 -and $Value -le 9007199254740991)
}
function ConvertTo-TfiIntegrityUtc($Value) {
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime] -and $Value.Kind -eq [DateTimeKind]::Utc) { return $Value.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture) }
    $parsed=[datetimeoffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal)
    return $parsed.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiIntegrityJson($Value) { return (ConvertTo-Json -InputObject $Value -Depth 12 -Compress) }
function Get-TfiIntegrityHash([string]$Value) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Value))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function Get-TfiRevisionKey([string]$Id,$Revision) {
    return ($Id+'|'+([long]$Revision).ToString([Globalization.CultureInfo]::InvariantCulture))
}
function Get-TfiRevisionFingerprint($Event) {
    # Apenas para dados sintéticos: equivalência de revisão, independente de entrega, observação ou configuração.
    $payload=[ordered]@{
        EventId=$Event.EventId;EventRevision=[long]$Event.EventRevision
        OccurredAtUtc=(ConvertTo-TfiIntegrityUtc $Event.OccurredAtUtc);Direction=$Event.Direction
        ConversationKind=$Event.ConversationKind;ConversationId=$Event.ConversationId
        EventKind=$Event.EventKind;FormalMention=$Event.FormalMention;TextStatus=$Event.TextStatus;Text=$Event.Text
    }
    return (Get-TfiIntegrityHash (Get-TfiIntegrityJson $payload))
}
function Test-TfiIntegrityKind($Kind,$Revision) {
    return ($Kind -is [string] -and $Kind -cin @('Created','Edited','Deleted') -and
        (($Kind -ceq 'Created' -and $Revision -eq 1) -or ($Kind -cne 'Created' -and $Revision -ge 2)))
}
function Test-TfiIntegrityRecord($Record) {
    if (-not (Test-TfiIntegrityShape $Record @('EventId','EventRevision','Fingerprint','EventKind','ConversationId','Direction','ConversationKind','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','Applied','DeliveryIds'))) { return $false }
    if (-not (Test-TfiIntegrityId $Record.EventId) -or -not (Test-TfiIntegrityRevision $Record.EventRevision) -or
        $Record.Fingerprint -isnot [string] -or $Record.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z' -or
        -not (Test-TfiIntegrityKind $Record.EventKind $Record.EventRevision) -or
        ($null -ne $Record.ConversationId -and -not (Test-TfiIntegrityId $Record.ConversationId)) -or
        $Record.Direction -isnot [string] -or $Record.Direction -cnotin @('Received','Sent','Unknown') -or
        $Record.ConversationKind -isnot [string] -or $Record.ConversationKind -cnotin @('Direct','Group','Channel','Unknown') -or
        $Record.PolicyVersion -isnot [string] -or $Record.PolicyVersion -cne 'poc-synthetic-01' -or
        $Record.ConfigurationVersion -isnot [string] -or $Record.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z' -or
        -not (Test-TfiIntegrityId $Record.ChannelProfileVersion) -or $Record.Applied -isnot [bool] -or
        $Record.DeliveryIds -isnot [array] -or $Record.DeliveryIds.Rank -ne 1 -or $Record.DeliveryIds.Count -lt 1 -or $Record.DeliveryIds.Count -gt 10000) { return $false }
    foreach ($id in $Record.DeliveryIds) { if (-not (Test-TfiIntegrityId $id)) { return $false } }
    return $true
}
function New-TfiIntegrityRecord($Event,[string]$Fingerprint,[bool]$Applied) {
    return [pscustomobject][ordered]@{
        EventId=$Event.EventId;EventRevision=[long]$Event.EventRevision;Fingerprint=$Fingerprint;EventKind=$Event.EventKind
        ConversationId=$Event.ConversationId;Direction=$Event.Direction;ConversationKind=$Event.ConversationKind
        PolicyVersion=$Event.PolicyVersion;ConfigurationVersion=$Event.ConfigurationVersion;ChannelProfileVersion=$Event.ChannelProfileVersion
        Applied=$Applied;DeliveryIds=@($Event.DeliveryId)
    }
}
function New-TfiIntegrityDecision($Event,[string]$Decision,[string]$Reason,$Prior) {
    $row=[ordered]@{}
    foreach ($name in @('SchemaVersion','CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','EventId','EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')) { $row[$name]=$Event.$name }
    $row.ProcessedAtUtc=ConvertTo-TfiIntegrityUtc $Event.ProcessedAtUtc
    $row.Decision=$Decision; $row.ReasonCode=$Reason
    $previous=$null
    if ($null -ne $Prior) {
        $previous=[pscustomobject][ordered]@{
            EventRevision=$Prior.EventRevision;EventKind=$Prior.EventKind;PolicyVersion=$Prior.PolicyVersion
            ConfigurationVersion=$Prior.ConfigurationVersion;ChannelProfileVersion=$Prior.ChannelProfileVersion;Applied=$Prior.Applied
        }
    }
    return [pscustomobject][ordered]@{DeliveryId=$Event.DeliveryId;Decision=[pscustomobject]$row;Previous=$previous}
}
function Test-TfiIdentityConflict($Event,$Prior) {
    return (($null -ne $Event.ConversationId -and $null -ne $Prior.ConversationId -and $Event.ConversationId -cne $Prior.ConversationId) -or
        ($Event.Direction -cne 'Unknown' -and $Prior.Direction -cne 'Unknown' -and $Event.Direction -cne $Prior.Direction) -or
        ($Event.ConversationKind -cne 'Unknown' -and $Prior.ConversationKind -cne 'Unknown' -and $Event.ConversationKind -cne $Prior.ConversationKind))
}
function Resolve-TfiIntegrityBatch {
    [CmdletBinding()]
    param($CanonicalEvents,$StateJson=$null,$MaxTrackedDeliveries=10000)
    $ErrorActionPreference='Stop'
    try {
        if ($CanonicalEvents -isnot [array] -or $CanonicalEvents.Rank -ne 1 -or $CanonicalEvents.Count -lt 1 -or $CanonicalEvents.Count -gt 1000 -or
            ($MaxTrackedDeliveries -isnot [int] -and $MaxTrackedDeliveries -isnot [long]) -or $MaxTrackedDeliveries -lt 1 -or $MaxTrackedDeliveries -gt 10000) {
            return (New-TfiIntegrityFailure 'TFI_INT_LIMIT' '$.CanonicalEvents')
        }
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        $lineage=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $eventFields=@('SchemaVersion')+$lineage+@('EventId','EventRevision','DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')
        $partition=$null
        foreach ($event in $CanonicalEvents) {
            if (-not (Test-TfiIntegrityShape $event $eventFields) -or -not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $event).IsValid) {
                return (New-TfiIntegrityFailure 'TFI_INT_CONTRACT' '$.CanonicalEvents')
            }
            if ($event.CommunicationChannel -cne 'Teams' -or $event.SourceMode -cne 'Synthetic' -or $event.ClientSurface -cne 'Synthetic' -or
                $event.PolicyVersion -cne 'poc-synthetic-01' -or $event.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z') {
                return (New-TfiIntegrityFailure 'TFI_INT_POLICY' '$.CanonicalEvents')
            }
            if ([string]::CompareOrdinal((ConvertTo-TfiIntegrityUtc $event.ProcessedAtUtc),(ConvertTo-TfiIntegrityUtc $event.ObservedAtUtc)) -lt 0) {
                return (New-TfiIntegrityFailure 'TFI_INT_TIME' '$.CanonicalEvents')
            }
            if ($null -eq $partition) {
                $p=[ordered]@{}
                foreach ($name in $lineage) { $p[$name]=$event.$name }
                $partition=[pscustomobject]$p
            } else {
                foreach ($name in $lineage) {
                    if ($event.$name -cne $partition.$name) { return (New-TfiIntegrityFailure 'TFI_INT_LINEAGE' '$.CanonicalEvents') }
                }
            }
            # O lote é vinculado a uma configuração pelo orquestrador.
            if ($event.ConfigurationVersion -cne $CanonicalEvents[0].ConfigurationVersion -or $event.ChannelProfileVersion -cne $CanonicalEvents[0].ChannelProfileVersion) {
                return (New-TfiIntegrityFailure 'TFI_INT_LINEAGE' '$.CanonicalEvents')
            }
        }
        $records=[Collections.Generic.List[object]]::new()
        $revisions=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $deliveries=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $latest=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $known=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        if ($null -ne $StateJson) {
            if ($StateJson -isnot [string] -or $StateJson.Length -lt 1 -or $StateJson.Length -gt 16777216) {
                return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State')
            }
            try {
                $state=ConvertFrom-Json -InputObject $StateJson -ErrorAction Stop
            } catch { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State') }
            if (-not (Test-TfiIntegrityShape $state @('StateVersion','Partition','Revisions')) -or $state.StateVersion -isnot [string] -or $state.StateVersion -cne '1.0' -or
                -not (Test-TfiIntegrityShape $state.Partition $lineage) -or $state.Revisions -isnot [array] -or $state.Revisions.Rank -ne 1 -or $state.Revisions.Count -gt $MaxTrackedDeliveries) {
                return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State')
            }
            foreach ($name in $lineage) {
                if ($state.Partition.$name -isnot [string] -or $state.Partition.$name -cne $partition.$name) { return (New-TfiIntegrityFailure 'TFI_INT_LINEAGE' '$.State.Partition') }
            }
            foreach ($record in $state.Revisions) {
                if (-not (Test-TfiIntegrityRecord $record)) { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State.Revisions') }
                $key=Get-TfiRevisionKey $record.EventId $record.EventRevision
                if ($revisions.ContainsKey($key)) { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State.Revisions') }
                foreach ($id in $record.DeliveryIds) {
                    if ($deliveries.ContainsKey($id)) { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State.Revisions') }
                    if ($deliveries.Count -ge $MaxTrackedDeliveries) { return (New-TfiIntegrityFailure 'TFI_INT_LIMIT' '$.State.Revisions') }
                    $deliveries.Add($id,$key)
                }
                if ($known.ContainsKey($record.EventId)) {
                    $identity=$known[$record.EventId]
                    if (Test-TfiIdentityConflict $record $identity) { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State.Revisions') }
                    if ($null -eq $identity.ConversationId) { $identity.ConversationId=$record.ConversationId }
                    if ($identity.Direction -ceq 'Unknown') { $identity.Direction=$record.Direction }
                    if ($identity.ConversationKind -ceq 'Unknown') { $identity.ConversationKind=$record.ConversationKind }
                } else {
                    $known.Add($record.EventId,[pscustomobject]@{ConversationId=$record.ConversationId;Direction=$record.Direction;ConversationKind=$record.ConversationKind})
                }
                # Revalidar a sequência de marcas de revisão e de aplicação, sem confiar no flag isoladamente.
                $expectedApplied=$false
                if (-not $latest.ContainsKey($record.EventId)) {
                    $expectedApplied=($record.EventKind -ceq 'Created')
                } else {
                    $head=$latest[$record.EventId]
                    if ($record.EventRevision -gt $head.EventRevision) {
                        if ($head.EventKind -ceq 'Deleted') { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State.Revisions') }
                        $expectedApplied=$head.Applied
                    }
                }
                if ($record.Applied -ne $expectedApplied) { return (New-TfiIntegrityFailure 'TFI_INT_STATE' '$.State.Revisions') }
                $records.Add($record); $revisions.Add($key,$record)
                if (-not $latest.ContainsKey($record.EventId) -or $record.EventRevision -gt $latest[$record.EventId].EventRevision) { $latest[$record.EventId]=$record }
            }
        }
        $decisions=[Collections.Generic.List[object]]::new()
        foreach ($event in $CanonicalEvents) {
            $key=Get-TfiRevisionKey $event.EventId $event.EventRevision
            $fingerprint=Get-TfiRevisionFingerprint $event
            $prior=$null; $existing=$null; $decision='Rejected'; $reason='InvalidRevisionKind'; $remember=$false; $applied=$false
            if ($latest.ContainsKey($event.EventId)) { $prior=$latest[$event.EventId] }
            if ($revisions.ContainsKey($key)) { $existing=$revisions[$key] }
            if ($deliveries.ContainsKey($event.DeliveryId)) {
                if ($deliveries[$event.DeliveryId] -ceq $key -and $null -ne $existing -and $existing.Fingerprint -ceq $fingerprint) {
                    $decision='Duplicate'; $reason='RepeatedDelivery'
                } else { $reason='DeliveryConflict' }
            } elseif (-not (Test-TfiIntegrityKind $event.EventKind $event.EventRevision)) {
                $reason='InvalidRevisionKind'
            } elseif ($null -ne $existing) {
                if ($existing.Fingerprint -cne $fingerprint) { $reason='RevisionConflict' }
                else {
                    $decision='Duplicate'; $reason='RepeatedRevision'
                    if ($null -ne $prior -and $event.EventRevision -lt $prior.EventRevision) { $reason='StaleRevision' }
                    $remember=$true
                }
            } elseif ($known.ContainsKey($event.EventId) -and (Test-TfiIdentityConflict $event $known[$event.EventId])) {
                $reason='IdentityConflict'
            } elseif ($null -eq $prior) {
                $remember=$true
                if ($event.EventKind -ceq 'Created') { $decision='Accepted'; $reason='NewEvent'; $applied=$true }
                else { $decision='Inconclusive'; $reason='MissingBaseline' }
            } elseif ($event.EventRevision -lt $prior.EventRevision) {
                $decision='Inconclusive'; $reason='UnseenStaleRevision'; $remember=$true
            } elseif ($prior.EventKind -ceq 'Deleted') {
                $reason='AfterDeletion'
            } elseif (-not $prior.Applied) {
                $decision='Inconclusive'; $reason='MissingBaseline'; $remember=$true
            } else {
                $decision='Correction'; $reason='EditedRevision'; $remember=$true; $applied=$true
                if ($event.EventKind -ceq 'Deleted') { $reason='DeletedRevision' }
                if ($event.EventRevision -gt ($prior.EventRevision+1)) {
                    if ($event.EventKind -ceq 'Deleted') { $reason='DeletedRevisionGap' } else { $reason='EditedRevisionGap' }
                }
            }
            if ($remember) {
                if ($deliveries.Count -ge $MaxTrackedDeliveries) { return (New-TfiIntegrityFailure 'TFI_INT_LIMIT' '$.State.Revisions') }
                $deliveries.Add($event.DeliveryId,$key)
                if ($null -ne $existing) { $existing.DeliveryIds+=@($event.DeliveryId) }
                else {
                    $record=New-TfiIntegrityRecord $event $fingerprint $applied
                    $records.Add($record); $revisions.Add($key,$record)
                    if ($null -eq $prior -or $event.EventRevision -gt $prior.EventRevision) { $latest[$event.EventId]=$record }
                    if ($known.ContainsKey($event.EventId)) {
                        $identity=$known[$event.EventId]
                        if ($null -eq $identity.ConversationId) { $identity.ConversationId=$event.ConversationId }
                        if ($identity.Direction -ceq 'Unknown') { $identity.Direction=$event.Direction }
                        if ($identity.ConversationKind -ceq 'Unknown') { $identity.ConversationKind=$event.ConversationKind }
                    } else {
                        $known.Add($event.EventId,[pscustomobject]@{ConversationId=$event.ConversationId;Direction=$event.Direction;ConversationKind=$event.ConversationKind})
                    }
                }
            }
            $result=New-TfiIntegrityDecision $event $decision $reason $prior
            if (-not (TFI.Contracts\Test-TfiContract -Contract IntegrityDecision -Value $result.Decision).IsValid) {
                return (New-TfiIntegrityFailure 'TFI_INT_CONTRACT' '$.Decisions')
            }
            $decisions.Add($result)
        }
        $next=Get-TfiIntegrityJson ([pscustomobject][ordered]@{StateVersion='1.0';Partition=$partition;Revisions=$records.ToArray()})
        if ($next.Length -gt 16777216) { return (New-TfiIntegrityFailure 'TFI_INT_LIMIT' '$.State') }
        return [pscustomobject]@{State='Available';Decisions=$decisions.ToArray();NextStateJson=$next;Error=$null}
    } catch { return (New-TfiIntegrityFailure 'TFI_INT_INTERNAL' '$') }
}
Export-ModuleMember -Function Resolve-TfiIntegrityBatch
