#requires -Version 5.1
param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Output,[Parameter(Mandatory)][string]$Revision)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Root).Path
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
$cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
$cfg.Outlook.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.Ai.Enabled=$false
$cfg.BatchSize=7;$cfg.MaxBacklog=14;$cfg.PollMilliseconds=50;$cfg.Workers=1
$profile=Read-TfiSyntheticFixture 'config/demand.synthetic.v1.json'
$lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
$process=[Diagnostics.Process]::GetCurrentProcess()
$cpu=$process.TotalProcessorTime.TotalMilliseconds
$timer=[Diagnostics.Stopwatch]::StartNew()
try {
    $r=& (Join-Path $root 'src/Start-TfiMultichannelMonitor.ps1') -Name $lab -Configuration $cfg -MaxPolls 180 -DemandProfile $profile
    $timer.Stop()
    $cpu=$process.TotalProcessorTime.TotalMilliseconds-$cpu
    if (-not ($r.TeamsComplete -and $r.OutlookComplete -and $r.CalendarComplete) -or $r.ReportFailures -ne 0 -or
        ($r.Sources | Measure-Object Observations -Sum).Sum -ne 100) {throw 'TFI_7D_PIPELINE'}
    $record=[pscustomobject]@{Revision=$Revision;WallMs=[math]::Round($timer.Elapsed.TotalMilliseconds,2);SupervisorMs=$r.ElapsedMs
        CpuMs=[math]::Round($cpu,2);Rounds=$r.Rounds;Sources=$r.Sources;Resources=$r.Resources
        Report=$r.ReportPath;ReportSHA256=(Get-FileHash -LiteralPath $r.ReportPath).Hash
        Demand=if ($r.PSObject.Properties['DemandReportTelemetry']) {$r.DemandReportTelemetry}}
    $json=ConvertTo-Json -InputObject $record -Depth 12 -Compress
    $fd=[IO.File]::Open($Output,'CreateNew','Write','None')
    try {
        $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($json);$fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)
    } finally {$fd.Dispose()}
    $record | Select-Object Revision,WallMs,SupervisorMs,CpuMs,Rounds,ReportSHA256 | Format-List
} finally {$process.Dispose()}
