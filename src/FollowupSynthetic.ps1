# Onda 2: preferências privadas e saída acessória. Somente laboratório sintético.
$script:tfiFollowupRoot=Split-Path $PSScriptRoot -Parent
function Test-TfiFollowupShape($Value,[string[]]$Fields) {
    return ($Value -is [pscustomobject] -and @($Value.PSObject.Properties).Count -eq $Fields.Count -and
        @($Value.PSObject.Properties.Name | Where-Object { $_ -cnotin $Fields }).Count -eq 0)
}
function Test-TfiFollowupInt($Value,[long]$Min,[long]$Max) {
    return (($Value -is [int] -or $Value -is [long]) -and $Value -ge $Min -and $Value -le $Max)
}
function ConvertTo-TfiFollowupUtc($Value) {
    $date=[datetime]::MinValue
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z' -or
        -not [datetime]::TryParseExact($Value,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,
            ([Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal),[ref]$date)) { throw 'TFI_FOLLOWUP_TIME' }
    return $date
}
function ConvertTo-TfiFollowupPolicy($Value) {
    if (-not (Test-TfiFollowupShape $Value @('Schema','Version','Channel','Instance','Groups','Sound')) -or
        $Value.Schema -isnot [string] -or $Value.Channel -isnot [string] -or $Value.Instance -isnot [string] -or
        $Value.Schema -cne 'TFI.Followup/1.0' -or $Value.Version -isnot [string] -or $Value.Version -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}\z' -or
        $Value.Channel -cne 'Teams' -or $Value.Instance -cne 'demo-01' -or $Value.Groups -isnot [array] -or $Value.Groups.Count -gt 256) { throw 'TFI_FOLLOWUP_POLICY' }
    $sound=$Value.Sound
    if (-not (Test-TfiFollowupShape $sound @('Enabled','FocusState','Quiet','StartMinute','EndMinute','MinIntervalSeconds','Priorities','Reasons')) -or
        $sound.Enabled -isnot [bool] -or $sound.Quiet -isnot [bool] -or $sound.FocusState -isnot [string] -or $sound.FocusState -cnotin @('Inactive','Active','Unknown') -or
        -not (Test-TfiFollowupInt $sound.StartMinute 0 1439) -or -not (Test-TfiFollowupInt $sound.EndMinute 1 1440) -or $sound.StartMinute -ge $sound.EndMinute -or
        -not (Test-TfiFollowupInt $sound.MinIntervalSeconds 15 3600) -or $sound.Priorities -isnot [array] -or $sound.Priorities.Count -gt 2 -or
        $sound.Reasons -isnot [array] -or $sound.Reasons.Count -gt 2) { throw 'TFI_FOLLOWUP_POLICY' }
    foreach ($v in $sound.Priorities) { if ($v -isnot [string] -or $v -cnotin @('P1','P2')) { throw 'TFI_FOLLOWUP_POLICY' } }
    foreach ($v in $sound.Reasons) { if ($v -isnot [string] -or $v -cnotin @('DemandUrgent','DemandRecommended')) { throw 'TFI_FOLLOWUP_POLICY' } }
    if (@($sound.Priorities | Sort-Object -Unique).Count -ne $sound.Priorities.Count -or @($sound.Reasons | Sort-Object -Unique).Count -ne $sound.Reasons.Count) { throw 'TFI_FOLLOWUP_POLICY' }
    $byGroup=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($g in $Value.Groups) {
        if (-not (Test-TfiFollowupShape $g @('Group','Preference','FromUtc','UntilUtc')) -or
            $g.Group -isnot [string] -or $g.Group -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
            $g.Preference -isnot [string] -or $g.Preference -cnotin @('Follow','DoNotFollow')) { throw 'TFI_FOLLOWUP_GROUP' }
        $from=ConvertTo-TfiFollowupUtc $g.FromUtc
        $until=if ($null -eq $g.UntilUtc) {[datetime]::MaxValue} else {ConvertTo-TfiFollowupUtc $g.UntilUtc}
        if ($from -ge $until) { throw 'TFI_FOLLOWUP_GROUP' }
        if (-not $byGroup.ContainsKey($g.Group)) { $byGroup.Add($g.Group,[Collections.Generic.List[object]]::new()) }
        foreach ($prior in $byGroup[$g.Group]) { if ($from -lt $prior.End -and $prior.Start -lt $until) { throw 'TFI_FOLLOWUP_OVERLAP' } }
        $byGroup[$g.Group].Add([pscustomobject]@{Start=$from;End=$until})
    }
    # Cópia isolada; arquivo de preferência não altera classificação nem snapshot de dicionário.
    return (ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value -Depth 8 -Compress))
}
function Get-TfiFollowupPolicy($Store,[string]$Name,[switch]$Create) {
    $template=Join-Path $script:tfiFollowupRoot 'config/followup.synthetic.example.json'
    $path=& (Get-Module TFI.Persistence) {
        param($lab,$expected,$templatePath,$make)
        $root=Get-TfiDbRoot $lab $false
        if ($root -ine $expected) { throw 'TFI_FOLLOWUP_ROOT' }
        $file=Join-Path $root 'followup.json'
        Assert-TfiDbFiles $file
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            if (-not $make) { return $null }
            $bytes=[IO.File]::ReadAllBytes($templatePath)
            $stream=[IO.File]::Open($file,'CreateNew','Write','None')
            try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        }
        Assert-TfiDbFiles $file
        return $file
    } $Name $Store.Directory $template ([bool]$Create)
    if ($null -eq $path) { return $null }
    try {
        $stream=[IO.File]::Open($path,'Open','Read','Read')
        try {
            if ($stream.Length -lt 1 -or $stream.Length -gt 65536) { throw 'TFI_FOLLOWUP_SIZE' }
            $reader=[IO.BinaryReader]::new($stream)
            $bytes=$reader.ReadBytes([int]$stream.Length)
            if ($bytes.Length -ne $stream.Length) { throw 'TFI_FOLLOWUP_SIZE' }
            $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
        } finally { $stream.Dispose() }
        if ($text[0] -eq [char]0xfeff) { throw 'TFI_FOLLOWUP_ENCODING' }
        ConvertTo-TfiFollowupPolicy (ConvertFrom-Json -InputObject $text -ErrorAction Stop)
    } catch { throw 'TFI_FOLLOWUP_INVALID' }
}
function Get-TfiFollowupPresentation($Policy,[datetime]$AtUtc,$Audit=$null) {
    if ($null -eq $Policy) { return $null }
    $p=ConvertTo-TfiFollowupPolicy $Policy
    $at=$AtUtc.ToUniversalTime()
    $groups=@(foreach ($g in $p.Groups) {
        $from=ConvertTo-TfiFollowupUtc $g.FromUtc
        $until=if ($null -eq $g.UntilUtc) {[datetime]::MaxValue} else {ConvertTo-TfiFollowupUtc $g.UntilUtc}
        if ($at -ge $from -and $at -lt $until) {
            [pscustomobject]@{Group=$g.Group;Preference=$g.Preference;FromUtc=$g.FromUtc;UntilUtc=$g.UntilUtc}
        }
    })
    [pscustomobject]@{Schema='TFI.FollowupPresentation/1.0';Version=$p.Version;AsOfUtc=$at.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture)
        Groups=$groups;SoundEnabled=$p.Sound.Enabled;SoundFocus=$p.Sound.FocusState;SoundQuiet=$p.Sound.Quiet;AudioAudit=$Audit}
}
function New-TfiAudioAudit {
    [pscustomobject]@{Schema='TFI.AudioAudit/1.0';Through=0L;Eligible=0L;Suppressed=0L;Attempts=0L;Requested=0L;Failed=0L;LastAttemptUtc=$null}
}
function Assert-TfiAudioAudit($Value) {
    if (-not (Test-TfiFollowupShape $Value @('Schema','Through','Eligible','Suppressed','Attempts','Requested','Failed','LastAttemptUtc')) -or $Value.Schema -cne 'TFI.AudioAudit/1.0') { throw 'TFI_AUDIO_AUDIT' }
    foreach ($field in @('Through','Eligible','Suppressed','Attempts','Requested','Failed')) {
        if (-not (Test-TfiFollowupInt $Value.$field 0 9007199254740991)) { throw 'TFI_AUDIO_AUDIT' }
    }
    if ($Value.Attempts+$Value.Suppressed -ne $Value.Eligible -or $Value.Requested+$Value.Failed -gt $Value.Attempts -or
        ($Value.Attempts -eq 0) -ne ($null -eq $Value.LastAttemptUtc)) { throw 'TFI_AUDIO_AUDIT' }
    if ($null -ne $Value.LastAttemptUtc) { $null=ConvertTo-TfiFollowupUtc $Value.LastAttemptUtc }
}
function Read-TfiAudioAudit($Store,[string]$Name,[switch]$MissingAsNull) {
    $raw=& (Get-Module TFI.Persistence) {
        param($lab,$expected)
        $dir=Get-TfiDbRoot $lab $false
        if ($dir -ine $expected) { throw 'TFI_AUDIO_ROOT' }
        $path=Join-Path $dir 'audio-audit.json'
        Assert-TfiDbFiles $path
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
        $stream=[IO.File]::Open($path,'Open','Read','Read')
        try {
            if ($stream.Length -lt 1 -or $stream.Length -gt 4096) { throw 'TFI_AUDIO_AUDIT' }
            $reader=[IO.BinaryReader]::new($stream)
            $bytes=$reader.ReadBytes([int]$stream.Length)
            if ($bytes.Length -ne $stream.Length) { throw 'TFI_AUDIO_AUDIT' }
            [Text.UTF8Encoding]::new($false,$true).GetString($bytes)
        } finally { $stream.Dispose() }
    } $Name $Store.Directory
    if ($null -eq $raw) { if ($MissingAsNull) { return $null }; return (New-TfiAudioAudit) }
    if ($raw[0] -eq [char]0xfeff) { throw 'TFI_AUDIO_AUDIT' }
    $audit=ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    Assert-TfiAudioAudit $audit
    return $audit
}
function Save-TfiAudioAudit($Store,[string]$Name,$Audit) {
    Assert-TfiAudioAudit $Audit
    $json=ConvertTo-Json -InputObject $Audit -Depth 3 -Compress
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$document,$readOnly)
        if ($readOnly) { throw 'TFI_AUDIO_ROOT' }
        $dir=Get-TfiDbRoot $lab $false
        if ($dir -ine $expected) { throw 'TFI_AUDIO_ROOT' }
        $target=Join-Path $dir 'audio-audit.json'
        Assert-TfiDbFiles $target
        $temporary=Join-Path $dir ('audio-'+[guid]::NewGuid().ToString('N')+'.tmp')
        try {
            $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
            try { $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($document); $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) }
            finally { $stream.Dispose() }
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary,$target) }
            Assert-TfiDbFiles $target
        } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
    } $Name $Store.Directory $json $Store.ReadOnly
}
function Get-TfiConfirmedAudioCandidates($Store,[string]$Instance,[long]$Before,[long]$After) {
    if ($Store.Closed -or $Store.ReadOnly -or $Instance -cne 'demo-01' -or $Before -lt 0 -or $After -lt $Before -or $After-$Before -gt 7) { throw 'TFI_AUDIO_FRONTIER' }
    $state=Get-TfiPersistenceState $Store $Instance
    if ($null -eq $state -or $state.confirmed -ne $After) { throw 'TFI_AUDIO_FRONTIER' }
    if ($After -eq $Before) { return }
    # Apenas intenções confirmadas novas, revisões vigentes e aplicadas; replay não cria nova revisão.
    $sql=@'
SELECT r.seq,d.priority,json_extract(d.attention_json,'$.ReasonCode') AS reason,
json_extract(d.attention_json,'$.Decision') AS decision
FROM revision r JOIN derived d ON d.instance=r.instance AND d.event=r.event AND d.revision=r.revision
JOIN simulated_alert a ON a.instance=r.instance AND a.event=r.event AND a.revision=r.revision
JOIN logical_event l ON l.instance=r.instance AND l.event=r.event AND l.head=r.revision
WHERE r.instance=@instance AND r.seq>@before AND r.seq<=@after AND r.applied=1 AND r.direction='Received'
AND r.kind<>'Deleted' AND d.ai_status='Disabled' AND d.category='OperationalDemand'
ORDER BY CASE d.priority WHEN 'P1' THEN 0 ELSE 1 END,r.seq
'@
    # Invoke-TfiSql preserva Hashtable[] como objeto único por contrato interno (return ,$result).
    # A porta sonora expõe zero ou mais registros individuais, não um array aninhado no pipeline.
    $rows=& (Get-Module TFI.Persistence) {
        param($db,$query,$id,$lo,$hi)
        Invoke-TfiSql $db $query @{instance=$id;before=$lo;after=$hi} Rows
    } $Store.Connection $sql $Instance $Before $After
    foreach ($row in $rows) {
        if ($row -isnot [hashtable]) { throw 'TFI_AUDIO_CANDIDATE_SHAPE' }
        $row
    }
}
function Invoke-TfiConfirmedAudio($Store,[string]$Name,$Policy,[long]$Before,[long]$After,[datetime]$AtUtc,[scriptblock]$Sink) {
    $p=ConvertTo-TfiFollowupPolicy $Policy
    if (-not $p.Sound.Enabled) { return 'Disabled' }
    if ($null -eq $Sink) { throw 'TFI_AUDIO_SINK' }
    if ($AtUtc.Kind -ne [DateTimeKind]::Utc) { throw 'TFI_AUDIO_TIME' }
    if ($After -eq $Before) { return 'NoNew' }
    $candidates=@(Get-TfiConfirmedAudioCandidates $Store $p.Instance $Before $After)
    $audit=Read-TfiAudioAudit $Store $Name
    if ($audit.Through -gt $After) { throw 'TFI_AUDIO_FRONTIER' }
    if ($audit.Through -gt $Before) { return 'AlreadyConsumed' }
    $at=$AtUtc.ToUniversalTime()
    $civil=[TimeZoneInfo]::ConvertTimeFromUtc($at,[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time'))
    $minute=$civil.Hour*60+$civil.Minute
    $allowed=$p.Sound.FocusState -ceq 'Inactive' -and -not $p.Sound.Quiet -and $minute -ge $p.Sound.StartMinute -and $minute -lt $p.Sound.EndMinute
    if ($null -ne $audit.LastAttemptUtc) {
        $prior=ConvertTo-TfiFollowupUtc $audit.LastAttemptUtc
        if (($at-$prior).TotalSeconds -lt ($p.Sound.MinIntervalSeconds+1)) { $allowed=$false }
    }
    $eligible=@($candidates | Where-Object { $_.decision -ceq 'Alert' -and
        (($_.priority -ceq 'P1' -and $_.reason -ceq 'DemandUrgent') -or ($_.priority -ceq 'P2' -and $_.reason -ceq 'DemandRecommended')) })
    $matching=@($eligible | Where-Object { $_.priority -cin $p.Sound.Priorities -and $_.reason -cin $p.Sound.Reasons })
    $attempt=[int]($allowed -and $matching.Count -gt 0)
    $audit.Through=$After; $audit.Eligible+=$eligible.Count; $audit.Suppressed+=($eligible.Count-$attempt); $audit.Attempts+=$attempt
    if ($attempt) { $audit.LastAttemptUtc=$at.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture) }
    # Reserva durável antes do efeito externo: não reenviar se cair entre reserva e emissão.
    Save-TfiAudioAudit $Store $Name $audit
    if (-not $attempt) { return 'Suppressed' }
    try { $null=& $Sink; $audit.Requested++; $outcome='Requested' }
    catch { $audit.Failed++; $outcome='Failed' }
    Save-TfiAudioAudit $Store $Name $audit
    return $outcome
}
function Invoke-TfiLocalAudio {
    # Sem arquivo externo, conteúdo de mensagem, rede ou alteração de configuração do SO.
    [Console]::Beep(880,140)
}
