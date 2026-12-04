# Amostragem opcional do próprio processo, sem persistência adicional ou rede.
function Get-TfiMonitorResourceSample {
    try {
        $process=[Diagnostics.Process]::GetCurrentProcess()
        try {
            $process.Refresh()
            $cpuTicks=$process.TotalProcessorTime.Ticks
            $workingSet=$process.WorkingSet64
            $tick=[Diagnostics.Stopwatch]::GetTimestamp()
            $logical=[Environment]::ProcessorCount
            if ($cpuTicks -lt 0 -or $workingSet -lt 0 -or $logical -lt 1) { return $null }
            [pscustomobject]@{Tick=[long]$tick;CpuTicks=[long]$cpuTicks;WorkingSetBytes=[long]$workingSet;LogicalProcessors=[int]$logical}
        } finally { $process.Dispose() }
    } catch {
        # Ausência de permissão/contador não interrompe a coleta; não expor exceção.
        return $null
    }
}

function New-TfiMonitorTelemetry {
    param($Previous,$Current,[double]$StepMs,[long]$Poll,[string]$StepState)
    $cpu=$null; $window=$null; $memory=$null; $logical=$null
    if ($null -ne $Current) {
        if ($Current.WorkingSetBytes -ge 0) { $memory=[double]$Current.WorkingSetBytes/1MB }
        if ($Current.LogicalProcessors -gt 0) { $logical=[int]$Current.LogicalProcessors }
        if ($null -ne $Previous -and $null -ne $logical -and $Previous.LogicalProcessors -eq $logical) {
            $elapsed=([double]$Current.Tick-[double]$Previous.Tick)/[Diagnostics.Stopwatch]::Frequency
            $used=([double]$Current.CpuTicks-[double]$Previous.CpuTicks)/[TimeSpan]::TicksPerSecond
            if ($elapsed -gt 0 -and $used -ge 0) {
                $candidate=100.0*$used/($elapsed*$logical)
                if ($candidate -ge 0 -and $candidate -le 100) {
                    $cpu=[double]$candidate
                    $window=[double]($elapsed*1000.0)
                }
            }
        }
    }
    [pscustomobject]@{
        Schema='TFI.MonitorTelemetry/1.0'
        SampleUtc=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        Poll=$Poll;StepState=$StepState;StepMs=$StepMs
        CpuPercent=$cpu;CpuWindowMs=$window;WorkingSetMiB=$memory;LogicalProcessors=$logical
    }
}
