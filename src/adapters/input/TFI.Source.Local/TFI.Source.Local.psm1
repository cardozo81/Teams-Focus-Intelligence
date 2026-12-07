Set-StrictMode -Version Latest
$script:surfaces=@('TeamsMessages','OutlookEmail','TeamsAgenda','OutlookAgenda')
$script:utf8=[Text.UTF8Encoding]::new($false,$true)
function Assert-TfiLocalShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject] -or @($Value.PSObject.Properties).Count -ne $Fields.Count) {throw 'TFI_LOCAL_SHAPE'}
    foreach ($p in $Value.PSObject.Properties) {
        if ($p.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $p.Name -cnotin $Fields) {throw 'TFI_LOCAL_SHAPE'}
    }
}
function Test-TfiLocalId($Value) {
    return ($Value -is [string] -and $Value -cmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z')
}
function Get-TfiLocalHash([byte[]]$Bytes) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() }
    finally {$sha.Dispose()}
}
function Resolve-TfiAcquisitionRoute {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Source)
    Assert-TfiLocalShape $Source @('Surface','InstanceId','Enabled','Mode','TenantId','ClientId','LocalDirectory','LocalFormat')
    if ($Source.Surface -cnotin $script:surfaces -or -not (Test-TfiLocalId $Source.InstanceId) -or $Source.Enabled -isnot [bool] -or
        $Source.Mode -cnotin @('Auto','Local','Graph','Synthetic') -or $Source.TenantId -isnot [string] -or
        $Source.ClientId -isnot [string] -or $Source.LocalDirectory -isnot [string] -or
        $Source.LocalFormat -cnotin @('Unspecified','ApprovedFeed','NativePending')) {throw 'TFI_LOCAL_CONFIG'}
    if ($Source.LocalDirectory.Length -gt 260 -or $Source.LocalDirectory -match '[\x00-\x1f\x7f]') {throw 'TFI_LOCAL_CONFIG'}
    $hasTenant=$Source.TenantId.Length -gt 0;$hasClient=$Source.ClientId.Length -gt 0
    $t=[guid]::Empty;$c=[guid]::Empty
    if ($hasTenant -ne $hasClient -or ($hasTenant -and (-not [guid]::TryParseExact($Source.TenantId,'D',[ref]$t) -or
        -not [guid]::TryParseExact($Source.ClientId,'D',[ref]$c) -or $t -eq [guid]::Empty -or $c -eq [guid]::Empty))) {throw 'TFI_LOCAL_GRAPH_CONFIG'}
    $mode=$Source.Mode
    if ($mode -ceq 'Auto') {$mode=if ($hasTenant) {'Graph'} else {'Local'}}
    if ($mode -ceq 'Graph' -and -not $hasTenant) {throw 'TFI_LOCAL_GRAPH_CONFIG'}
    $state=if (-not $Source.Enabled) {'Disabled'}
        elseif ($mode -ceq 'Local' -and ([string]::IsNullOrWhiteSpace($Source.LocalDirectory) -or $Source.LocalFormat -ceq 'Unspecified')) {'NeedsConfiguration'}
        elseif ($mode -ceq 'Synthetic') {'SyntheticExplicit'}
        elseif ($mode -ceq 'Graph') {'GraphApprovalRequired'}
        elseif ($Source.LocalFormat -ceq 'NativePending') {'NativeDecoderUnqualified'}
        else {'LocalApprovalRequired'}
    # Decisão declarativa: não procura caminhos, não abre arquivos, não autentica, não ativa coleta.
    [pscustomobject]@{Schema='TFI.Acquisition.Route/1.0';Surface=$Source.Surface;InstanceId=$Source.InstanceId;SelectedMode=$mode
        State=$state;Coverage='Unknown';CanAcquire=$false;FallbackOnDenied=$false}
}
function Assert-TfiLocalLabRoot([string]$Directory) {
    # Candidato de laboratório apenas: pasta temporária dedicada, sem junções e sem cache de cliente.
    $temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if ($Directory -notmatch '\A[A-Za-z]:\\' -or $Directory -match '[*?\[\]]' -or $Directory.Contains('..')) {throw 'TFI_LOCAL_SCOPE'}
    $path=[IO.Path]::GetFullPath($Directory).TrimEnd('\')
    if (-not [string]::Equals([IO.Path]::GetDirectoryName($path),$temp,[StringComparison]::OrdinalIgnoreCase) -or
        [IO.Path]::GetFileName($path) -cnotmatch '\Atfi-local-alt-[a-f0-9]{32}\z') {throw 'TFI_LOCAL_SCOPE'}
    $drive=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($path))
    if ($drive.DriveType -ne [IO.DriveType]::Fixed) {throw 'TFI_LOCAL_SCOPE'}
    $parent=[IO.DirectoryInfo]::new($path)
    while ($null -ne $parent) {
        if (-not $parent.Exists -or ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_LOCAL_SCOPE'}
        $parent=$parent.Parent
    }
    return $path
}
function Read-TfiLocalLabFeed([string]$Directory) {
    $root=Assert-TfiLocalLabRoot $Directory
    $file=Join-Path $root 'tfi-feed.jsonl'
    $info=[IO.FileInfo]::new($file)
    if (-not $info.Exists -or ($info.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_LOCAL_FILE'}
    # Não seguir arquivo em uso para escrita, nem ler ilimitadamente.
    $stream=[IO.File]::Open($file,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        if ($stream.Length -lt 1 -or $stream.Length -gt 4194304) {throw 'TFI_LOCAL_LIMIT'}
        $bytes=New-Object byte[] ([int]$stream.Length)
        $read=0
        while ($read -lt $bytes.Length) {
            $n=$stream.Read($bytes,$read,$bytes.Length-$read)
            if ($n -le 0) {throw 'TFI_LOCAL_FILE'}
            $read+=$n
        }
        if ($stream.ReadByte() -ne -1) {throw 'TFI_LOCAL_FILE'}
    } finally {$stream.Dispose()}
    $text=$script:utf8.GetString($bytes)
    if ($text[0] -eq [char]0xFEFF -or $text.Contains("`r") -or -not $text.EndsWith("`n")) {throw 'TFI_LOCAL_FORMAT'}
    $lines=$text.Substring(0,$text.Length-1).Split([char]10)
    if ($lines.Count -gt 6001 -or @($lines | Where-Object { $_.Length -eq 0 -or $_.Length -gt 32768 }).Count) {throw 'TFI_LOCAL_LIMIT'}
    [pscustomobject]@{Lines=$lines}
}
function Get-TfiLocalLabBatch {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][ValidateSet('TeamsMessages','OutlookEmail','TeamsAgenda','OutlookAgenda')][string]$Surface,
        [Parameter(Mandatory)][string]$InstanceId,[string]$Cursor='',[ValidateRange(1,100)][int]$BatchSize=7,[switch]$SyntheticLab)
    $ErrorActionPreference='Stop'
    $records=@();$next=$Cursor
    try {
        if (-not $SyntheticLab -or -not (Test-TfiLocalId $InstanceId)) {throw 'TFI_LOCAL_SCOPE'}
        $position=0;$priorHash=$null
        if ($Cursor.Length) {
            if ($Cursor -cnotmatch '\A(0|[1-9][0-9]{0,3}):([a-f0-9]{64})\z') {throw 'TFI_LOCAL_CURSOR'}
            $position=[int]$Matches[1];$priorHash=$Matches[2]
        }
        $feed=Read-TfiLocalLabFeed $Directory
        $lines=$feed.Lines
        $header=ConvertFrom-Json -InputObject $lines[0]
        Assert-TfiLocalShape $header @('Schema','Mode','Surface','InstanceId')
        if ($header.Schema -cne 'TFI.LocalFeed/1.0' -or $header.Mode -cne 'SyntheticLab' -or
            $header.Surface -cne $Surface -or $header.InstanceId -cne $InstanceId) {throw 'TFI_LOCAL_IDENTITY'}
        if ($position -gt ($lines.Count-1)) {throw 'TFI_LOCAL_PREFIX'}
        $prefix=($lines[0..$position] -join "`n")+"`n"
        if ($null -ne $priorHash -and (Get-TfiLocalHash ($script:utf8.GetBytes($prefix))) -cne $priorHash) {throw 'TFI_LOCAL_PREFIX'}
        $end=[math]::Min($lines.Count-1,$position+$BatchSize)
        $buffer=[Collections.Generic.List[object]]::new()
        for ($i=$position+1;$i -le $end;$i++) {
            $row=ConvertFrom-Json -InputObject $lines[$i]
            Assert-TfiLocalShape $row @('Sequence','Payload')
            if (($row.Sequence -isnot [int] -and $row.Sequence -isnot [long]) -or $row.Sequence -ne $i -or $row.Payload -isnot [pscustomobject]) {throw 'TFI_LOCAL_SEQUENCE'}
            $buffer.Add($row.Payload)
        }
        $records=$buffer.ToArray()
        $prefix=($lines[0..$end] -join "`n")+"`n"
        $next=([string]$end+':'+(Get-TfiLocalHash ($script:utf8.GetBytes($prefix))))
        # Cursor proposto, não confirmado: consumidor só o conserva após sucesso de persistência.
        # Fim do arquivo é ociosidade, não fim de monitoramento nem cobertura integral.
        return [pscustomobject]@{Schema='TFI.LocalFeed.Batch/1.0';Surface=$Surface;InstanceId=$InstanceId;Mode='SyntheticLab'
            State=if ($records.Count) {'Available'} else {'Idle'};Coverage='Unknown';Records=$records;NextCursor=$next;Error=$null}
    } catch {
        $code=$_.Exception.Message
        if ($code -cnotmatch '\ATFI_LOCAL_[A-Z_]+\z') {$code='TFI_LOCAL_UNAVAILABLE'}
        return [pscustomobject]@{Schema='TFI.LocalFeed.Batch/1.0';Surface=$Surface;InstanceId=$InstanceId;Mode='SyntheticLab'
            State='Unavailable';Coverage='Unknown';Records=@();NextCursor=$Cursor;Error=$code}
    }
}
Export-ModuleMember -Function Resolve-TfiAcquisitionRoute,Get-TfiLocalLabBatch
