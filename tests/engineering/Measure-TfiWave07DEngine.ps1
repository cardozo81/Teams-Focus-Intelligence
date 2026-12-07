#requires -Version 5.1
[CmdletBinding()]
param([string]$Root,
      [Parameter(Mandatory)][string]$Output,
      [ValidateSet('Baseline','Candidate')][string]$Stage='Baseline',[string]$PageDir,[switch]$PagesOnly)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if (-not $Root) {$Root=Join-Path $PSScriptRoot '../..'}
$Root=(Resolve-Path -LiteralPath $Root).Path
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_7D_BENCH_ENV'}
. (Join-Path $Root 'src/MultichannelSynthetic.ps1')
. (Join-Path $Root 'src/DemandIntelligence.ps1')
. (Join-Path $Root 'src/DemandReporting.ps1')
. (Join-Path $Root 'tests/engineering/Test-TfiWave07CDemand.ps1')
if ($PageDir) {
    $pages=Get-Item -LiteralPath $PageDir
    if (-not $pages.PSIsContainer -or ($pages.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_7D_PAGES_DIRECTORY'}
    . (Join-Path $Root 'src/MultichannelReporting.ps1')
}
if ($PagesOnly -and -not $PageDir) {throw 'TFI_7D_PAGES_REQUIRED'}

$profile=ConvertTo-TfiDemandProfile (Read-TfiSyntheticFixture 'config/demand.synthetic.v1.json')
$at=[datetimeoffset]::Parse('2026-12-07T03:00:00Z').UtcDateTime
$empty=[pscustomobject]@{Topics=@();Links=@()}
$bench=[Collections.Generic.List[object]]::new()
$process=[Diagnostics.Process]::GetCurrentProcess()
$clock=[Diagnostics.Stopwatch]::StartNew()
function Get-7DQuantile($Values,[double]$Q) {
    if ($Values.Count) { $s=@($Values | Sort-Object); [math]::Round($s[[int][math]::Ceiling($Q*$s.Count)-1],2) }
}
function Write-7DBenchmark($Value,[string]$Path) {
    $utf=[Text.UTF8Encoding]::new($false,$true)
    $bytes=$utf.GetBytes((ConvertTo-Json -InputObject $Value -Depth 12 -Compress))
    $writer=[IO.File]::Open($Path,'CreateNew','Write','None')
    try {$writer.Write($bytes,0,$bytes.Length);$writer.Flush($true)} finally {$writer.Dispose()}
}

try {
    foreach ($size in @(1000,5000,10000,25000)) {
        if ($clock.Elapsed.TotalMinutes -gt 12) {throw 'TFI_7D_BENCH_TIME'}
        $rows=[Collections.Generic.List[object]]::new($size)
        for ($i=0;$i -lt $size;$i++) {
            $group=[math]::Floor($i/4)
            $variant=$i%4
            $day=1+($group%6)
            $stamp='2026-12-{0:D2}T12:{1:D2}:{2:D2}Z' -f [int]$day,[int]($group%60),[int]$variant
            switch ($variant) {
                0 {$row=New-7CRow 'OutlookEmail' ('mail-'+$group) 'Identified' $stamp}
                1 {$row=New-7CRow 'OutlookEmail' ('mail-'+$group) 'Identified' $stamp 2 'Edited'}
                2 {$row=New-7CRow 'TeamsMessage' ('teams-'+$group) 'Potential' $stamp}
                3 {$row=New-7CRow 'TeamsAgenda' ('calendar-'+$group) 'None' $stamp}
            }
            $rows.Add($row)
        }
        $snap=[pscustomobject]@{Rows=$rows;Coverage=@(
            [pscustomobject]@{Channel='TeamsMessage';Availability='Available';Coverage='Known';Frontier=$size/4;Observations=$size/4},
            [pscustomobject]@{Channel='OutlookEmail';Availability='Available';Coverage='Unknown';Frontier=$size/2;Observations=$size/2},
            [pscustomobject]@{Channel='TeamsAgenda';Availability='Available';Coverage='SeeCalendar';Frontier=$size/4;Observations=$size/4})}
        $limits=@{}
        if ($Stage -ceq 'Candidate' -and $size -gt 6000) {$limits.RevisionLimit=$size}
        $warm=New-TfiDemandProjection $snap $profile $empty $null $null $at @limits
        $rounds=if ($PagesOnly -or $warm.State -cne 'Available') {1} elseif ($size -eq 1000) {20} else {3}
        $peak=0;$cpu0=$process.TotalProcessorTime.TotalMilliseconds
        $published=$null
        $analysis=@(for ($j=0;$j -lt $rounds;$j++) {
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $projection=New-TfiDemandProjection $snap $profile $empty $null $null $at @limits
            $sw.Stop()
            if ($projection.State -cne $warm.State -or $projection.Entities.Count -ne $warm.Entities.Count) {throw 'TFI_7D_BENCH_NONDETERMINISTIC'}
            if ($projection.State -ceq 'Available' -and $projection.Entities.Count -ne $size/2) {throw 'TFI_7D_BENCH_POPULATION'}
            $process.Refresh();$peak=[math]::Max($peak,$process.PrivateMemorySize64)
            if ($peak -gt 1024MB -or $sw.Elapsed.TotalSeconds -gt 60) {throw 'TFI_7D_BENCH_PRESSURE'}
            $sw.Elapsed.TotalMilliseconds
        })
        $cpu=$process.TotalProcessorTime.TotalMilliseconds-$cpu0
        $render=[Diagnostics.Stopwatch]::StartNew()
        $published=ConvertTo-TfiDemandSection $projection
        $render.Stop()
        $pageMs=$null;$pageSha=$null;$pageBytes=$null
        if ($PageDir) {
            $file=Join-Path $pages.FullName ('scale-'+$size+'.html')
            $wall=[Diagnostics.Stopwatch]::StartNew()
            $html=ConvertTo-TfiMultichannelHtml $null $null 'Disabled' 'Disabled' -Demand $projection
            $fd=[IO.File]::Open($file,'CreateNew','Write','None')
            try {
                $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($html)
                $fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)
            } finally {$fd.Dispose()}
            $pageMs=[math]::Round($wall.Elapsed.TotalMilliseconds,2);$pageSha=(Get-FileHash -LiteralPath $file).Hash
            $pageBytes=$bytes.Length
        }
        $canonical=ConvertTo-Json -InputObject $projection -Depth 9 -Compress
        $rowResult=[pscustomobject]@{Rows=$size;Cases=$size/2;RevisionKeys=$size;CurrentMessages=$size/2;CalendarOccurrences=$size/4;Entities=$projection.Entities.Count
            Warmups=1;Rounds=$rounds;State=$projection.State;P50Ms=(Get-7DQuantile $analysis .5);P95Ms=(Get-7DQuantile $analysis .95)
            Samples=$analysis;CpuMs=[math]::Round($cpu,2);PeakPrivateBytes=$peak;RenderMs=[math]::Round($render.Elapsed.TotalMilliseconds,2)
            HtmlSectionBytes=[Text.Encoding]::UTF8.GetByteCount($published);HtmlPayload=($published -cmatch 'id="demand-projection"')
            ProjectionSha256=(Get-TfiOutlookHash $canonical);PageMs=$pageMs;PageSha256=$pageSha;PageBytes=$pageBytes}
        $bench.Add($rowResult)
        Write-Host ('TFI_7D_ENGINE '+($rowResult | ConvertTo-Json -Depth 6 -Compress))
        $warm=$null;$projection=$null;$published=$null;$canonical=$null
    }
    Write-7DBenchmark ([pscustomobject]@{Stage=$Stage;PS=$PSVersionTable.PSVersion.ToString();Rows=$bench.ToArray()}) $Output
} finally {$process.Dispose()}
