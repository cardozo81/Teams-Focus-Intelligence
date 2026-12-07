#requires -Version 5.1
param([Parameter(Mandatory)][string]$Output)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $root 'src/PersistentSynthetic.ps1')
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_7D_ACQUISITION_ENV'}
$records=@(foreach ($size in @(1000,5000,10000,25000)) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $sample=[Collections.Generic.List[double]]::new()
    $process=[Diagnostics.Process]::GetCurrentProcess()
    $cpu0=$process.TotalProcessorTime.TotalMilliseconds
    $elapsed=[Diagnostics.Stopwatch]::StartNew()
    $parts=0
    $state='Complete'
    try {
        :partitions for ($left=$size;$left -gt 0;$left-=10000) {
            $parts++
            $count=[math]::Min(10000,$left)
            $cfg=Read-TfiSyntheticFixture 'config/synthetic.example.json'
            $cfg.InstanceId="wave07d-acq-$size-$parts";$cfg.ScenarioIds=@('SIM-024')
            $cfg.Cycles=[int]($count/100);$cfg.BurstCount=100
            $cursor='';$done=$false
            while (-not $done) {
                if ($elapsed.Elapsed.TotalSeconds -ge 120) {$state='TimeBudget';break partitions}
                $watch=[Diagnostics.Stopwatch]::StartNew()
                $batch=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $cfg -Cursor $cursor -BatchSize 100
                $sample.Add($watch.Elapsed.TotalMilliseconds)
                if ($batch.Error -or $batch.Events.Count -ne 100 -or $cursor -ceq $batch.NextCursor) {
                    throw "TFI_7D_ACQUISITION_ADVANCE size=$size rows=$($seen.Count) state=$($batch.State)"
                }
                foreach ($e in $batch.Events) {
                    if (-not $seen.Add($e.EventId+'|'+$e.EventRevision)) {throw 'TFI_7D_ACQUISITION_DUPLICATE'}
                }
                $cursor=$batch.NextCursor;$done=$batch.IsComplete
            }
        }
        if ($state -ceq 'Complete' -and $seen.Count -ne $size) {throw 'TFI_7D_ACQUISITION_COUNT'}
        $s=@($sample | Sort-Object)
        $summary=[pscustomobject]@{Requested=$size;Revisions=$seen.Count;State=$state;Partitions=$parts;BatchSize=100;Acquisitions=$s.Count
            P50Ms=[math]::Round($s[[int][math]::Ceiling(.5*$s.Count)-1],2);P95Ms=[math]::Round($s[[int][math]::Ceiling(.95*$s.Count)-1],2)
            TotalMs=[math]::Round($elapsed.Elapsed.TotalMilliseconds,2);CpuMs=[math]::Round($process.TotalProcessorTime.TotalMilliseconds-$cpu0,2)}
        Write-Host ('TFI_7D_ACQUISITION_PROFILE '+($summary | ConvertTo-Json -Compress))
        $summary
        if ($state -cne 'Complete') {break}
    } finally {$process.Dispose()}
})
$raw=ConvertTo-Json -InputObject $records -Depth 5 -Compress
$fd=[IO.File]::Open($Output,'CreateNew','Write','None')
try {
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($raw);$fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)
} finally {$fd.Dispose()}
Write-Host ('TFI_7D_ACQUISITION '+$raw)
