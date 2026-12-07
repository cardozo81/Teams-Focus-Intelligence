# Composição ALT-05. Somente corpora fechados de laboratório.
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'CalendarPlans.ps1')
Import-Module (Join-Path $PSScriptRoot 'adapters/input/TFI.Source.Local/TFI.Source.Local.psd1') -ErrorAction Stop
$script:alt05Encoding=[Text.UTF8Encoding]::new($false,$true)
$script:alt05LF=[string][char]10
function ConvertTo-TfiAlt05Json($Value) {ConvertTo-Json -InputObject $Value -Depth 20 -Compress}
function New-TfiAlt05Plan([string]$LabId,$FromUtc=$null) {
    if ($LabId -cnotmatch '\A[a-f0-9]{32}\z') {throw 'TFI_ALT05_LAB_ID'}
    if ($null -ne $FromUtc) {$FromUtc=Get-TfiOutlookUtc $FromUtc}
    $cfg=Read-TfiSyntheticFixture 'config/synthetic.example.json'
    $cfg.InstanceId='alt05-teams';$cfg.ScenarioIds=@('SIM-024');$cfg.BurstCount=14;$cfg.Cycles=1
    $teams=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $cfg -BatchSize 100
    if ($teams.Error -or -not $teams.IsComplete -or $teams.Events.Count -ne 14) {throw 'TFI_ALT05_CORPUS'}
    $settings=Read-TfiSyntheticFixture 'config/multichannel.calendar.synthetic.example.json'
    $settings.Outlook.InstanceId='alt05-outlook';$settings.Outlook.Enabled=$true;$settings.Outlook.FromUtc=$FromUtc
    $settings.Calendar.Enabled=$true;$settings.Calendar.FromUtc=$FromUtc
    $calendar=ConvertTo-TfiCalendarSettings $settings.Calendar
    $mail=Get-TfiOutlookCorpus -Semantic
    $streams=[ordered]@{};$domains=[ordered]@{}
    function Add-Stream([string]$Key,[string]$Surface) {
        $id='alt05-'+$Key
        $folder='tfi-local-alt-'+(Get-TfiOutlookHash ('TFI.ALT05.Feed/1.0|'+$LabId+'|'+$Key)).Substring(0,32)
        $streams[$Key]=[pscustomobject]@{Key=$Key;Surface=$Surface;InstanceId=$id
            Directory=(Join-Path ([IO.Path]::GetTempPath()) $folder)
            Events=[Collections.Generic.List[object]]::new();Lines=[Collections.Generic.List[string]]::new()}
        $streams[$Key].Lines.Add((ConvertTo-TfiAlt05Json ([ordered]@{Schema='TFI.LocalFeed/1.0';Mode='SyntheticLab';Surface=$Surface;InstanceId=$id})))
    }
    function Add-Record([string]$Key,$Event,$Map) {
        $stream=$streams[$Key];$stream.Events.Add($Event);$n=$stream.Events.Count
        $stream.Lines.Add((ConvertTo-TfiAlt05Json ([ordered]@{Sequence=$n;Payload=$Event})))
        $Map.Add([pscustomobject]@{Stream=$Key;Position=$n})
    }
    foreach ($key in @('teams','outlook')) {
        $surface=if ($key -ceq 'teams') {'TeamsMessages'} else {'OutlookEmail'}
        Add-Stream $key $surface
        $events=if ($key -ceq 'teams') {$teams.Events} else {$mail.Events}
        $map=[Collections.Generic.List[object]]::new()
        foreach ($e in $events) {Add-Record $key $e $map}
        $domains[$key]=[pscustomobject]@{Key=$key;Map=$map.ToArray();Streams=@($key)}
    }
    foreach ($entry in $calendar.Sources) {
        $key=$entry.Id;$corpus=Get-TfiCalendarCorpus $key
        $map=[Collections.Generic.List[object]]::new();$keys=[Collections.Generic.List[string]]::new()
        foreach ($row in $corpus.Events) {
            $surface=if ($row.Surface -ceq 'TeamsMessage') {'TeamsMessages'} else {$row.Surface}
            $streamKey=$key+'-'+$surface
            if (-not $streams.Contains($streamKey)) {Add-Stream $streamKey $surface;$keys.Add($streamKey)}
            Add-Record $streamKey $row $map
        }
        $domains[$key]=[pscustomobject]@{Key=$key;Map=$map.ToArray();Streams=$keys.ToArray()}
    }
    $fingerprints=@(foreach ($stream in $streams.Values) {
        [ordered]@{Key=$stream.Key;Surface=$stream.Surface;Count=$stream.Events.Count
            DirectoryHash=(Get-TfiOutlookHash $stream.Directory);Hash=(Get-TfiOutlookHash (($stream.Lines.ToArray() -join $script:alt05LF)+$script:alt05LF))}
    })
    $maps=@(foreach ($domain in $domains.Values) {
        [ordered]@{Domain=$domain.Key;Hash=(Get-TfiOutlookHash (ConvertTo-TfiAlt05Json $domain.Map))}
    })
    $engineConfig=@(foreach ($rel in @('config/application.example.json','config/channel-profiles/teams.synthetic.json',
        'config/dictionaries/product.sem03h3.synthetic.json','config/dictionaries/teams.default.json',
        'config/dictionaries/personal.general.example.json','config/dictionaries/personal.teams.example.json')) {
        [ordered]@{Path=$rel;Hash=(Get-FileHash -LiteralPath (Join-Path $script:tfiSyntheticRoot $rel) -Algorithm SHA256).Hash.ToLowerInvariant()}
    })
    $pin=Get-TfiOutlookHash (ConvertTo-TfiAlt05Json ([ordered]@{Schema='TFI.ALT05.Plan/1.0';LabId=$LabId;FromUtc=$FromUtc
        TeamsConfiguration=$cfg;ProductProfile='sem03h3-product-1.0';Outlook=$settings.Outlook;OutlookCorpus=$mail.Fingerprint
        Calendar=$calendar;Streams=$fingerprints;DomainMaps=$maps;EngineConfiguration=$engineConfig}))
    [pscustomobject]@{Name=('wave04-cal-alt05-'+$LabId);LabId=$LabId;FromUtc=$FromUtc;Fingerprint=$pin
        TeamsConfiguration=$cfg;TeamsReference=$teams;Outlook=$settings.Outlook;Calendar=$calendar;Streams=$streams;Domains=$domains}
}
function Get-TfiAlt05Prefix($Stream,[int]$Position) {
    if ($Position -lt 0 -or $Position -gt $Stream.Events.Count) {throw 'TFI_ALT05_POSITION'}
    $lines=$Stream.Lines.ToArray()
    ($lines[0..$Position] -join $script:alt05LF)+$script:alt05LF
}
function Get-TfiAlt05Cursor($Stream,[int]$Position) {
    [string]$Position+':'+(Get-TfiOutlookHash (Get-TfiAlt05Prefix $Stream $Position))
}
function Assert-TfiAlt05Feed($Stream) {
    $null=& (Get-Module TFI.Source.Local) {param($p) Assert-TfiLocalLabRoot $p} $Stream.Directory
    & (Get-Module TFI.Persistence) {
        param($d)
        Assert-TfiPrivateAcl $d $true
        Assert-TfiDbFiles (Join-Path $d 'tfi-feed.jsonl')
    } $Stream.Directory
}
function Write-TfiAlt05Feed($Stream,[int]$Through,[switch]$Create) {
    if ($Create) {
        if (Test-Path -LiteralPath $Stream.Directory) {throw 'TFI_ALT05_FEED_EXISTS'}
        & (Get-Module TFI.Persistence) {param($p) New-TfiPrivateDirectory $p} $Stream.Directory
    }
    Assert-TfiAlt05Feed $Stream
    $path=Join-Path $Stream.Directory 'tfi-feed.jsonl'
    $mode=if ($Create) {'CreateNew'} else {'Open'}
    $file=[IO.File]::Open($path,$mode,'ReadWrite','None')
    try {
        if ($file.Length -gt 4194304) {throw 'TFI_ALT05_FEED_LIMIT'}
        $old=0
        if (-not $Create) {
            $bytes=New-Object byte[] ([int]$file.Length);$offset=0
            while ($offset -lt $bytes.Length) {
                $n=$file.Read($bytes,$offset,$bytes.Length-$offset);if ($n -le 0) {throw 'TFI_ALT05_FEED_READ'}
                $offset+=$n
            }
            $text=$script:alt05Encoding.GetString($bytes)
            if (-not $text.EndsWith($script:alt05LF)) {throw 'TFI_ALT05_FEED_PREFIX'}
            $old=$text.Split([char]10).Length-2
            if ($old -lt 0 -or $old -gt $Stream.Events.Count -or $text -cne (Get-TfiAlt05Prefix $Stream $old)) {throw 'TFI_ALT05_FEED_PREFIX'}
        }
        $end=[Math]::Min($Through,$Stream.Events.Count)
        if ($end -lt $old) {throw 'TFI_ALT05_NO_REWIND'}
        $next=Get-TfiAlt05Prefix $Stream $end
        $suffix=if ($Create) {$next} else {$next.Substring((Get-TfiAlt05Prefix $Stream $old).Length)}
        $append=$script:alt05Encoding.GetBytes($suffix)
        $file.Write($append,0,$append.Length);$file.Flush($true)
    } finally {$file.Dispose()}
    Assert-TfiAlt05Feed $Stream
    $end
}
function Read-TfiAlt05Slice($Stream,[int]$Position,[int]$Count) {
    if ($Count -lt 0 -or $Count -gt 7 -or $Position+$Count -gt $Stream.Events.Count) {throw 'TFI_ALT05_SLICE'}
    try {
        Assert-TfiAlt05Feed $Stream
        $cursor=Get-TfiAlt05Cursor $Stream $Position
        $local=TFI.Source.Local\Get-TfiLocalLabBatch -Directory $Stream.Directory -Surface $Stream.Surface -InstanceId $Stream.InstanceId -Cursor $cursor -BatchSize ([Math]::Max(1,$Count)) -SyntheticLab
        if ($local.State -ceq 'Unavailable') {return [pscustomobject]@{State='Unavailable';Records=@()}}
        if ($local.Schema -cne 'TFI.LocalFeed.Batch/1.0' -or $local.Mode -cne 'SyntheticLab' -or
            $local.Surface -cne $Stream.Surface -or $local.InstanceId -cne $Stream.InstanceId -or
            $local.Coverage -cne 'Unknown' -or $null -ne $local.Error -or $local.Records -isnot [array] -or
            $local.State -cnotin @('Available','Idle') -or ($local.State -ceq 'Idle') -ne ($local.Records.Count -eq 0)) {throw 'TFI_ALT05_BATCH'}
        if ($local.Records.Count -gt $Count) {throw 'TFI_ALT05_EXTRA'}
        $end=$Position+$local.Records.Count
        if ($local.NextCursor -cne (Get-TfiAlt05Cursor $Stream $end)) {throw 'TFI_ALT05_PREFIX'}
        for ($i=0;$i -lt $local.Records.Count;$i++) {
            if ((ConvertTo-TfiAlt05Json $local.Records[$i]) -cne (ConvertTo-TfiAlt05Json $Stream.Events[$Position+$i])) {throw 'TFI_ALT05_PAYLOAD'}
        }
        if ($local.Records.Count -lt $Count) {return [pscustomobject]@{State='WaitingForFixture';Records=@()}}
        [pscustomobject]@{State=if ($Count) {'Available'} else {'FixtureComplete'};Records=$local.Records}
    } catch {[pscustomobject]@{State='Unavailable';Records=@()}}
}
function Read-TfiAlt05Domain($Plan,$Domain,[int]$Position,[int]$Size) {
    if ($Position -lt 0 -or $Position -gt $Domain.Map.Count) {throw 'TFI_ALT05_POSITION'}
    $end=[Math]::Min($Domain.Map.Count,$Position+$Size)
    $buffers=@{};$starts=@{}
    foreach ($key in $Domain.Streams) {
        $prior=0;$count=0
        for ($i=0;$i -lt $end;$i++) {
            if ($Domain.Map[$i].Stream -ceq $key) {if ($i -lt $Position) {$prior++} else {$count++}}
        }
        # Prefixos de streams inativos serão conferidos antes de nova admissão; EOF somente quando o corpus daquela origem terminou.
        if ($count -eq 0 -and $prior -lt $Plan.Streams[$key].Events.Count) {continue}
        $slice=Read-TfiAlt05Slice $Plan.Streams[$key] $prior $count
        if ($slice.State -cnotin @('Available','FixtureComplete')) {
            return [pscustomobject]@{Schema='TFI.Acquisition.LabBatch/1.0';Mode='SyntheticLab';Domain=$Domain.Key
                State=$slice.State;Position=$Position;Next=$Position;Events=@();Coverage='Unknown';BlockedStream=$key}
        }
        $buffers[$key]=$slice.Records;$starts[$key]=$prior
    }
    $records=@(for ($i=$Position;$i -lt $end;$i++) {
        $m=$Domain.Map[$i];$buffers[$m.Stream][$m.Position-$starts[$m.Stream]-1]
    })
    [pscustomobject]@{Schema='TFI.Acquisition.LabBatch/1.0';Mode='SyntheticLab';Domain=$Domain.Key
        State=if ($end -eq $Position) {'FixtureComplete'} else {'Available'};Position=$Position;Next=$end
        Events=$records;Coverage='Unknown';BlockedStream=$null}
}
function Get-TfiAlt05DatabaseId($Store) {
    & (Get-Module TFI.Persistence) {param($s) Invoke-TfiSql $s.Connection 'SELECT database_id FROM database_identity WHERE singleton=1' @{} Scalar} $Store
}
function Assert-TfiAlt05Partitions($Store) {
    & (Get-Module TFI.Persistence) {
        param($s)
        $db=$s.Connection
        if ((Invoke-TfiSql $db 'PRAGMA user_version' @{} Scalar) -ne 5 -or
            (Invoke-TfiSql $db "SELECT count(*) FROM channel_instance WHERE instance='alt05-teams' COLLATE BINARY" @{} Scalar) -ne 1 -or
            (Invoke-TfiSql $db 'SELECT count(*) FROM channel_instance' @{} Scalar) -ne 1 -or
            (Invoke-TfiSql $db "SELECT count(*) FROM outlook_instance WHERE instance='alt05-outlook' COLLATE BINARY" @{} Scalar) -ne 1 -or
            (Invoke-TfiSql $db 'SELECT count(*) FROM outlook_instance' @{} Scalar) -ne 1 -or
            (Invoke-TfiSql $db "SELECT count(*) FROM cal_source WHERE source IN ('cal-shared','cal-independent')" @{} Scalar) -ne 2 -or
            (Invoke-TfiSql $db 'SELECT count(*) FROM cal_source' @{} Scalar) -ne 2) {throw 'TFI_ALT05_PARTITION'}
    } $Store
}
function New-TfiAlt05Sessions($Store,$Plan,[switch]$DirectReference) {
    $reader=$null
    if (-not $DirectReference) {$reader={param($Cursor,$Size) throw 'TFI_ALT05_READER_REQUIRED'}}
    $teams=New-TfiSyntheticPersistenceSession -Store $Store -SourceConfiguration $Plan.TeamsConfiguration -InitialUtc $Plan.FromUtc -SourceReader $reader -ProductProfile 'sem03h3-product-1.0'
    $mail=New-TfiOutlookSession $Store $Plan.Outlook
    $cal=@{}
    foreach ($entry in $Plan.Calendar.Sources) {$cal[$entry.Id]=New-TfiCalendarSession $Store $entry $Plan.Calendar}
    [pscustomobject]@{Teams=$teams;Outlook=$mail;Calendar=$cal}
}
function Get-TfiAlt05Frontier($Store,$Plan,$Sessions,[string]$Key) {
    if ($Key -ceq 'teams') {
        $s=Get-TfiPersistenceState $Store $Plan.TeamsConfiguration.InstanceId;$pos=0
        if ($s.cursor.Length) {
            if ($s.cursor -cnotmatch '\A(0|[1-9][0-9]{0,3}):[a-f0-9]{64}\z') {throw 'TFI_ALT05_TEAMS_CURSOR'}
            $pos=[int]$Matches[1]
            if ($s.cursor -cne (Get-TfiAlt05Cursor $Plan.Streams['teams'] $pos)) {throw 'TFI_ALT05_TEAMS_CURSOR'}
        }
        [pscustomobject]@{Position=$pos;Generation=$s.generation;Confirmed=$s.confirmed;Projected=$s.projected;Cursor=$s.cursor}
    } else {
        $s=if ($Key -ceq 'outlook') {Get-TfiOutlookState $Sessions.Outlook} else {Get-TfiCalendarState $Sessions.Calendar[$Key]}
        [pscustomobject]@{Position=[int]$s.position;Generation=$s.generation;Confirmed=$s.confirmed;Projected=$s.confirmed;Cursor=$null}
    }
}
function Invoke-TfiAlt05Domain($Store,$Plan,$Sessions,[string]$Key,[int]$Size,[string]$Fault) {
    $before=Get-TfiAlt05Frontier $Store $Plan $Sessions $Key
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $batch=Read-TfiAlt05Domain $Plan $Plan.Domains[$Key] $before.Position $Size
    $acquireMs=$watch.Elapsed.TotalMilliseconds;$state=$batch.State;$errorCode=$null
    if ($batch.State -ceq 'Available') {
        try {
            $finished=$batch.Next -eq $Plan.Domains[$Key].Map.Count
            if ($Key -ceq 'teams') {
                $next=Get-TfiAlt05Cursor $Plan.Streams['teams'] $batch.Next
                $envelope=[pscustomobject]@{State=if ($finished) {'Completed'} else {'Available'};Capabilities=$Plan.TeamsReference.Capabilities
                    Events=$batch.Events;NextCursor=$next;IsComplete=$finished;Error=$null}
                $expectedCursor=$before.Cursor;$expectedSize=$Size
                $reader={
                    param($Cursor,$RequestedSize)
                    if ($Cursor -cne $expectedCursor -or $RequestedSize -ne $expectedSize) {throw 'TFI_ALT05_STALE'}
                    $envelope
                }.GetNewClosure()
                $old=$Sessions.Teams.ReadBatch;$Sessions.Teams.ReadBatch=$reader
                try {
                    $null=Invoke-TfiPersistentBatch -Session $Sessions.Teams -ProcessedAtUtc ([datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)) -BatchSize $Size -Fault $Fault
                } finally {$Sessions.Teams.ReadBatch=$old}
            } else {
                $rows=@($batch.Events | Where-Object {$null -eq $Plan.FromUtc -or $_.ObservedUtc -cge $Plan.FromUtc})
                if ($Key -ceq 'outlook') {
                    $acquired=[pscustomobject]@{Events=$rows;Position=$before.Position;Generation=$before.Generation;Next=$batch.Next;Complete=$finished}
                    $null=Invoke-TfiOutlookBatch $Sessions.Outlook -Size $Size -AcquiredBatch $acquired -Fault $Fault
                } else {
                    $acquired=[pscustomobject]@{Position=$before.Position;Generation=$before.Generation;Next=$batch.Next;Complete=$finished;Events=$rows}
                    $null=Invoke-TfiCalendarBatch $Sessions.Calendar[$Key] -Size $Size -AcquiredBatch $acquired -Fault $Fault
                }
            }
            $state='Committed'
        } catch {
            $state='CommitUncertain';$code=$_.Exception.Message
            $errorCode=if ($code -cmatch '\ATFI_[A-Z0-9_]+\z') {$code} else {'TFI_ALT05_COMMIT'}
        }
    }
    $after=Get-TfiAlt05Frontier $Store $Plan $Sessions $Key
    if ($after.Position -lt $before.Position -or $after.Position -gt $batch.Next -or
        ($state -ceq 'Committed' -and $after.Position -ne $batch.Next) -or
        ($batch.State -cne 'Available' -and $after.Position -ne $before.Position)) {throw 'TFI_ALT05_DURABLE_FRONTIER'}
    [pscustomobject]@{Domain=$Key;State=$state;Position=$after.Position;Expected=$Plan.Domains[$Key].Map.Count
        Confirmed=$after.Confirmed;Projected=$after.Projected;Advance=$after.Position-$before.Position;BlockedStream=$batch.BlockedStream
        AcquisitionMs=$acquireMs;TotalMs=$watch.Elapsed.TotalMilliseconds;Error=$errorCode}
}
function Get-TfiAlt05Snapshot($Store,$Plan,$Sessions,$Last,[int]$Rounds,[string]$RunState,[double]$Elapsed) {
    $domains=@(foreach ($key in $Plan.Domains.Keys) {
        $f=Get-TfiAlt05Frontier $Store $Plan $Sessions $key;$l=$Last[$key]
        [pscustomobject]@{Domain=$key;Position=$f.Position;Expected=$Plan.Domains[$key].Map.Count
            Confirmed=$f.Confirmed;Projected=$f.Projected;Generation=$f.Generation
            State=if ($null -eq $l) {'NotPolled'} else {$l.State}
            Error=if ($null -eq $l) {$null} else {$l.Error}
            BlockedStream=if ($null -eq $l) {$null} else {$l.BlockedStream}
            AcquisitionMs=if ($null -eq $l) {$null} else {$l.AcquisitionMs}
            TotalMs=if ($null -eq $l) {$null} else {$l.TotalMs}}
    })
    $streams=@(foreach ($key in $Plan.Streams.Keys) {
        $stream=$Plan.Streams[$key];$count=0
        foreach ($domain in $domains) {
            $map=$Plan.Domains[$domain.Domain].Map
            for ($i=0;$i -lt $domain.Position;$i++) {if ($map[$i].Stream -ceq $key) {$count++}}
        }
        $role=if ($key -cin @('teams','outlook')) {'Message'} elseif ($stream.Surface -cin @('TeamsAgenda','OutlookAgenda')) {'CalendarOccurrence'} else {'CalendarNotice'}
        [pscustomobject]@{Key=$key;Surface=$stream.Surface;Role=$role;Traversed=$count;Expected=$stream.Events.Count}
    })
    $logical=@(foreach ($surface in @('TeamsMessages','OutlookEmail','TeamsAgenda','OutlookAgenda')) {
        $count=0;$expected=0
        foreach ($domain in $domains) {
            $map=$Plan.Domains[$domain.Domain].Map
            for ($i=0;$i -lt $map.Count;$i++) {
                if ($Plan.Streams[$map[$i].Stream].Surface -ceq $surface) {$expected++;if ($i -lt $domain.Position) {$count++}}
            }
        }
        [pscustomobject]@{Surface=$surface;ConfirmedFixtureRecords=$count;ExpectedFixtureRecords=$expected;RealCoverage='Unknown';CanAcquireReal=$false}
    })
    [pscustomobject]@{Schema='TFI.Acquisition.LabStatus/1.0';Mode='SyntheticLab';RealSources='Prohibited';RealCoverage='Unknown'
        RunState=$RunState;Rounds=$Rounds;ElapsedMs=$Elapsed;ObservedUtc=[datetime]::UtcNow.ToString('o');Domains=$domains;Surfaces=$logical;Streams=$streams
        FixtureFrontiersComplete=(@($domains | Where-Object {$_.Position -ne $_.Expected -or $_.Projected -ne $_.Confirmed}).Count -eq 0)}
}
function Get-TfiAlt05Analytics($Store,$Plan,$Sessions) {
    $team=Get-TfiPersistenceIndicators -Store $Store -Instance $Plan.TeamsConfiguration.InstanceId -SnapshotSummary
    $mail=Get-TfiOutlookInsights $Sessions.Outlook
    $agenda=Get-TfiCalendarInsights $Store $Plan.Calendar
    [pscustomobject]@{Schema='TFI.Acquisition.LabAnalytics/1.0';Mode='SyntheticLab'
        Teams=[pscustomobject]@{Observations=$team.Summary.Observations;Deliveries=$team.Summary.Deliveries;Revisions=$team.Summary.Revisions;Identities=$team.Summary.Identities;Backlog=$team.Backlog}
        Outlook=$mail.Summary
        Calendar=[pscustomobject]@{Observations=$agenda.Summary.Observations;Deliveries=$agenda.Summary.Deliveries;Coverage=$agenda.Coverage
            GrossMinutes=$agenda.Summary.GrossMinutes;OccupiedMinutes=$agenda.Summary.OccupiedMinutes;MeetingOccupiedMinutes=$agenda.Summary.MeetingOccupiedMinutes
            OccupancyPercent=$agenda.Summary.OccupancyPercent}
        RealCoverage='Unknown'}
}
function Write-TfiAlt05Report($Store,$Snapshot) {
    $enc={param($v) [Net.WebUtility]::HtmlEncode([string]$v)}
    $rows=@(foreach ($d in $Snapshot.Domains) {
        '<tr><td>'+(& $enc $d.Domain)+'</td><td>'+(& $enc $d.State)+'</td><td>'+(& $enc $d.Position)+' / '+(& $enc $d.Expected)+'</td><td>'+(& $enc $d.Confirmed)+'</td><td>'+(& $enc $d.Projected)+'</td><td>'+(& $enc $d.BlockedStream)+'</td></tr>'
    }) -join ''
    $logical=@(foreach ($s in $Snapshot.Surfaces) {
        '<tr><td>'+(& $enc $s.Surface)+'</td><td>'+(& $enc $s.ConfirmedFixtureRecords)+' / '+(& $enc $s.ExpectedFixtureRecords)+'</td><td>Desconhecida</td><td>Bloqueada</td></tr>'
    }) -join ''
    $html='<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src ''none''; style-src ''unsafe-inline''; form-action ''none''; base-uri ''none''"><title>TFI | Aquisição — laboratório</title><style>body{font:14px/1.5 Segoe UI,Arial,sans-serif;background:#f5f6f8;color:#202b38;margin:0}main{max-width:1200px;margin:auto;padding:24px}h1{font-size:26px}.card{background:white;border:1px solid #e1e5e9;border-radius:11px;padding:16px;margin:16px 0;overflow:auto}.notice{background:#fff7e8;border-left:3px solid #b88740;padding:12px}table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:8px;border-bottom:1px solid #e1e5e9}small{color:#596775}</style><main><h1>TFI — Monitor de aquisição</h1><p class="notice">Laboratório fictício. Não há cobertura ou aquisição real comprovada. Registros de agenda por superfície não são reuniões únicas nem minutos de ocupação.</p><div class="card"><h2>Estado do ciclo</h2><p>'+(& $enc $Snapshot.RunState)+'</p><small>'+(& $enc $Snapshot.ObservedUtc)+' | '+(& $enc $Snapshot.Rounds)+' rodada(s)</small></div><div class="card"><h2>Fronteiras duráveis por domínio físico</h2><table><thead><tr><th>Domínio</th><th>Estado observado</th><th>Posição</th><th>Observações</th><th>Projetadas</th><th>Stream bloqueado</th></tr></thead><tbody>'+$rows+'</tbody></table></div><div class="card"><h2>Superfícies lógicas</h2><table><thead><tr><th>Superfície</th><th>Registros fictícios</th><th>Cobertura real</th><th>Aquisição real</th></tr></thead><tbody>'+$logical+'</tbody></table></div></main></html>'
    $streamRows=@(foreach ($s in $Snapshot.Streams) {
        '<tr><td>'+(& $enc $s.Surface)+'</td><td>'+(& $enc $s.Role)+'</td><td>'+(& $enc $s.Traversed)+' / '+(& $enc $s.Expected)+'</td></tr>'
    }) -join ''
    $a=$Snapshot.Analytics
    $metrics='<div class="card"><h2>Indicadores do corpus confirmado</h2><p>Teams: '+(& $enc $a.Teams.Observations)+' observações; '+(& $enc $a.Teams.Identities)+' identidades.</p><p>Outlook: '+(& $enc $a.Outlook.Observations)+' observações; '+(& $enc $a.Outlook.CurrentMessages)+' mensagens atuais.</p><p>Agenda: '+(& $enc $a.Calendar.Observations)+' observações; '+(& $enc $a.Calendar.OccupiedMinutes)+' minutos de ocupação única no recorte do corpus; cobertura do corpus: '+(& $enc $a.Calendar.Coverage)+'.</p><p>Estes números são sintéticos e relativos ao estoque confirmado, não à operação real.</p></div><div class="card"><h2>Streams por função</h2><table><thead><tr><th>Superfície</th><th>Função</th><th>Registros percorridos</th></tr></thead><tbody>'+$streamRows+'</tbody></table></div>'
    $html=$html.Replace('</main>',$metrics+'</main>')
    $style=[regex]::Match($html,'<style>([\s\S]*?)</style>').Groups[1].Value
    $sha=[Security.Cryptography.SHA256]::Create()
    try {$styleHash=[Convert]::ToBase64String($sha.ComputeHash($script:alt05Encoding.GetBytes($style)))}
    finally {$sha.Dispose()}
    $html=$html.Replace("style-src 'unsafe-inline'","style-src 'sha256-"+$styleHash+"'")
    $file=Join-Path $Store.Directory ('alt05-status-'+[guid]::NewGuid().ToString('N')+'.html')
    $bytes=$script:alt05Encoding.GetBytes($html);$handle=[IO.File]::Open($file,'CreateNew','Write','None')
    try {$handle.Write($bytes,0,$bytes.Length);$handle.Flush($true)} finally {$handle.Dispose()}
    $file
}
function Invoke-TfiAlt05Lab {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Initialize','Publish','Run','Status')][string]$Action,
        [Parameter(Mandatory)][string]$LabId,[switch]$AuthorizedFictionalLab,$FromUtc=$null,
        [ValidateRange(0,6000)][int]$Through=6000,[string]$Stream='All',
        [ValidateRange(1,100)][int]$Rounds=1,[ValidateRange(1,7)][int]$BatchSize=7,
        [ValidateRange(0,5000)][int]$PollMilliseconds=0,[ValidateRange(1,3600)][int]$BudgetSeconds=300,
        [ValidateSet('None','BeforeCommit','AfterCommit')][string]$Fault='None',
        [ValidateSet('teams','outlook','cal-shared','cal-independent')][string]$FaultDomain='teams',[switch]$Report)
    $ErrorActionPreference='Stop'
    if (-not $AuthorizedFictionalLab) {throw 'TFI_ALT05_AUTHORIZATION'}
    if ($Action -cnotin @('Initialize','Publish','Run','Status') -or $Fault -cnotin @('None','BeforeCommit','AfterCommit') -or $FaultDomain -cnotin @('teams','outlook','cal-shared','cal-independent')) {throw 'TFI_ALT05_OPTION'}
    if ($Fault -cne 'None' -and ($Action -cne 'Run' -or $Rounds -ne 1)) {throw 'TFI_ALT05_FAULT_SCOPE'}
    $plan=New-TfiAlt05Plan $LabId $FromUtc
    if ($Stream -cne 'All' -and $Stream -cnotin @($plan.Streams.Keys)) {throw 'TFI_ALT05_STREAM'}
    if ($Action -ceq 'Initialize' -and $Stream -cne 'All') {throw 'TFI_ALT05_STREAM'}
    if ($Action -ceq 'Initialize') {
        $target=Join-Path (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'TFI-PERSIST-02') $plan.Name
        if (Test-Path -LiteralPath $target) {throw 'TFI_ALT05_LAB_EXISTS'}
        foreach ($s in $plan.Streams.Values) {if (Test-Path -LiteralPath $s.Directory) {throw 'TFI_ALT05_FEED_EXISTS'}}
    }
    $store=Open-TfiPersistence -Name $plan.Name -Create:($Action -ceq 'Initialize') -Multichannel -OutlookSemantic -Calendar -MaxBatch 7
    try {
        $publication=[Collections.Generic.List[object]]::new()
        $binding=Join-Path $store.Directory 'alt05-binding.json';$identity=Get-TfiAlt05DatabaseId $store
        $expected=ConvertTo-TfiAlt05Json ([ordered]@{Schema='TFI.ALT05.Binding/1.0';LabId=$LabId;DatabaseId=$identity;Fingerprint=$plan.Fingerprint})
        if ($Action -ceq 'Initialize') {
            if (Test-Path -LiteralPath $binding) {throw 'TFI_ALT05_LAB_EXISTS'}
            foreach ($s in $plan.Streams.Values) {
                $written=Write-TfiAlt05Feed $s $Through -Create
                $publication.Add([pscustomobject]@{Stream=$s.Key;PublishedThrough=$written})
            }
            $sessions=New-TfiAlt05Sessions $store $plan;Assert-TfiAlt05Partitions $store
            $file=[IO.File]::Open($binding,'CreateNew','Write','None')
            try {$bytes=$script:alt05Encoding.GetBytes($expected);$file.Write($bytes,0,$bytes.Length);$file.Flush($true)} finally {$file.Dispose()}
        } else {
            & (Get-Module TFI.Persistence) {param($p) Assert-TfiDbFiles $p} $binding
            if (-not [IO.File]::Exists($binding) -or [IO.FileInfo]::new($binding).Length -gt 4096 -or
                [IO.File]::ReadAllText($binding,$script:alt05Encoding) -cne $expected) {throw 'TFI_ALT05_BINDING'}
            Assert-TfiAlt05Partitions $store;$sessions=New-TfiAlt05Sessions $store $plan
        }
        if ($Action -ceq 'Publish') {
            foreach ($s in $plan.Streams.Values) {
                if ($Stream -ceq 'All' -or $Stream -ceq $s.Key) {
                    $written=Write-TfiAlt05Feed $s $Through
                    $publication.Add([pscustomobject]@{Stream=$s.Key;PublishedThrough=$written})
                }
            }
        }
        $last=@{};$clock=[Diagnostics.Stopwatch]::StartNew();$done=0;$runState=$Action
        if ($Action -ceq 'Run') {
            $runState='RoundLimit'
            for ($round=1;$round -le $Rounds;$round++) {
                if ($clock.Elapsed.TotalSeconds -ge $BudgetSeconds) {$runState='CooperativeBudget';break}
                foreach ($key in $plan.Domains.Keys) {
                    if ($clock.Elapsed.TotalSeconds -ge $BudgetSeconds) {$runState='CooperativeBudget';break}
                    $f=if ($key -ceq $FaultDomain) {$Fault} else {'None'}
                    $last[$key]=Invoke-TfiAlt05Domain $store $plan $sessions $key $BatchSize $f
                    Write-Verbose ('ALT05 round='+$round+' domain='+$key+' state='+$last[$key].State+' position='+$last[$key].Position)
                    if ($key -ceq 'teams') {
                        $front=Get-TfiAlt05Frontier $store $plan $sessions $key
                        while ($front.Projected -lt $front.Confirmed) {
                            $projection=Invoke-TfiPersistenceProjection $store $plan.TeamsConfiguration.InstanceId -Limit 7
                            if ($projection.Processed -le 0) {throw 'TFI_ALT05_PROJECTION'}
                            $front=Get-TfiAlt05Frontier $store $plan $sessions $key
                        }
                    }
                }
                $done++
                if ($runState -ceq 'CooperativeBudget') {break}
                if (@($last.Values | Where-Object {$_.State -cne 'FixtureComplete'}).Count -eq 0 -and $last.Count -eq $plan.Domains.Count) {$runState='FixtureComplete';break}
                if ($round -lt $Rounds -and $PollMilliseconds -gt 0) {
                    $left=[Math]::Max(0,($BudgetSeconds-$clock.Elapsed.TotalSeconds)*1000)
                    Start-Sleep -Milliseconds ([int][Math]::Min($PollMilliseconds,$left))
                }
            }
        }
        $snapshot=Get-TfiAlt05Snapshot $store $plan $sessions $last $done $runState $clock.Elapsed.TotalMilliseconds
        $snapshot | Add-Member -NotePropertyName Publication -NotePropertyValue $publication.ToArray()
        if ($Report) {
            $snapshot | Add-Member -NotePropertyName Analytics -NotePropertyValue (Get-TfiAlt05Analytics $store $plan $sessions)
            $snapshot | Add-Member -NotePropertyName ReportPath -NotePropertyValue (Write-TfiAlt05Report $store $snapshot)
        }
        $snapshot
    } finally {Close-TfiPersistence $store}
}
