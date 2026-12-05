#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree,[ValidateRange(3,5)][int]$Repetitions=3)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_BENCH_IDENTITY' }
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/ReportingSynthetic.ps1')
    function Invoke-W42Trial([string]$Profile,[string]$Mode) {
        $cfg=Read-TfiSyntheticFixture 'config/multichannel.concurrent.synthetic.example.json'
        $cfg.Mode=$Mode;$cfg.Outlook.Enabled=$true;$cfg.PollMilliseconds=100;$cfg.BatchSize=3
        $want=8
        if ($Profile -ceq 'SlowOutlook') { $cfg.OutlookDelayMilliseconds=1000 }
        if ($Profile -ceq 'BurstTeams') { $cfg.Teams.ScenarioIds=@('SIM-024');$want=10 }
        $settings=ConvertTo-TfiMultichannelSettings $cfg
        $lab='wave04-'+[guid]::NewGuid().ToString('N')
        $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch $settings.BatchSize
        try {
            $run=Invoke-TfiMultichannel $store $settings 1000
            if (-not $run.TeamsComplete -or -not $run.OutlookComplete -or $run.Teams.Frontier.Critical -ne $want -or
                $run.Teams.Frontier.Analytical -ne $want -or $run.Outlook.Summary.Observations -ne 19 -or
                @($run.Sources | Where-Object { $_.Failures -ne 0 }).Count -ne 0) { throw 'TFI_BENCH_INCOMPLETE' }
            & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $store
            $domain=[pscustomobject]@{
                Teams=[pscustomobject]@{Summary=$run.Teams.Summary;Rows=$run.Teams.Rows;Detail=$run.Teams.Detail;ClassificationVersions=$run.Teams.ClassificationVersions}
                Outlook=[pscustomobject]@{Summary=$run.Outlook.Summary;Rows=$run.Outlook.Rows;Dispositions=$run.Outlook.Dispositions}
            }
            $hash=Get-TfiOutlookHash (ConvertTo-Json -InputObject $domain -Depth 12 -Compress)
            [pscustomobject]@{Profile=$Profile;Mode=$Mode;DomainSha256=$hash;ElapsedMs=$run.ElapsedMs;ThroughputWorkload=$run.WorkloadThroughput
                PeakSlots=$run.PeakSlots;PeakCredits=$run.PeakCredits;Resources=$run.Resources;Sources=$run.Sources}
        } finally { Close-TfiPersistence $store }
    }
    # Corpus controlado e limitado; não chamar de dimensionamento de produção.
    foreach ($profile in @('Balanced','SlowOutlook','BurstTeams')) {
        $warm=Invoke-W42Trial $profile 'Sequential';$baseline=$warm.DomainSha256
        $warm=Invoke-W42Trial $profile 'Concurrent'
        if ($warm.DomainSha256 -cne $baseline) { throw 'TFI_BENCH_WARM_DOMAIN' }
        $times=@{Sequential=[Collections.Generic.List[double]]::new();Concurrent=[Collections.Generic.List[double]]::new()}
        for ($i=0;$i -lt $Repetitions;$i++) {
            $order=if ($i%2 -eq 0) {@('Sequential','Concurrent')} else {@('Concurrent','Sequential')}
            foreach ($mode in $order) {
                $trial=Invoke-W42Trial $profile $mode
                if ($trial.DomainSha256 -cne $baseline) { throw 'TFI_BENCH_DOMAIN' }
                $times[$mode].Add($trial.ElapsedMs)
                Write-Host ('WAVE04A2_BENCH '+(ConvertTo-Json -InputObject $trial -Depth 10 -Compress))
            }
        }
        $seq=Measure-TfiSupervisorSamples $times.Sequential;$con=Measure-TfiSupervisorSamples $times.Concurrent
        Write-Host ('WAVE04A2_BENCH_SUMMARY '+(ConvertTo-Json -InputObject ([pscustomobject]@{Profile=$profile;Sequential=$seq;Concurrent=$con
            MedianDeltaPercent=100.0*($con.P50/$seq.P50-1);DomainSha256=$baseline}) -Depth 5 -Compress))
    }
    if (@(git status --porcelain).Count -ne 0) { throw 'TFI_BENCH_WORKSPACE' }
    Write-Host 'WAVE04A2_BENCH_OK'
} finally { Pop-Location }
