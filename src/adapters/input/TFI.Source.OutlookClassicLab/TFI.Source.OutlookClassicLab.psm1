Set-StrictMode -Version Latest
function Get-TfiOomHash([string]$Value) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value))).Replace('-','').ToLowerInvariant() }
    finally {$sha.Dispose()}
}
function Get-TfiOomJson($Value) { ConvertTo-Json -InputObject $Value -Depth 12 -Compress }
function Assert-TfiOomEnvironment {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        [Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA) {throw 'TFI_OOM_ENV'}
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_OOM_ENV'}
}
function Assert-TfiOomLabPath([string]$Path) {
    if ($Path -notmatch '\A[A-Za-z]:\\' -or $Path -match '[*?\[\]]' -or $Path.Contains('..')) {throw 'TFI_OOM_SCOPE'}
    $full=[IO.Path]::GetFullPath($Path)
    $dir=[IO.Path]::GetDirectoryName($full)
    $temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if ([IO.Path]::GetFileName($full) -cne 'tfi-lab.pst' -or
        [IO.Path]::GetFileName($dir) -cnotmatch '\Atfi-outlook-alt-[a-f0-9]{32}\z' -or
        -not [string]::Equals([IO.Path]::GetDirectoryName($dir),$temp,[StringComparison]::OrdinalIgnoreCase)) {throw 'TFI_OOM_SCOPE'}
    $file=[IO.FileInfo]::new($full)
    if (-not $file.Exists -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        [IO.DriveInfo]::new([IO.Path]::GetPathRoot($full)).DriveType -ne [IO.DriveType]::Fixed) {throw 'TFI_OOM_SCOPE'}
    $parent=$file.Directory
    while ($null -ne $parent) {
        if (-not $parent.Exists -or ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_OOM_SCOPE'}
        $parent=$parent.Parent
    }
    return $full
}
function Close-TfiOomReference($Value) {
    if ($null -ne $Value -and [Runtime.InteropServices.Marshal]::IsComObject($Value)) {
        try {$null=[Runtime.InteropServices.Marshal]::ReleaseComObject($Value)} catch {}
    }
}
function Get-TfiOomLocalDate([datetime]$Value) {
    # Outlook expõe diversas datas em hora local; não inventar offset ou UTC.
    $Value.ToString('yyyy-MM-ddTHH:mm:ss.fffffff',[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiOomUtcDate([datetime]$Value) {
    # Somente para propriedades explicitamente documentadas como UTC.
    [datetime]::SpecifyKind($Value,[DateTimeKind]::Utc).ToString('o',[Globalization.CultureInfo]::InvariantCulture)
}
function Get-TfiOutlookClassicLabSnapshot {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$LabPstPath,
        [Parameter(Mandatory)][ValidateSet('OutlookEmail','OutlookAgenda')][string]$Surface,
        [ValidateRange(1,100)][int]$MaxItems=100,[switch]$AuthorizedFictionalLab,
        [switch]$ReadLabBody)
    $ErrorActionPreference='Stop'
    $app=$explorer=$folder=$store=$items=$item=$null
    $watch=[Diagnostics.Stopwatch]::StartNew()
    try {
        if (-not $AuthorizedFictionalLab) {throw 'TFI_OOM_AUTHORIZATION'}
        Assert-TfiOomEnvironment
        $expected=Assert-TfiOomLabPath $LabPstPath
        # Não inicia Outlook, não executa Logon, não procura contas, pastas ou caches.
        $app=[Runtime.InteropServices.Marshal]::GetActiveObject('Outlook.Application')
        $explorer=$app.ActiveExplorer()
        if ($null -eq $explorer) {throw 'TFI_OOM_SELECTION'}
        $folder=$explorer.CurrentFolder
        if ($null -eq $folder) {throw 'TFI_OOM_SELECTION'}
        $store=$folder.Store
        if ($null -eq $store -or [int]$store.ExchangeStoreType -ne 3 -or
            -not [string]::Equals([string]$store.FilePath,$expected,[StringComparison]::OrdinalIgnoreCase)) {throw 'TFI_OOM_SCOPE'}
        $name=if ($Surface -ceq 'OutlookEmail') {'TFI-LAB-MAIL'} else {'TFI-LAB-CALENDAR'}
        $itemType=if ($Surface -ceq 'OutlookEmail') {0} else {1}
        $class=if ($Surface -ceq 'OutlookEmail') {43} else {26}
        if ([string]$folder.Name -cne $name -or [int]$folder.DefaultItemType -ne $itemType) {throw 'TFI_OOM_SELECTION'}
        $storeId=[string]$folder.StoreID
        $folderId=[string]$folder.EntryID
        if (-not $storeId.Length -or -not $folderId.Length) {throw 'TFI_OOM_IDENTITY'}
        $binding=Get-TfiOomHash (Get-TfiOomJson @($Surface,$storeId,$folderId,[bool]$ReadLabBody))
        $items=$folder.Items
        # Não expandir séries (Count pode ser indefinido com IncludeRecurrences).
        $count=[int]$items.Count
        if ($count -lt 0 -or $count -gt $MaxItems) {throw 'TFI_OOM_LIMIT'}
        $rows=[Collections.Generic.List[object]]::new()
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $bytes=0L
        for ($i=1;$i -le $count;$i++) {
            try {
                $item=$items.Item($i)
                if ($null -eq $item -or [int]$item.Class -ne $class) {throw 'TFI_OOM_CLASS'}
                $subject=[string]$item.Subject
                # Segunda barreira de laboratório: todo registro deve ter marca fictícia.
                if (-not $subject.StartsWith('TFI-LAB-',[StringComparison]::Ordinal) -or $subject.Length -gt 512) {throw 'TFI_OOM_FIXTURE'}
                $entry=[string]$item.EntryID
                if (-not $entry.Length -or $entry.Length -gt 8192) {throw 'TFI_OOM_IDENTITY'}
                $id=Get-TfiOomHash (Get-TfiOomJson @($storeId,$entry))
                if (-not $seen.Add($id)) {throw 'TFI_OOM_UNSTABLE'}
                $data=[ordered]@{Subject=$subject;LastModifiedLocal=(Get-TfiOomLocalDate $item.LastModificationTime)}
                if ($Surface -ceq 'OutlookEmail') {
                    $data['ConversationId']=[string]$item.ConversationID
                    $data['Sent']=[bool]$item.Sent
                    $data['SentLocal']=Get-TfiOomLocalDate $item.SentOn
                    $data['ReceivedLocal']=Get-TfiOomLocalDate $item.ReceivedTime
                    $data['Direction']='Unknown'
                    $data['Body']=$null
                    if ($ReadLabBody) {
                        # Propriedade protegida pelo Object Model Guard. Não alterar políticas.
                        $body=[string]$item.Body
                        if ($body.Length -gt 16384) {throw 'TFI_OOM_LIMIT'}
                        $data['Body']=$body
                    }
                } else {
                    $globalId=[string]$item.GlobalAppointmentID
                    $data['GlobalAppointmentIdHash']=if ($globalId.Length) {Get-TfiOomHash $globalId} else {$null}
                    $data['StartUtc']=Get-TfiOomUtcDate $item.StartUTC
                    $data['EndUtc']=Get-TfiOomUtcDate $item.EndUTC
                    $data['DurationMinutes']=[int]$item.Duration
                    $data['IsRecurring']=[bool]$item.IsRecurring
                    $data['RecurrenceState']=[int]$item.RecurrenceState
                    $data['MeetingStatus']=[int]$item.MeetingStatus
                    $data['BusyStatus']=[int]$item.BusyStatus
                    $data['AllDay']=[bool]$item.AllDayEvent
                    $data['OccurrenceCoverage']='NotExpanded'
                }
                $serialized=Get-TfiOomJson $data
                $bytes+=[Text.Encoding]::UTF8.GetByteCount($serialized)
                if ($bytes -gt 4194304) {throw 'TFI_OOM_LIMIT'}
                $rows.Add([pscustomobject]@{Id=$id;Fingerprint=(Get-TfiOomHash $serialized);Data=[pscustomobject]$data})
            } finally {Close-TfiOomReference $item;$item=$null}
        }
        if ([int]$items.Count -ne $count) {throw 'TFI_OOM_UNSTABLE'}
        return [pscustomobject]@{Schema='TFI.OutlookClassicLab.Snapshot/1.0';SourceMode='LocalLab';Surface=$Surface
            Binding=$binding;State=if ($rows.Count) {'Available'} else {'Idle'};Coverage='Unknown'
            ObservedUtc=[datetime]::UtcNow.ToString('o');Records=$rows.ToArray();ElapsedMs=$watch.ElapsedMilliseconds;Error=$null}
    } catch {
        $code=$_.Exception.Message
        if ($code -cnotmatch '\ATFI_OOM_[A-Z_]+\z') {$code='TFI_OOM_UNAVAILABLE'}
        return [pscustomobject]@{Schema='TFI.OutlookClassicLab.Snapshot/1.0';SourceMode='LocalLab';Surface=$Surface
            Binding=$null;State='Unavailable';Coverage='Unknown';ObservedUtc=[datetime]::UtcNow.ToString('o')
            Records=@();ElapsedMs=$watch.ElapsedMilliseconds;Error=$code}
    } finally {
        Close-TfiOomReference $item;Close-TfiOomReference $items;Close-TfiOomReference $store
        Close-TfiOomReference $folder;Close-TfiOomReference $explorer;Close-TfiOomReference $app
        $watch.Stop()
    }
}
function Get-TfiOomSnapshotIndex($Snapshot) {
    if ($null -eq $Snapshot -or $Snapshot.Schema -cne 'TFI.OutlookClassicLab.Snapshot/1.0' -or
        $Snapshot.SourceMode -cne 'LocalLab' -or $Snapshot.Surface -cnotin @('OutlookEmail','OutlookAgenda') -or
        $Snapshot.Binding -cnotmatch '\A[a-f0-9]{64}\z' -or $Snapshot.State -cnotin @('Available','Idle') -or
        $Snapshot.Coverage -cne 'Unknown' -or $null -ne $Snapshot.Error -or $Snapshot.Records.Count -gt 100 -or
        (($Snapshot.Records.Count -eq 0) -ne ($Snapshot.State -ceq 'Idle'))) {throw 'TFI_OOM_SNAPSHOT'}
    $index=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($r in $Snapshot.Records) {
        if ($r.Id -cnotmatch '\A[a-f0-9]{64}\z' -or $r.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z' -or
            $index.ContainsKey($r.Id)) {throw 'TFI_OOM_SNAPSHOT'}
        $index.Add($r.Id,$r.Fingerprint)
    }
    # Hashtable/dicionário é devolvido como objeto, inclusive quando vazio.
    return ,$index
}
function Compare-TfiOutlookClassicLabSnapshot {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Previous,[Parameter(Mandatory)]$Current)
    $ErrorActionPreference='Stop'
    try {
        $before=Get-TfiOomSnapshotIndex $Previous
        $after=Get-TfiOomSnapshotIndex $Current
        if ($Previous.Binding -cne $Current.Binding -or $Previous.Surface -cne $Current.Surface) {throw 'TFI_OOM_IDENTITY'}
        $changes=[Collections.Generic.List[object]]::new()
        foreach ($id in @($after.Keys | Sort-Object)) {
            $kind=if (-not $before.ContainsKey($id)) {'ObservedNew'} elseif ($before[$id] -cne $after[$id]) {'ObservedChanged'} else {'Unchanged'}
            if ($kind -cne 'Unchanged') {$changes.Add([pscustomobject]@{Id=$id;Kind=$kind})}
        }
        foreach ($id in @($before.Keys | Sort-Object)) {
            if (-not $after.ContainsKey($id)) {$changes.Add([pscustomobject]@{Id=$id;Kind='NotObserved'})}
        }
        # Ausência em amostra não comprova exclusão; sem checkpoint ou emissão analítica.
        [pscustomobject]@{State='Compared';Coverage='Unknown';Changes=$changes.ToArray();Error=$null}
    } catch {
        $code=$_.Exception.Message
        if ($code -cnotmatch '\ATFI_OOM_[A-Z_]+\z') {$code='TFI_OOM_SNAPSHOT'}
        [pscustomobject]@{State='Unavailable';Coverage='Unknown';Changes=@();Error=$code}
    }
}
Export-ModuleMember -Function Get-TfiOutlookClassicLabSnapshot,Compare-TfiOutlookClassicLabSnapshot
