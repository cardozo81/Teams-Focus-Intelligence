# Qualificação isolada do próximo método, sem alterar decisões persistidas 1.0.
# Endereços .invalid e corpus fechado; nenhuma fonte real, IA, rede ou escrita.
function Assert-TfiSemanticCandidateAddress($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[a-z0-9][a-z0-9._+-]{0,63}@[a-z0-9][a-z0-9.-]{0,63}\.invalid\z') { throw 'TFI_SEM_CANDIDATE_ADDRESS' }
}
function New-TfiSemanticCandidateProfile($Value) {
    Assert-TfiOutlookFields $Value @('Schema','Version','Aliases','InternalDomains','DemandPhrases','UrgencyPhrases')
    if ($Value.Schema -cne 'TFI.Outlook.SemanticProfile/2.0-candidate' -or $Value.Version -cne 'outlook-rules-2.0-candidate') { throw 'TFI_SEM_CANDIDATE_PROFILE' }
    foreach ($key in @('Aliases','InternalDomains','DemandPhrases','UrgencyPhrases')) {
        if ($Value.$key -isnot [array] -or $Value.$key.Count -notin 1..32) { throw 'TFI_SEM_CANDIDATE_PROFILE' }
        foreach ($item in $Value.$key) {
            if ($item -isnot [string] -or $item.Length -notin 1..100 -or $item -cne $item.Trim() -or $item -match '[\x00-\x1f]') { throw 'TFI_SEM_CANDIDATE_PROFILE' }
        }
        if (@($Value.$key | Sort-Object -Unique).Count -ne $Value.$key.Count) { throw 'TFI_SEM_CANDIDATE_PROFILE' }
    }
    foreach ($alias in $Value.Aliases) { Assert-TfiSemanticCandidateAddress $alias }
    foreach ($domain in $Value.InternalDomains) {
        if ($domain -cnotmatch '\A[a-z0-9][a-z0-9.-]{0,63}\.invalid\z') { throw 'TFI_SEM_CANDIDATE_PROFILE' }
    }
    # Termos literais; nenhuma expressão ou código fornecido pelo perfil é avaliado.
    $json=ConvertTo-Json -InputObject $Value -Depth 6 -Compress
    [pscustomobject]@{Profile=(ConvertFrom-Json -InputObject $json);Fingerprint=(Get-TfiOutlookHash $json)}
}
function Assert-TfiSemanticCandidateEvent($Event) {
    Assert-TfiOutlookFields $Event @('MessageId','Direction','Sender','To','Cc','RecipientCoverage','Nature','TextStatus','OccurredUtc','Body','ReplyToId','ThreadId')
    foreach ($id in @($Event.MessageId,$Event.ThreadId)) {
        if ($id -isnot [string] -or $id -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z') { throw 'TFI_SEM_CANDIDATE_EVENT' }
    }
    if ($null -ne $Event.ReplyToId -and ($Event.ReplyToId -isnot [string] -or $Event.ReplyToId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')) { throw 'TFI_SEM_CANDIDATE_EVENT' }
    if ($Event.Direction -cnotin @('Received','Sent','Unknown') -or $Event.RecipientCoverage -cnotin @('Known','Unknown') -or
        $Event.Nature -cnotin @('Message','Automation','Invite','Update','Cancel','Reminder','Forward','Response','Share') -or
        $Event.TextStatus -cnotin @('Known','Unknown') -or
        ($Event.TextStatus -ceq 'Known' -and ($Event.Body -isnot [string] -or $Event.Body.Length -gt 8000)) -or
        ($Event.TextStatus -ceq 'Unknown' -and $null -ne $Event.Body)) { throw 'TFI_SEM_CANDIDATE_EVENT' }
    Assert-TfiSemanticCandidateAddress $Event.Sender
    foreach ($key in @('To','Cc')) {
        if ($Event.$key -isnot [array] -or $Event.$key.Count -gt 32) { throw 'TFI_SEM_CANDIDATE_EVENT' }
        foreach ($address in $Event.$key) { Assert-TfiSemanticCandidateAddress $address }
        if (@($Event.$key | Sort-Object -Unique).Count -ne $Event.$key.Count) { throw 'TFI_SEM_CANDIDATE_EVENT' }
    }
    if ($null -eq (Get-TfiOutlookUtc $Event.OccurredUtc)) { throw 'TFI_SEM_CANDIDATE_EVENT' }
}
function Get-TfiSemanticCandidateText($Event) {
    if ($Event.TextStatus -cne 'Known') { return [pscustomobject]@{Status='Unknown';Text=''} }
    $lines=@(foreach ($line in ($Event.Body -split '\r?\n')) {
        if ($line -cmatch '\A(?:-----Mensagem original-----|-----Original Message-----|-- )\s*\z') { break }
        if ($line -match '\A\s*>') { continue }
        $line
    })
    $text=($lines -join [char]10).Trim()
    $status=if ($text -match '(?i)mensagem encaminhada|mensagem original|forwarded message|escreveu:|wrote:') {'Uncertain'} else {'Known'}
    [pscustomobject]@{Status=$status;Text=$text}
}
function Test-TfiSemanticCandidateLiteral([string]$Text,[object[]]$Phrases) {
    foreach ($phrase in $Phrases) {
        $pattern='(?<![\p{L}\p{N}])'+[regex]::Escape([string]$phrase)+'(?![\p{L}\p{N}])'
        if ([regex]::IsMatch($Text,$pattern,([Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [Text.RegularExpressions.RegexOptions]::CultureInvariant))) { return $true }
    }
    return $false
}
function Get-TfiSemanticCandidateDeadline([string]$Text) {
    $mentions=[regex]::Matches($Text,'(?i)\baté\b')
    if ($mentions.Count -eq 0) { return [pscustomobject]@{Status='Absent';Local=$null;Precision='None'} }
    $match=[regex]::Matches($Text,'(?i)\baté\s+(\d{2}/\d{2}/\d{4})(?:\s+(\d{2}:\d{2}))?(?![\d:/])')
    if ($mentions.Count -ne 1 -or $match.Count -ne 1) { return [pscustomobject]@{Status='Uncertain';Local=$null;Precision='None'} }
    $local=$match[0].Groups[1].Value
    $format='dd/MM/yyyy';$precision='Date'
    if ($match[0].Groups[2].Success) { $local+=' '+$match[0].Groups[2].Value;$format='dd/MM/yyyy HH:mm';$precision='Minute' }
    # Não aceitar prefixo de data seguido por horário incompleto ou expressão de hora ambígua.
    $tail=$Text.Substring($match[0].Index+$match[0].Length)
    if ($tail -match '\A\s*(?:\d|às\b|as\b|h\b|horas\b)') { return [pscustomobject]@{Status='Uncertain';Local=$null;Precision='None'} }
    $value=[datetime]::MinValue
    if (-not [datetime]::TryParseExact($local,$format,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$value)) {
        return [pscustomobject]@{Status='Uncertain';Local=$null;Precision='None'}
    }
    [pscustomobject]@{Status='Explicit';Local=$local;Precision=$precision}
}
function Get-TfiSemanticCandidateDecision($Event,$Settings,[object[]]$Previous=@()) {
    Assert-TfiSemanticCandidateEvent $Event
    $profile=$Settings.Profile
    $party=if (($Event.Sender -split '@')[1] -cin $profile.InternalDomains) {'Internal'} else {'External'}
    $involvement='Unknown'
    if ($Event.RecipientCoverage -ceq 'Known') {
        $direct=@($Event.To | Where-Object { $_ -cin $profile.Aliases }).Count -gt 0
        $copy=@($Event.Cc | Where-Object { $_ -cin $profile.Aliases }).Count -gt 0
        if ($Event.Direction -ceq 'Sent' -and $Event.Sender -cin $profile.Aliases) { $involvement='Sender' }
        elseif ($Event.Direction -ceq 'Received' -and $direct -and -not $copy -and $Event.Sender -cnotin $profile.Aliases) { $involvement='To' }
        elseif ($Event.Direction -ceq 'Received' -and $copy -and -not $direct -and $Event.Sender -cnotin $profile.Aliases) { $involvement='Cc' }
    }
    $link='None'
    if ($null -ne $Event.ReplyToId) {
        $link='Unverified'
        $matches=@($Previous | Where-Object { $_.MessageId -ceq $Event.ReplyToId })
        if ($matches.Count -eq 1) {
            $parent=$matches[0];Assert-TfiSemanticCandidateEvent $parent
            if ($parent.MessageId -cne $Event.MessageId -and $parent.ThreadId -ceq $Event.ThreadId -and
                $parent.OccurredUtc -clt $Event.OccurredUtc -and $parent.Direction -ceq 'Received' -and
                $parent.RecipientCoverage -ceq 'Known' -and $involvement -ceq 'Sender' -and
                $parent.Sender -cin $Event.To -and (@($parent.To | Where-Object { $_ -cin $profile.Aliases }).Count -gt 0)) { $link='Verified' }
        }
    }
    $segment=Get-TfiSemanticCandidateText $Event
    $category='Inconclusive';$priority='PX';$attention='Inconclusive';$reason='TextUnknown'
    $deadline=[pscustomobject]@{Status='Absent';Local=$null;Precision='None'}
    if ($involvement -ceq 'Unknown') { $reason='RecipientUnknown' }
    elseif ($segment.Status -ceq 'Uncertain') { $reason='SeparationUncertain' }
    elseif ($segment.Status -ceq 'Known' -and -not [string]::IsNullOrWhiteSpace($segment.Text)) {
        if ($Event.Nature -ceq 'Automation') { $category='Informational';$priority='P3';$attention='Suppress';$reason='Automation' }
        elseif ($Event.Nature -cne 'Message') { $category='Informational';$priority='P3';$attention='Defer';$reason='MeetingNotice' }
        elseif ($involvement -ceq 'Sender') { $category='Informational';$priority='P3';$attention='Defer';$reason='Sent' }
        elseif ($involvement -ceq 'Cc') { $category='Informational';$priority='P3';$attention='Defer';$reason='CopyOnly' }
        elseif ($segment.Text -match '\A\s*(bom dia|boa tarde|boa noite|olá|oi)[!.\s]*\z') { $category='Greeting';$priority='P4';$attention='Suppress';$reason='Greeting' }
        elseif (Test-TfiSemanticCandidateLiteral $segment.Text $profile.DemandPhrases) {
            if ($segment.Text -match '(?i)\b(não|dispensad[oa]|cancelad[oa]|se precisar|se possível|exemplo|apenas)\b|[“”"]') { $reason='NegationOrAmbiguity' }
            elseif ($Event.To.Count -ne 1) { $reason='MultipleRecipients' }
            else {
                $deadline=Get-TfiSemanticCandidateDeadline $segment.Text
                if ($deadline.Status -ceq 'Uncertain') { $reason='DeadlineUncertain' }
                else {
                    $category='OperationalDemand';$priority=if (Test-TfiSemanticCandidateLiteral $segment.Text $profile.UrgencyPhrases) {'P1'} else {'P2'}
                    $attention='Alert';$reason='ExplicitRequest'
                }
            }
        } else { $category='Informational';$priority='P3';$attention='Defer';$reason='NoRequest' }
    }
    [pscustomobject][ordered]@{Category=$category;Priority=$priority;Attention=$attention;Reason=$reason;Involvement=$involvement
        DeadlineLocal=$deadline.Local;ResponseLink=$link;PartyScope=$party;Method=$profile.Version;ConfigurationFingerprint=$Settings.Fingerprint
        DeadlinePrecision=$deadline.Precision;DeadlineZone=if ($null -ne $deadline.Local) {'America/Sao_Paulo'} else {$null}
        Responsibility=if ($category -ceq 'OperationalDemand') {'ExplicitRequestEvidence'} else {'NotEstablished'}
        Completion='Unknown';MeetingNotice=if ($Event.Nature -cin @('Invite','Update','Cancel','Reminder','Forward','Response','Share')) {$Event.Nature} else {'None'}}
}
