#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[ValidateRange(3,5)][int]$Repetitions=3)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or (git rev-parse HEAD) -cne $ExpectedSha -or @(git status --porcelain).Count -ne 0) { throw 'TFI_BENCH_ENVIRONMENT' }
    . (Join-Path $root 'src/MultisourceSynthetic.ps1')
    . (Join-Path $root 'src/ReportingSynthetic.ps1')
    function Invoke-TfiBenchmarkTrial([string]$Profile,[string]$Mode) {
        $cfg=Read-TfiSyntheticFixture 'config/supervisor.synthetic.example.json'
        $cfg.Mode=$Mode; $cfg.Sources[1].Enabled=$true; $cfg.BatchSize=3
        $cfg.PollMilliseconds=100; $cfg.TimeoutMilliseconds=30000
        $cfg.Sources[0].ScenarioIds=@('SIM-001','SIM-003')
        $cfg.Sources[1].ScenarioIds=@('SIM-001','SIM-003')
        if ($Profile -ceq 'Slow') { $cfg.Sources[0].DelayMilliseconds=1500 }
        if ($Profile -ceq 'BurstRecovery') {
            $cfg.Sources[1].ScenarioIds=@('SIM-024')
            $cfg.Sources[1].DelayMilliseconds=5000
            $cfg.TimeoutMilliseconds=3000
            $cfg.MaxFailures=1
        }
        $settings=ConvertTo-TfiSupervisorSettings $cfg
        $lab='wave03-'+[guid]::NewGuid().ToString('N')
        $store=Open-TfiPersistence -Name $lab -Create -MaxBatch 3
        try {
            $first=Invoke-TfiSupervisor $store $settings 300
            $runs=@($first)
            if ($Profile -ceq 'BurstRecovery') {
                if ($first.Sources[1].Critical -ne 0 -or $first.Sources[1].Timeouts -ne 1 -or -not $first.Sources[0].Complete) { throw 'TFI_BENCH_RECOVERY_SETUP' }
                $cfg.Sources[1].DelayMilliseconds=0; $cfg.TimeoutMilliseconds=30000
                $settings=ConvertTo-TfiSupervisorSettings $cfg
                $runs+=@(Invoke-TfiSupervisor $store $settings 300)
            }
            $last=$runs[-1]
            $expected=if ($Profile -ceq 'BurstRecovery') {10} else {2}
            if (@($last.Sources | Where-Object { -not $_.Complete -or $_.Backlog -ne 0 }).Count -ne 0 -or $last.Sources[0].Critical -ne 2 -or $last.Sources[1].Critical -ne $expected) { throw 'TFI_BENCH_INCOMPLETE' }
            & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $store
            $domain=@(foreach ($source in $last.Sources) {
                $x=Get-TfiSyntheticInsights $store $source.Instance
                [pscustomobject]@{Instance=$source.Instance;Summary=$x.Summary;Rows=$x.Rows;Detail=$x.Detail}
            })
            $json=ConvertTo-Json -InputObject $domain -Depth 12 -Compress
            $sha=[Security.Cryptography.SHA256]::Create()
            try { $hash=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($json))).Replace('-','') } finally { $sha.Dispose() }
            $elapsed=($runs | Measure-Object -Property ElapsedMs -Sum).Sum
            [pscustomobject]@{Profile=$Profile;Mode=$Mode;DomainSha256=$hash;ElapsedMs=$elapsed
                Throughput=1000.0*(2+$expected)/$elapsed;Phases=$runs}
        } finally { Close-TfiPersistence $store }
    }
    # Perfis e ordem fixados antes da medição; aquecimento não conta nas rodadas medidas.
    # Não há publicação HTML no benchmark; mede-se o supervisor e sua instrumentação.
    foreach ($profile in @('Balanced','Slow','BurstRecovery')) {
        $warm=Invoke-TfiBenchmarkTrial $profile 'Sequential'
        $baseline=$warm.DomainSha256
        $warm=Invoke-TfiBenchmarkTrial $profile 'Concurrent'
        if ($warm.DomainSha256 -cne $baseline) { throw 'TFI_BENCH_WARM_DOMAIN' }
        $times=@{Sequential=[Collections.Generic.List[double]]::new();Concurrent=[Collections.Generic.List[double]]::new()}
        for ($i=0;$i -lt $Repetitions;$i++) {
            $order=if ($i%2 -eq 0) {@('Sequential','Concurrent')} else {@('Concurrent','Sequential')}
            foreach ($mode in $order) {
                $trial=Invoke-TfiBenchmarkTrial $profile $mode
                if ($trial.DomainSha256 -cne $baseline) { throw 'TFI_BENCH_DOMAIN' }
                $times[$mode].Add($trial.ElapsedMs)
                Write-Host ('WAVE03_BENCH '+(ConvertTo-Json -InputObject $trial -Depth 12 -Compress))
            }
        }
        $seq=Measure-TfiSupervisorSamples $times.Sequential
        $con=Measure-TfiSupervisorSamples $times.Concurrent
        Write-Host ('WAVE03_BENCH_SUMMARY '+(ConvertTo-Json -InputObject ([pscustomobject]@{Profile=$profile;Sequential=$seq;Concurrent=$con;MedianDeltaPercent=100.0*($con.P50/$seq.P50-1)}) -Depth 5 -Compress))
    }
    if (@(git status --porcelain).Count -ne 0) { throw 'TFI_BENCH_WORKSPACE' }
    Write-Host 'WAVE03_BENCH_OK'
} finally { Pop-Location }
