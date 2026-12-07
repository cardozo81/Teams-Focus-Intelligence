#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$script:checks=0
function Assert-Alt05([bool]$Pass,[string]$Name) {
    if (-not $Pass) {throw "TFI_ALT05_FAIL $Name"}
    $script:checks++;Write-Host "TFI_ALT05_CHECK $Name"
}
function Assert-Alt05Identity {
    if ((git rev-parse HEAD) -cne $ExpectedSha -or $LASTEXITCODE -ne 0 -or
        (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or $LASTEXITCODE -ne 0 -or
        @(git status --porcelain -uall).Count -ne 0 -or $LASTEXITCODE -ne 0) {throw 'TFI_ALT05_IDENTITY'}
}
function Get-Front($Snapshot,[string]$Key) {
    $rows=@($Snapshot.Domains | Where-Object Domain -CEQ $Key)
    if ($rows.Count -ne 1) {throw 'TFI_ALT05_TEST_DOMAIN'}
    $rows[0]
}
function Get-Canonical($Store) {
    & (Get-Module TFI.Persistence) {
        param($s)
        Assert-TfiIntegrity $s.Connection
        $tx=Begin-TfiDbTransaction $s.Connection $false
        try {
            $sql=[ordered]@{
                TeamState='SELECT instance,confirmed,projected,coverage,availability FROM channel_instance ORDER BY instance'
                TeamRevisions='SELECT * FROM revision ORDER BY instance,event,revision'
                TeamDeliveries='SELECT * FROM delivery ORDER BY instance,delivery'
                TeamObservations='SELECT instance,seq,delivery,event,revision,configuration,coverage,observed_utc,decision,reason FROM observation ORDER BY instance,seq'
                Queue='SELECT instance,seq FROM projection_work ORDER BY instance,seq'
                Metrics='SELECT * FROM accumulator ORDER BY instance,bucket'
                OutlookState='SELECT instance,position,confirmed,availability FROM outlook_instance ORDER BY instance'
                OutlookRevisions='SELECT * FROM outlook_revision ORDER BY instance,message,revision'
                OutlookDeliveries='SELECT * FROM outlook_delivery ORDER BY instance,delivery'
                OutlookObservations='SELECT * FROM outlook_observation ORDER BY instance,seq'
                CalendarState='SELECT source,calendar_key,position,confirmed,availability FROM cal_source ORDER BY source'
                CalendarRevisions='SELECT * FROM cal_revision ORDER BY calendar_key,occurrence,revision'
                CalendarDeliveries='SELECT * FROM cal_delivery ORDER BY source,delivery'
                CalendarObservations='SELECT * FROM cal_observation ORDER BY source,seq'
                CalendarNotices='SELECT * FROM cal_notice ORDER BY source,delivery'
                CalendarRelations='SELECT * FROM cal_relation ORDER BY source,delivery,candidate'
            }
            $out=[ordered]@{}
            foreach ($key in $sql.Keys) {
                $rows=Invoke-TfiSql $s.Connection $sql[$key] @{} Rows $tx
                # Chaves SQL ordenadas para comparação independente da enumeração do IDictionary.
                $typed=@(foreach ($row in $rows) {
                    $copy=[ordered]@{};foreach ($field in @($row.Keys | Sort-Object -CaseSensitive)) {$copy[$field]=$row[$field]}
                    [pscustomobject]$copy
                })
                $out[$key]=ConvertTo-Json -InputObject $typed -Depth 16 -Compress
            }
            $tx.Commit();$out
        } finally {$tx.Dispose()}
    } $Store
}
Push-Location $root
try {
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_ALT05_ENV'}
    Assert-Alt05Identity
    Write-Host "TFI_ALT05_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion)"
    $delta=@(git diff --name-only d502c63ebd0eb2da5fe48cb86c2a6b11f529547d HEAD)
    if ($LASTEXITCODE -ne 0) {throw 'TFI_ALT05_DIFF'}
    foreach ($rel in @($delta | Where-Object {$_ -match '\.ps[md]?1$'})) {
        $path=Join-Path $root $rel;$bytes=[IO.File]::ReadAllBytes($path)
        Assert-Alt05 ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) "BOM $rel"
        $tokens=$null;$errors=$null;$null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
        Assert-Alt05 (@($errors).Count -eq 0) "parser $rel"
    }
    . (Join-Path $root 'src/AcquisitionLab.ps1')
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $id=[guid]::NewGuid().ToString('N');$p=@{LabId=$id;AuthorizedFictionalLab=$true}
    $plan=New-TfiAlt05Plan $id
    Assert-Alt05 ($plan.Domains['teams'].Map.Count -eq 14 -and $plan.Domains['outlook'].Map.Count -eq 58 -and
        $plan.Domains['cal-shared'].Map.Count -eq 28 -and $plan.Domains['cal-independent'].Map.Count -eq 6 -and $plan.Streams.Count -eq 8) 'catalog closed 106 records 8 streams'
    $rejected=$false
    try {$null=Invoke-TfiAlt05Lab -Action Initialize -LabId $id} catch {$rejected=$_.Exception.Message -ceq 'TFI_ALT05_AUTHORIZATION'}
    Assert-Alt05 $rejected 'explicit authorization'
    $init=Invoke-TfiAlt05Lab -Action Initialize @p -Through 0
    Assert-Alt05 ($init.Domains.Count -eq 4 -and $init.Surfaces.Count -eq 4 -and @($init.Domains | Where-Object Position -NE 0).Count -eq 0) 'empty new database'
    $empty=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 3
    Assert-Alt05 (@($empty.Domains | Where-Object {$_.State -cne 'WaitingForFixture' -or $_.Position -ne 0 -or $_.Confirmed -ne 0}).Count -eq 0) 'header only no advance'
    $null=Invoke-TfiAlt05Lab -Action Publish @p -Stream teams -Through 3
    $partial=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 3
    Assert-Alt05 ((Get-Front $partial teams).Position -eq 3 -and (Get-Front $partial teams).Projected -eq 3 -and
        @($partial.Domains | Where-Object {$_.Domain -cne 'teams' -and $_.Position -ne 0}).Count -eq 0) 'incremental single feed other domains wait'
    $null=Invoke-TfiAlt05Lab -Action Publish @p
    $blockedKey=$plan.Domains['cal-shared'].Map[0].Stream
    $locked=[IO.File]::Open((Join-Path $plan.Streams[$blockedKey].Directory 'tfi-feed.jsonl'),'Open','ReadWrite','None')
    try {$rollback=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 3 -Fault BeforeCommit -FaultDomain teams}
    finally {$locked.Dispose()}
    Assert-Alt05 ((Get-Front $rollback teams).Position -eq 3 -and (Get-Front $rollback teams).Confirmed -eq 3 -and
        (Get-Front $rollback teams).State -ceq 'CommitUncertain' -and $null -ne (Get-Front $rollback teams).Error) 'Teams rollback cursor and observations'
    Assert-Alt05 ((Get-Front $rollback 'cal-shared').Position -eq 0 -and (Get-Front $rollback 'cal-shared').State -ceq 'Unavailable' -and
        (Get-Front $rollback 'cal-shared').BlockedStream -ceq $blockedKey) 'shared physical batch blocked'
    Assert-Alt05 ((Get-Front $rollback outlook).Position -eq 3 -and (Get-Front $rollback 'cal-independent').Position -eq 3) 'mail and independent agenda isolated'
    $after=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 3 -Fault AfterCommit -FaultDomain teams
    Assert-Alt05 ((Get-Front $after teams).Position -eq 6 -and (Get-Front $after teams).Confirmed -eq 6 -and
        (Get-Front $after teams).Projected -eq 6 -and (Get-Front $after teams).State -ceq 'CommitUncertain') 'Teams lost acknowledgement durable read'
    Assert-Alt05 ((Get-Front $after 'cal-shared').Position -eq 3 -and (Get-Front $after outlook).Position -eq 6) 'recovered shared stream'
    $mailRollback=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 3 -Fault BeforeCommit -FaultDomain outlook
    Assert-Alt05 ((Get-Front $mailRollback outlook).Position -eq 6 -and (Get-Front $mailRollback outlook).Confirmed -eq 6 -and
        (Get-Front $mailRollback outlook).State -ceq 'CommitUncertain') 'Outlook rollback'
    $calAfter=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 3 -Fault AfterCommit -FaultDomain 'cal-shared'
    Assert-Alt05 ((Get-Front $calAfter 'cal-shared').Position -eq 9 -and (Get-Front $calAfter 'cal-shared').Confirmed -eq 9 -and
        (Get-Front $calAfter 'cal-shared').State -ceq 'CommitUncertain') 'shared calendar lost acknowledgement'
    Write-Host "TFI_ALT05_PROGRESS stage=Recovery ms=$($watch.ElapsedMilliseconds)"
    $full=Invoke-TfiAlt05Lab -Action Run @p -BatchSize 7 -Rounds 30 -BudgetSeconds 300 -Report
    Assert-Alt05 ($full.RunState -ceq 'FixtureComplete' -and $full.FixtureFrontiersComplete -and
        @($full.Domains | Where-Object {$_.Position -ne $_.Expected -or $_.Confirmed -ne $_.Expected -or $_.Projected -ne $_.Confirmed}).Count -eq 0) 'all durable frontiers drained'
    Assert-Alt05 (($full.Domains | Measure-Object Confirmed -Sum).Sum -eq 106 -and $full.Analytics.Teams.Observations -eq 14 -and
        $full.Analytics.Outlook.Observations -eq 58 -and $full.Analytics.Calendar.Observations -eq 34) 'native analytic counts'
    Assert-Alt05 ($full.Analytics.Calendar.OccupiedMinutes -le $full.Analytics.Calendar.GrossMinutes -and $full.RealSources -ceq 'Prohibited' -and
        @($full.Surfaces | Where-Object {$_.CanAcquireReal -or $_.RealCoverage -cne 'Unknown'}).Count -eq 0) 'real coverage not inferred'
    # Fault injection strictly inside the newly created fictional feed. Restore exact bytes before continuing.
    $feedPath=Join-Path $plan.Streams['teams'].Directory 'tfi-feed.jsonl'
    Assert-TfiAlt05Feed $plan.Streams['teams']
    $original=[IO.File]::ReadAllBytes($feedPath)
    try {
        [IO.File]::WriteAllText($feedPath,(Get-TfiAlt05Prefix $plan.Streams['teams'] 13),[Text.UTF8Encoding]::new($false,$true))
        $truncated=Invoke-TfiAlt05Lab -Action Run @p -Rounds 1
        Assert-Alt05 ((Get-Front $truncated teams).State -ceq 'Unavailable' -and (Get-Front $truncated teams).Position -eq 14 -and
            (Get-Front $truncated teams).Confirmed -eq 14 -and $truncated.RunState -cne 'FixtureComplete') 'truncated confirmed prefix blocks without rewind'
    } finally {[IO.File]::WriteAllBytes($feedPath,$original)}
    $again=Invoke-TfiAlt05Lab -Action Run @p -Rounds 2
    Assert-Alt05 ($again.RunState -ceq 'FixtureComplete' -and @($again.Domains | Where-Object {$_.Confirmed -ne $_.Expected}).Count -eq 0) 'completed restart no extra observations'
    $runner=Join-Path $root 'src/Invoke-TfiAcquisitionLab.ps1'
    $childOutput=@(& powershell.exe -NoProfile -STA -File $runner -Action Status -LabId $id -AuthorizedFictionalLab -AsJson -WarningAction SilentlyContinue)
    Assert-Alt05 ($LASTEXITCODE -eq 0) 'fresh process status exit'
    $child=ConvertFrom-Json -InputObject ($childOutput -join [Environment]::NewLine)
    Assert-Alt05 ($child.Schema -ceq 'TFI.Acquisition.LabStatus/1.0' -and $child.FixtureFrontiersComplete -and
        @($child.Domains | Where-Object {$_.Position -ne $_.Expected -or $_.Confirmed -ne $_.Expected}).Count -eq 0) 'fresh process durable resume identity'
    $report=[IO.File]::ReadAllText($full.ReportPath,[Text.UTF8Encoding]::new($false,$true))
    Assert-Alt05 ($report.Contains('Laboratório fictício') -and $report.Contains('Indicadores do corpus confirmado') -and
        $report.Contains('sha256-') -and -not $report.Contains('unsafe-inline') -and $report -notmatch '(?i)<script|https?://|tfi-feed.jsonl') 'offline sanitized report'
    $rejected=$false;try {$null=Invoke-TfiAlt05Lab -Action Status @p -FromUtc '2026-12-08T00:00:00Z'} catch {$rejected=$_.Exception.Message -ceq 'TFI_ALT05_BINDING'}
    Assert-Alt05 $rejected 'changed initial boundary refused'
    $rejected=$false;try {$null=Invoke-TfiAlt05Lab -Action Publish @p -Through 1 -Stream teams} catch {$rejected=$_.Exception.Message -ceq 'TFI_ALT05_NO_REWIND'}
    Assert-Alt05 $rejected 'feed rewind refused'
    $store=Open-TfiPersistence -Name $plan.Name -ReadOnly -Multichannel -OutlookSemantic -Calendar
    try {$actual=Get-Canonical $store} finally {Close-TfiPersistence $store}
    Write-Host "TFI_ALT05_PROGRESS stage=Reference ms=$($watch.ElapsedMilliseconds)"
    $refName='wave04-cal-alt05-ref-'+[guid]::NewGuid().ToString('N')
    $reference=Open-TfiPersistence -Name $refName -Create -Multichannel -OutlookSemantic -Calendar
    try {
        $sessions=New-TfiAlt05Sessions $reference $plan -DirectReference
        for ($i=0;$i -lt 2;$i++) {
            $t=Invoke-TfiPersistentBatch -Session $sessions.Teams -ProcessedAtUtc '2026-12-07T12:00:00Z' -BatchSize 7
            $null=Invoke-TfiPersistenceProjection $reference $plan.TeamsConfiguration.InstanceId -Limit 7
        }
        Assert-Alt05 $t.Complete 'direct Teams reference complete'
        foreach ($key in @('outlook','cal-shared','cal-independent')) {
            $done=$false
            for ($i=0;$i -lt 30;$i++) {
                $result=if ($key -ceq 'outlook') {Invoke-TfiOutlookBatch $sessions.Outlook -Size 7} else {Invoke-TfiCalendarBatch $sessions.Calendar[$key] -Size 7}
                if ($result.Complete) {$done=$true;break}
            }
            Assert-Alt05 $done "direct reference $key"
        }
        $expected=Get-Canonical $reference
        foreach ($key in $expected.Keys) {Assert-Alt05 ($actual[$key] -ceq $expected[$key]) "canonical $key"}
        $directCalendar=Get-TfiCalendarInsights $reference $plan.Calendar
        Assert-Alt05 ($full.Analytics.Calendar.OccupiedMinutes -eq $directCalendar.Summary.OccupiedMinutes -and
            $full.Analytics.Calendar.MeetingOccupiedMinutes -eq $directCalendar.Summary.MeetingOccupiedMinutes) 'calendar occupancy parity'
    } finally {Close-TfiPersistence $reference}
    $lateId=[guid]::NewGuid().ToString('N')
    $late=@{LabId=$lateId;AuthorizedFictionalLab=$true;FromUtc='2090-01-01T00:00:00Z'}
    $null=Invoke-TfiAlt05Lab -Action Initialize @late
    $window=Invoke-TfiAlt05Lab -Action Run @late -BatchSize 3
    Assert-Alt05 (@($window.Domains | Where-Object {$_.Position -ne 3 -or $_.Confirmed -ne 0}).Count -eq 0) 'initial boundary advances cursor without historical observations'
    Assert-Alt05Identity
    Write-Host "TFI_ALT05_LAB $id"
    Write-Host "TFI_ALT05_REPORT $($full.ReportPath)"
    Write-Host "TFI_ALT05_GATE_OK checks=$script:checks elapsedMs=$($watch.ElapsedMilliseconds) records=106 real=NO_GO"
} finally {Pop-Location}
