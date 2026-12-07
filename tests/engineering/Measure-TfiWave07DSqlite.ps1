#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Output)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
. (Join-Path $root 'src/DemandIntelligence.ps1')
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_7D_SQL_ENV'}
$cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
$cfg.Teams.Enabled=$false;$cfg.Outlook.Enabled=$true
$opts=ConvertTo-TfiMultichannelSettings $cfg
$lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
$store=Open-TfiPersistence -Name $lab -Create -RequireNew -Multichannel -OutlookSemantic -Calendar -Ai
$results=[Collections.Generic.List[object]]::new()
try {
    $null=New-TfiOutlookSession $store $opts.Outlook
    $last=0
    foreach ($size in @(1000,5000,10000,25000)) {
        $measured=& (Get-Module TFI.Persistence) {
            param($s,$id,[int]$prior,[int]$target)
            $db=$s.Connection;$write=[Collections.Generic.List[double]]::new();$commit=[Collections.Generic.List[double]]::new()
            for ($i=$prior+1;$i -le $target;$i+=250) {
                $upper=[math]::Min($i+249,$target)
                Assert-TfiCapacity $s -Admission
                $p=@{instance=$id;first=$i;last=$upper}
                $tx=Begin-TfiDbTransaction $db $true
                try {
                    $sw=[Diagnostics.Stopwatch]::StartNew()
                    Invoke-TfiSql $db @'
WITH RECURSIVE nums(n) AS (SELECT @first UNION ALL SELECT n+1 FROM nums WHERE n<@last)
INSERT INTO outlook_revision
SELECT @instance,printf('load-%08d',(n+1)/2),1+(n+1)%2,printf('%064x',n),
       CASE WHEN n%2=1 THEN 'Created' ELSE 'Edited' END,'2026-12-01','Received','Inbox','Direct','Internal',
       'OperationalDemand','P2','NoAlert','None','outlook-rules-2.0',printf('%064x',1),'ExplicitRequest','ExplicitRequestEvidence',
       NULL,'None','None',NULL,NULL,NULL,'2026-12-01T12:00:00Z','2026-12-01','2026-11-30',9
FROM nums;
'@ $p Exec $tx
                    Invoke-TfiSql $db @'
WITH RECURSIVE nums(n) AS (SELECT @first UNION ALL SELECT n+1 FROM nums WHERE n<@last)
INSERT INTO outlook_delivery SELECT @instance,printf('delivery-%08d',n),printf('load-%08d',(n+1)/2),1+(n+1)%2 FROM nums;
'@ $p Exec $tx
                    Invoke-TfiSql $db @'
WITH RECURSIVE nums(n) AS (SELECT @first UNION ALL SELECT n+1 FROM nums WHERE n<@last)
INSERT INTO outlook_observation
SELECT @instance,n,printf('delivery-%08d',n),printf('load-%08d',(n+1)/2),1+(n+1)%2,
       '2026-12-01',CASE WHEN n%2=1 THEN 'Accepted' ELSE 'Correction' END FROM nums;
'@ $p Exec $tx
                    Invoke-TfiSql $db 'UPDATE outlook_instance SET position=@last,confirmed=@last,generation=generation+1,availability=''Available'' WHERE instance=@instance' $p Exec $tx
                    $write.Add($sw.Elapsed.TotalMilliseconds)
                    $sw.Restart();$tx.Commit();$commit.Add($sw.Elapsed.TotalMilliseconds)
                } finally {$tx.Dispose()}
            }
            $sizeRow=Invoke-TfiSql $db @'
SELECT count(*) AS Revisions,count(DISTINCT message) AS Messages,
       (SELECT count(*) FROM outlook_delivery) AS Deliveries,(SELECT count(*) FROM outlook_observation) AS Observations
FROM outlook_revision WHERE instance=@instance
'@ @{instance=$id} Row
            [pscustomobject]@{Population=$sizeRow;SqlMs=[math]::Round(($write | Measure-Object -Sum).Sum,2)
                CommitMs=[math]::Round(($commit | Measure-Object -Sum).Sum,2);Commits=$commit.Count;Capacity=(Get-TfiCapacity $s)}
        } $store $opts.Outlook.InstanceId $last $size
        if ($measured.Population.Revisions -ne $size -or $measured.Population.Messages -ne $size/2 -or
            $measured.Population.Deliveries -ne $size -or $measured.Population.Observations -ne $size) {throw 'TFI_7D_SQL_POPULATION'}
        if ($measured.Capacity.AdmissionBlocked -or $measured.Capacity.TotalBytes -gt 96MB) {throw 'TFI_7D_SQL_PRESSURE'}
        $null=Read-TfiDemandSnapshot $store $opts -RevisionLimit $size
        $read=@(for ($k=0;$k -lt 5;$k++) {
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $snapshot=Read-TfiDemandSnapshot $store $opts -RevisionLimit $size
            $sw.Stop()
            if ($snapshot.Rows.Count -ne $size) {throw 'TFI_7D_SQL_SNAPSHOT'}
            [math]::Round($sw.Elapsed.TotalMilliseconds,2)
        })
        $capped=Read-TfiDemandSnapshot $store $opts
        if ($capped.Rows.Count -ne [math]::Min($size,6001)) {throw 'TFI_7D_SQL_GUARD'}
        $stage=[pscustomobject]@{Revisions=$size;Added=$size-$last;Measured=$measured;ReadSamplesMs=$read
            SnapshotP50Ms=@($read | Sort-Object)[2];SnapshotMaxMs=@($read | Sort-Object)[-1];ProductionReadRows=$capped.Rows.Count}
        $results.Add($stage)
        Write-Host ('TFI_7D_SQLITE '+($stage | ConvertTo-Json -Depth 8 -Compress))
        $last=$size
    }
    & (Get-Module TFI.Persistence) {param($s) Assert-TfiIntegrity $s.Connection} $store
} finally {Close-TfiPersistence $store}
$bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $results.ToArray() -Depth 9 -Compress))
$fd=[IO.File]::Open($Output,'CreateNew','Write','None')
try {$fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)} finally {$fd.Dispose()}
