#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$name='m8-m9c-'+[guid]::NewGuid().ToString('N').Substring(0,16)
$start=Join-Path $root 'Start-TFI.ps1'
$expectedPolls=120
$samples=[Collections.Generic.List[object]]::new()
$results=[Collections.Generic.List[object]]::new()
$process=[Diagnostics.Process]::GetCurrentProcess()
$clock=[Diagnostics.Stopwatch]::StartNew()
$directory=$null
$reportPath=$null
$pattern='\ATFI_MON_POLL ([0-9]+) estado=([A-Za-z]+) crítica=([0-9]+) analítica=([0-9]+) fila=([0-9]+) relatório=([A-Za-z]+) próximo_s=([0-9]+)\z'
# Importação no processo pai da composição evita reimportação da ponte nativa.
Import-Module (Join-Path $root 'src/modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
# Informações de Write-Host são capturadas em PS5.1; amostrar no limite de cada poll.
& $start -Name $name -AcknowledgeSyntheticGap -MaxPolls $expectedPolls 6>&1 | ForEach-Object {
    if ($_ -is [Management.Automation.InformationRecord]) {
        $line=[string]$_.MessageData
        $match=[regex]::Match($line,$pattern,[Text.RegularExpressions.RegexOptions]::CultureInvariant)
        if ($match.Success) {
            $number=[int]$match.Groups[1].Value
            $state=$match.Groups[2].Value
            $critical=[long]$match.Groups[3].Value
            $analytical=[long]$match.Groups[4].Value
            $backlog=[long]$match.Groups[5].Value
            $reportState=$match.Groups[6].Value
            if ($number -ne ($samples.Count+1) -or $state -cnotin @('Available','GapAcknowledged','Completed') -or
                $reportState -cne 'Available' -or $backlog -ne ($critical-$analytical) -or $backlog -lt 0 -or $backlog -gt 7) {
                throw 'TFI_M9C_OPERATION_POLL'
            }
            if ($samples.Count -gt 0 -and ($critical -lt $samples[$samples.Count-1].Critical -or
                $analytical -lt $samples[$samples.Count-1].Analytical)) { throw 'TFI_M9C_OPERATION_FRONTIER' }
            if ($null -eq $directory) {
                $directory=& (Get-Module TFI.Persistence) { param($lab) Get-TfiDbRoot $lab $false } $name
                $reportPath=Join-Path $directory 'reports/report.html'
            }
            # Apenas metadados dos quatro arquivos conhecidos na raiz própria.
            $database=Join-Path $directory 'tfi.db'
            $bytes=@{}
            foreach ($suffix in @('','-wal','-shm','-journal')) {
                $file=$database+$suffix
                $bytes[$suffix]=0L
                if (Test-Path -LiteralPath $file -PathType Leaf) {
                    $item=Get-Item -LiteralPath $file -Force
                    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_M9C_OPERATION_PATH' }
                    $bytes[$suffix]=[long]$item.Length
                }
            }
            $html=Get-Item -LiteralPath $reportPath -Force
            if ($html.Attributes -band [IO.FileAttributes]::ReparsePoint -or $html.Length -le 0) { throw 'TFI_M9C_OPERATION_HTML' }
            $process.Refresh()
            $samples.Add([pscustomobject]@{Poll=$number;State=$state;Critical=$critical;Analytical=$analytical;Backlog=$backlog
                ElapsedMs=$clock.Elapsed.TotalMilliseconds;CpuMs=$process.TotalProcessorTime.TotalMilliseconds
                RamBytes=$process.WorkingSet64;PrivateBytes=$process.PrivateMemorySize64;PeakRamBytes=$process.PeakWorkingSet64
                DatabaseBytes=$bytes[''];WalBytes=$bytes['-wal'];TotalDbBytes=($bytes['']+$bytes['-wal']+$bytes['-shm']+$bytes['-journal'])
                ReportStamp=$html.LastWriteTimeUtc.Ticks})
            if ($number -le 12 -or $number % 20 -eq 0) { Write-Host $line }
        } elseif ($line -cmatch '\ATFI_MON_(?:POLL|REPORT_FAILED)') { throw 'TFI_M9C_OPERATION_OUTPUT' }
    } else {
        $results.Add($_)
    }
}
if ($results.Count -ne 1 -or $samples.Count -ne $expectedPolls) { throw 'TFI_M9C_OPERATION_SAMPLE_COUNT' }
$result=$results[0]
if ($result.State -cne 'Completed' -or -not $result.Completed -or $result.Polls -ne $expectedPolls -or
    $result.Critical -ne 37 -or $result.Analytical -ne 37 -or $result.Backlog -ne 0 -or
    $result.ReportState -cne 'Available' -or $result.StopReason -cne 'PollLimit') { throw 'TFI_M9C_OPERATION_FINAL' }
$completed=@($samples | Where-Object { $_.State -ceq 'Completed' })
if ($completed.Count -lt 90 -or @($completed | Where-Object { $_.Critical -ne 37 -or $_.Analytical -ne 37 -or $_.Backlog -ne 0 }).Count -ne 0) {
    throw 'TFI_M9C_OPERATION_IDLE'
}
$first=@($completed | Select-Object -First 30)
$last=@($completed | Select-Object -Last 30)
function Median([double[]]$Values) {
    [array]::Sort($Values)
    ($Values[14]+$Values[15])/2.0
}
$idleStart=$completed[0]
$idleEnd=$completed[-1]
$idleMs=$idleEnd.ElapsedMs-$idleStart.ElapsedMs
if ($idleMs -lt 120000) { throw 'TFI_M9C_OPERATION_WINDOW' }
$cpuPercent=100.0*($idleEnd.CpuMs-$idleStart.CpuMs)/$idleMs
$privateDelta=(Median @($last.PrivateBytes))-(Median @($first.PrivateBytes))
$peak=($samples | Measure-Object PeakRamBytes -Maximum).Maximum
$disk=($samples | Measure-Object TotalDbBytes -Maximum).Maximum
$writes=@($completed.ReportStamp | Select-Object -Unique).Count
$stats=[ordered]@{Polls=$samples.Count;CompletedPolls=$completed.Count;IdleMs=[math]::Round($idleMs,2)
    TotalMs=[math]::Round($clock.Elapsed.TotalMilliseconds,2);IdleCpuOneCorePct=[math]::Round($cpuPercent,2)
    CpuTotalMs=[math]::Round($idleEnd.CpuMs,2);PeakRamBytes=[long]$peak
    IdlePrivateDeltaBytes=[long]$privateDelta;IdlePrivateStartMedianBytes=[long](Median @($first.PrivateBytes))
    IdlePrivateEndMedianBytes=[long](Median @($last.PrivateBytes))
    DatabaseMaxBytes=[long](($samples | Measure-Object DatabaseBytes -Maximum).Maximum)
    WalMaxBytes=[long](($samples | Measure-Object WalBytes -Maximum).Maximum)
    TotalDbMaxBytes=[long]$disk;BacklogMax=[long](($samples | Measure-Object Backlog -Maximum).Maximum)
    IdleReportVersions=$writes;Critical=$result.Critical;Analytical=$result.Analytical;Backlog=$result.Backlog}
Write-Host ('M9C_OPERATION '+(ConvertTo-Json -InputObject $stats -Compress))
# Limiares de triagem do laboratório, não SLA ou garantia de ausência de vazamento.
if ($disk -gt 512MB -or $writes -lt 2 -or $peak -gt 1GB -or $privateDelta -gt 128MB -or $cpuPercent -lt 0 -or $cpuPercent -gt 25) {
    throw 'TFI_M9C_OPERATION_LIMIT'
}
$read=Open-TfiPersistence -Name $name -ReadOnly
try {
    $frontier=Get-TfiPersistenceState $read 'demo-01'
    $diag=Get-TfiPersistenceDiagnostics $read
    if ($frontier.confirmed -ne 37 -or $frontier.projected -ne 37 -or
        $diag.Capacity.PendingObservations -ne 0 -or $diag.Journal -cne 'wal') { throw 'TFI_M9C_OPERATION_REOPEN' }
} finally { Close-TfiPersistence $read }
Write-Host "TFI_M9C_OPERATION_OK polls=$expectedPolls laboratório=$name"
