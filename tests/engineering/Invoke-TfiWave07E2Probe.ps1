#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Root,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [Parameter(Mandatory)][ValidateSet('Parity','Acquisition','Pipeline','Supervisor')][string]$Mode,
    [Parameter(Mandatory)][string]$Output,
    [ValidateSet(70,250,1000,5000,10000,25000)][int]$Size=1000,
    [ValidateRange(30,600)][int]$BudgetSeconds=120,
    [switch]$ProfileStages,[ValidateRange(0,3600)][int]$SupervisorBudgetSeconds=0
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=(Resolve-Path -LiteralPath $Root).Path
$utf8=[Text.UTF8Encoding]::new($false,$true)
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or
        @(git status --porcelain -uall).Count -or [IO.File]::Exists($Output)) {throw 'TFI_7E2_PROBE_IDENTITY'}
    function Read-7E2Fixture([string]$Relative) {
        ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),$utf8))
    }
    function Get-7E2Json($Value) {ConvertTo-Json -InputObject $Value -Depth 20 -Compress}
    function Copy-7E2($Value) {ConvertFrom-Json -InputObject (Get-7E2Json $Value)}
    function Get-7E2Hash($Value) {
        $sha=[Security.Cryptography.SHA256]::Create()
        try {([BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes((Get-7E2Json $Value))))).Replace('-','').ToLowerInvariant()}
        finally {$sha.Dispose()}
    }
    function Assert-7E2([bool]$Pass,[string]$Reason) {if (-not $Pass) {throw "TFI_7E2_PROBE $Reason"}}
    function Get-7E2Stats([double[]]$Samples) {
        $sorted=@($Samples|Sort-Object)
        [pscustomobject]@{Count=$sorted.Count;P50=if ($sorted.Count) {$sorted[[int][math]::Ceiling(.5*$sorted.Count)-1]} else {$null}
            P95=if ($sorted.Count -ge 20) {$sorted[[int][math]::Ceiling(.95*$sorted.Count)-1]} else {$null}
            Max=if ($sorted.Count) {$sorted[-1]} else {$null};Samples=$Samples}
    }
    function New-7E2Config([string]$Id,[string[]]$Scenarios,[int]$Cycles,[int]$Burst) {
        [pscustomobject]@{CatalogVersion='1.0';InstanceId=$Id;Seed=17;StartUtc='2026-12-02T12:00:00Z';IntervalSeconds=1
            Cycles=$Cycles;BurstCount=$Burst;ScenarioIds=$Scenarios}
    }
    Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
    Import-Module (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1') -ErrorAction Stop
    $proc=[Diagnostics.Process]::GetCurrentProcess()
    try {
        $cpu0=$proc.TotalProcessorTime.TotalMilliseconds
        $clock=[Diagnostics.Stopwatch]::StartNew()
        $result=$null
        if ($Mode -ceq 'Parity') {
            Import-Module (Join-Path $root 'src/modules/TFI.Collection/TFI.Collection.psd1') -ErrorAction Stop
            Import-Module (Join-Path $root 'src/modules/TFI.Normalization/TFI.Normalization.psd1') -ErrorAction Stop
            Import-Module (Join-Path $root 'src/modules/TFI.Configuration/TFI.Configuration.psd1') -ErrorAction Stop
            $cfg=New-7E2Config 'wave07e2-parity' @(1..25|ForEach-Object {'SIM-{0:000}' -f $_}) 2 7
            $sequences=@(foreach ($batchSize in @(1,3,7,100)) {
                $cursor='';$batches=[Collections.Generic.List[object]]::new();$observations=0
                for ($i=0;$i -lt 200;$i++) {
                    $batch=Get-TfiSyntheticBatch -Configuration $cfg -Cursor $cursor -BatchSize $batchSize
                    Assert-7E2 ($null -eq $batch.Error) 'source parity acquisition'
                    $batches.Add($batch);$observations+=$batch.Events.Count
                    if ($batch.IsComplete) {break}
                    Assert-7E2 ($cursor -cne $batch.NextCursor) 'source parity cursor'
                    $cursor=$batch.NextCursor
                }
                Assert-7E2 $batch.IsComplete 'source parity finite'
                [pscustomobject]@{BatchSize=$batchSize;Count=$observations;Batches=$batches.Count;Hash=(Get-7E2Hash ($batches.ToArray()))}
            })
            $burst=Get-TfiSyntheticBatch -Configuration (New-7E2Config 'wave07e2-boundaries' @('SIM-024') 1 7) -BatchSize 7
            Assert-7E2 ($burst.IsComplete -and $burst.Events.Count -eq 7) 'boundary fixture'
            $app=Read-7E2Fixture 'config/application.example.json'
            $profile=Read-7E2Fixture 'config/channel-profiles/teams.synthetic.json'
            $cap=$burst.Capabilities
            $declared=Copy-7E2 $cap;$declared.Availability='Unknown';$declared.CoverageStatus='Unknown';$declared.LimitationCodes=@()
            $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$declared}
            $resolved=Resolve-TfiConfiguration -ApplicationConfiguration $app -ChannelProfile $profile -SourcePort $port `
                -ProductDefaults (Read-7E2Fixture 'config/dictionaries/product.default.json') `
                -ChannelDefaults (Read-7E2Fixture 'config/dictionaries/teams.default.json') `
                -UserGeneral (Read-7E2Fixture 'config/dictionaries/personal.general.example.json') `
                -UserChannel (Read-7E2Fixture 'config/dictionaries/personal.teams.example.json') -AsOfUtc '2026-12-02T12:00:00Z'
            Assert-7E2 ($null -eq $resolved.Error) 'configuration resolution'
            $cases=@(foreach ($name in @('valid7','valid3','valid1','lineage-first','contract-first','contract-last','unknown-last','datetime','script-last','shape-last','clock-first')) {
                $rows=@(foreach ($e in $burst.Events) {Copy-7E2 $e})
                $at='2026-12-03T12:00:00Z'
                switch -CaseSensitive ($name) {
                    'valid3' {$rows=@($rows[0],$rows[1],$rows[2])}
                    'valid1' {$rows=@($rows[0])}
                    'lineage-first' {$rows[0].InstanceId='other-instance';$rows[6].EventRevision=0}
                    'contract-first' {$rows[0].EventRevision=0;$rows[6].InstanceId='other-instance'}
                    'contract-last' {$rows[6].TextStatus='Unavailable'}
                    'unknown-last' {$rows[6].OccurredAtUtc=$null}
                    'datetime' {$rows[3].OccurredAtUtc=[datetime]::SpecifyKind([datetime]'2026-12-02T12:00:00',[DateTimeKind]::Utc)}
                    'script-last' {
                        $rows[0].InstanceId='other-instance'
                        $rows[6].PSObject.Properties.Remove('Text')
                        $rows[6]|Add-Member -MemberType ScriptProperty -Name Text -Value {throw 'Getter must not run before earlier lineage failure'}
                    }
                    'shape-last' {$rows[6]|Add-Member -NotePropertyName Extra -NotePropertyValue 'x'}
                    'clock-first' {$at='2026-12-02T11:59:59Z';$rows[6].EventRevision=0}
                }
                $response=[pscustomobject]@{State='Completed';Capabilities=$cap;Events=$rows;NextCursor='test-next';IsComplete=$true;Error=$null}
                $counter=[pscustomobject]@{Calls=0;Batch=$response}
                $reader={param($Cursor,$RequestedSize) $counter.Calls++;$counter.Batch}.GetNewClosure()
                $col=Get-TfiCollectionBatch $app $profile $port $reader '' 7
                $norm=ConvertTo-TfiCanonicalBatch -SourceEvents $rows -SourceCapabilities $cap -SnapshotJson $resolved.SnapshotJson -ProcessedAtUtc $at
                Assert-7E2 ($counter.Calls -eq 1) 'reader once'
                if ($name -cin @('valid7','valid3','valid1','unknown-last','datetime')) {
                    Assert-7E2 ($null -eq $col.Error -and $null -eq $norm.Error -and $norm.Events.Count -eq $rows.Count) "valid case $name"
                } elseif ($name -ceq 'clock-first') {
                    Assert-7E2 ($null -ne $norm.Error) 'clock or validity refused'
                } else {Assert-7E2 ($null -ne $col.Error -and $null -ne $norm.Error) "invalid case $name"}
                [pscustomobject]@{Name=$name;Collection=(Get-7E2Hash $col);Normalization=(Get-7E2Hash $norm)
                    CollectionCode=if ($col.Error) {$col.Error.Code} else {$null}
                    NormalizationCode=if ($norm.Error) {$norm.Error.Code} else {$null}}
            })
            # Pares focais: lotes usuais de 3 e 7, aquecimento e cinco repetições.
            $samples=[Collections.Generic.List[object]]::new()
            foreach ($sampleSize in @(3,7)) {
                $sampleRows=@($burst.Events|Select-Object -First $sampleSize)
                $sampleConfig=New-7E2Config 'wave07e2-boundaries' @('SIM-024') 1 $sampleSize
                for ($i=0;$i -le 5;$i++) {
                    $order=if ($i%2 -eq 0) {@('Adapter','Collection','Normalization')} else {@('Normalization','Collection','Adapter')}
                    foreach ($stage in $order) {
                        $watch=[Diagnostics.Stopwatch]::StartNew()
                        switch -CaseSensitive ($stage) {
                            'Adapter' {$r=Get-TfiSyntheticBatch -Configuration $sampleConfig -BatchSize $sampleSize}
                            'Collection' {
                                $response=[pscustomobject]@{State='Completed';Capabilities=$cap;Events=$sampleRows;NextCursor='test-next';IsComplete=$true;Error=$null}
                                $read={param($Cursor,$RequestedSize) $response}.GetNewClosure()
                                $r=Get-TfiCollectionBatch $app $profile $port $read '' $sampleSize
                            }
                            'Normalization' {$r=ConvertTo-TfiCanonicalBatch $sampleRows $cap $resolved.SnapshotJson '2026-12-03T12:00:00Z'}
                        }
                        $watch.Stop()
                        Assert-7E2 ($null -eq $r.Error -and $r.Events.Count -eq $sampleSize) "stage $stage batch $sampleSize"
                        if ($i -gt 0) {$samples.Add([pscustomobject]@{Stage=$stage;BatchSize=$sampleSize;Round=$i;Milliseconds=$watch.Elapsed.TotalMilliseconds})}
                    }
                }
            }
            $result=[pscustomobject]@{State='Complete';Semantic=[pscustomobject]@{Sequences=$sequences;Cases=$cases};StageSamples=$samples.ToArray()}
        } elseif ($Mode -ceq 'Acquisition') {
            Assert-7E2 ($Size -in @(1000,5000,10000,25000)) 'acquisition size'
            $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $deliveries=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $samples=[Collections.Generic.List[double]]::new()
            $state='Complete';$parts=0
            :parts for ($left=$Size;$left -gt 0;$left-=10000) {
                $parts++;$count=[math]::Min($left,10000)
                $cfg=New-7E2Config "wave07e2-acq-$Size-$parts" @('SIM-024') ([int]($count/100)) 100
                $cursor='';$done=$false
                while (-not $done) {
                    if ($clock.Elapsed.TotalSeconds -ge $BudgetSeconds) {$state='TimeBudget';break parts}
                    $sw=[Diagnostics.Stopwatch]::StartNew()
                    $b=Get-TfiSyntheticBatch -Configuration $cfg -Cursor $cursor -BatchSize 100
                    $samples.Add($sw.Elapsed.TotalMilliseconds)
                    Assert-7E2 ($null -eq $b.Error -and $b.Events.Count -eq 100 -and $cursor -cne $b.NextCursor) 'acquisition cursor'
                    foreach ($e in $b.Events) {
                        Assert-7E2 ($seen.Add($e.EventId+'|'+$e.EventRevision) -and $deliveries.Add($e.DeliveryId)) 'unique revision and delivery'
                    }
                    $cursor=$b.NextCursor;$done=$b.IsComplete
                }
            }
            Assert-7E2 ($seen.Count -eq $deliveries.Count -and ($state -cne 'Complete' -or $seen.Count -eq $Size)) 'acquisition cardinality'
            $result=[pscustomobject]@{State=$state;Requested=$Size;Revisions=$seen.Count;Deliveries=$deliveries.Count;Partitions=$parts
                BatchSize=100;BudgetSeconds=$BudgetSeconds;Latency=(Get-7E2Stats $samples.ToArray())}
        } elseif ($Mode -ceq 'Pipeline') {
            Assert-7E2 ($Size -in @(70,250,1000)) 'pipeline size'
            . (Join-Path $root 'src/PersistentSynthetic.ps1')
            $lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
            $cfg=New-7E2Config "wave07e2-pipe-$Size" @('SIM-024') ([int]($Size/10)) 10
            $samples=[Collections.Generic.List[double]]::new()
            $critical=[Collections.Generic.List[double]]::new()
            $projection=[Collections.Generic.List[double]]::new()
            $stageProfile=if ($ProfileStages) {@{}} else {$null}
            $store=Open-TfiPersistence -Name $lab -Create -RequireNew -Multichannel -OutlookSemantic -Calendar -Ai -MaxBatch 7 -MaxBacklog 14
            try {
                $s=New-TfiSyntheticPersistenceSession -Store $store -SourceConfiguration $cfg -ProductProfile 'sem03h3-product-1.0'
                $state='Complete';$done=$false;$total=0L
                while (-not $done) {
                    if ($clock.Elapsed.TotalSeconds -ge $BudgetSeconds) {$state='TimeBudget';break}
                    if ($ProfileStages) {Write-Host "TFI_7E3_PROGRESS stage=PipelineBatchStart revisions=$total requested=$Size"}
                    $r=Invoke-TfiPersistentBatch -Session $s -ProcessedAtUtc '2026-12-03T12:00:00Z' -BatchSize 7 -StageProfile $stageProfile
                    Assert-7E2 ($r.Observations -gt 0 -and $r.State -cin @('Available','Completed')) 'native pipeline progress'
                    $samples.Add($r.TotalMs);$critical.Add($r.CriticalMs);$total+=$r.Observations
                    $p=Invoke-TfiPersistenceProjection $store $cfg.InstanceId -Limit 7
                    $projection.Add($p.Milliseconds)
                    Assert-7E2 ($p.Projected -eq $total -and $p.Backlog -eq 0) 'projection frontier and queue'
                    $done=$r.Complete
                    if ($ProfileStages) {Write-Host "TFI_7E3_PROGRESS stage=PipelineBatchComplete revisions=$total requested=$Size"}
                    Assert-7E2 ($total -le $Size) 'pipeline bound'
                }
                $read=& (Get-Module TFI.Persistence) {
                    param($st,$instance)
                    $db=$st.Connection;Assert-TfiIntegrity $db
                    $tx=Begin-TfiDbTransaction $db $false
                    try {
                        $q=[ordered]@{
                            Instance='SELECT * FROM channel_instance WHERE instance=@id'
                            Revisions='SELECT * FROM revision WHERE instance=@id ORDER BY event,revision'
                            Deliveries='SELECT * FROM delivery WHERE instance=@id ORDER BY delivery'
                            Observations='SELECT * FROM observation WHERE instance=@id ORDER BY seq'
                            Derived='SELECT * FROM derived WHERE instance=@id ORDER BY event,revision'
                            Accumulators='SELECT * FROM accumulator WHERE instance=@id ORDER BY bucket'
                            Queue='SELECT instance,seq FROM projection_work WHERE instance=@id ORDER BY seq'}
                        $rows=[ordered]@{}
                        foreach ($k in $q.Keys) {$rows[$k]=Invoke-TfiSql $db $q[$k] @{id=$instance} Rows $tx}
                        $identity=Invoke-TfiSql $db 'SELECT database_id FROM database_identity WHERE singleton=1' @{} Scalar $tx
                        $tx.Commit()
                        [pscustomobject]@{Rows=$rows;DatabaseId=$identity}
                    } finally {$tx.Dispose()}
                } $store $cfg.InstanceId
                Assert-7E2 ($read.Rows.Revisions.Count -eq $total -and $read.Rows.Deliveries.Count -eq $total -and
                    $read.Rows.Observations.Count -eq $total -and $read.Rows.Queue.Count -eq 0 -and
                    ($state -cne 'Complete' -or $total -eq $Size)) 'native durable reconciliation'
                $result=[pscustomobject]@{State=$state;Requested=$Size;Revisions=$total;Deliveries=$read.Rows.Deliveries.Count
                    Lab=$lab;DatabaseId=$read.DatabaseId;Canonical=(Get-7E2Hash $read.Rows);BatchSize=7;BudgetSeconds=$BudgetSeconds
                    ProcessingIncludingAcquisition=(Get-7E2Stats $samples.ToArray());Commit=(Get-7E2Stats $critical.ToArray())
                    Projection=(Get-7E2Stats $projection.ToArray())}
                if ($ProfileStages) {
                    $stages=@(foreach ($key in @($stageProfile.Keys | Sort-Object)) {
                        $v=$stageProfile[$key];[pscustomobject]@{Stage=$key;Count=$v.Count;TotalMs=$v.TotalMs;MaxMs=$v.MaxMs}
                    })
                    $result | Add-Member -NotePropertyName StageProfile -NotePropertyValue $stages
                }
            } finally {Close-TfiPersistence $store}
        } else {
            . (Join-Path $root 'src/MultichannelSynthetic.ps1')
            $cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
            $cfg.Outlook.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.Ai.Enabled=$false
            $cfg.Teams.ScenarioIds=@(1..25|ForEach-Object {'SIM-024'})
            $cfg.BatchSize=7;$cfg.MaxBacklog=14;$cfg.PollMilliseconds=50;$cfg.Mode='Sequential';$cfg.Workers=1
            $profile=Read-TfiSyntheticFixture 'config/demand.synthetic.v1.json'
            $lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
            $opts=@{}
            if ($SupervisorBudgetSeconds -gt 0) {$opts.EngineeringProgress=$true;$opts.EngineeringBudgetSeconds=$SupervisorBudgetSeconds}
            $r=& (Join-Path $root 'src/Start-TfiMultichannelMonitor.ps1') -Name $lab -Configuration $cfg -MaxPolls 180 -DemandProfile $profile @opts
            $observed=($r.Sources|Measure-Object -Property Observations -Sum).Sum
            $state='Complete'
            if ($SupervisorBudgetSeconds -gt 0) {
                Assert-7E2 ($r.EngineeringExecution.State -ceq 'TimeBudget' -and $observed -lt 342 -and $r.DemandReportTelemetry.Operations.Pending -eq 0) 'cooperative budget and drained queue'
                $state='TimeBudget'
            } else {
                Assert-7E2 ($r.TeamsComplete -and $r.OutlookComplete -and $r.CalendarComplete -and $observed -eq 342) 'supervisor complete'
            }
            Assert-7E2 ($r.ReportFailures -eq 0 -and @($r.Sources|Where-Object {$_.Failures -gt 0 -or $_.Timeouts -gt 0}).Count -eq 0) 'supervisor no failures'
            $result=[pscustomobject]@{State=$state;Lab=$lab;Observations=$observed;Rounds=$r.Rounds;Sources=$r.Sources
                Resources=$r.Resources;Demand=$r.DemandReportTelemetry;Report=$r.ReportPath
                ReportSHA256=(Get-FileHash -LiteralPath $r.ReportPath -Algorithm SHA256).Hash}
            if ($SupervisorBudgetSeconds -gt 0) {$result | Add-Member -NotePropertyName EngineeringExecution -NotePropertyValue $r.EngineeringExecution}
        }
        $clock.Stop();$proc.Refresh()
        $record=[pscustomobject]@{Schema='TFI.Wave07E2.Probe/1.0';Mode=$Mode;SHA=$ExpectedSha;Tree=$ExpectedTree
            PS=$PSVersionTable.PSVersion.ToString();OS=[Environment]::OSVersion.Version.ToString()
            WallMs=$clock.Elapsed.TotalMilliseconds;CpuMs=($proc.TotalProcessorTime.TotalMilliseconds-$cpu0)
            PrivateBytes=$proc.PrivateMemorySize64;Result=$result}
        Assert-7E2 ((git rev-parse HEAD) -ceq $ExpectedSha -and @(git status --porcelain -uall).Count -eq 0) 'workspace preserved'
        $bytes=$utf8.GetBytes((Get-7E2Json $record))
        $stream=[IO.File]::Open($Output,'CreateNew','Write','None')
        try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
        Write-Host "TFI_7E2_PROBE_DONE mode=$Mode state=$($result.State) SHA256=$((Get-FileHash -LiteralPath $Output).Hash)"
    } finally {$proc.Dispose()}
} finally {Pop-Location}
