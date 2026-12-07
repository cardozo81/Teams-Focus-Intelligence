#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [ValidateSet('All','Metrics','Consolidation','Profile','Supervisor')][string]$Phase='All',
    [string]$PriorPipelineEvidence=(Join-Path $env:TEMP 'tfi-wave07e2-19f3ea45f9e54a399b6640e869f5ce42/pipeline-candidate-70.json')
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$base='a2b6e80eae842645ae0cc12a7b4b337228f7558c'
$utf8=[Text.UTF8Encoding]::new($false,$true)
$exe=Join-Path $PSHOME 'powershell.exe'
$checks=0
function Assert-7E3([bool]$Pass,[string]$Name) {
    if (-not $Pass) {throw "TFI_7E3_FAIL $Name"}
    $script:checks++
    Write-Host "TFI_7E3_CHECK $Name"
}
function Assert-7E3Identity {
    if ((git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or
        (git rev-parse 'HEAD^') -cne 'c79dc82594682d3da2b4c0c344d007e7e9e501a5' -or (git rev-parse 'HEAD^^') -cne $base -or @(git status --porcelain -uall).Count) {throw 'TFI_7E3_IDENTITY'}
}
function Read-7E3Json([string]$Path) {
    if (-not [IO.File]::Exists($Path) -or ([IO.FileInfo]::new($Path)).Length -gt 1048576) {throw 'TFI_7E3_EVIDENCE'}
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path,$utf8))
}
Push-Location $root
try {
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_7E3_ENV'}
    Assert-7E3Identity
    $allow=@('src/modules/TFI.PersistentPipeline/TFI.PersistentPipeline.psm1','src/Start-TfiMultichannelMonitor.ps1',
        'src/MultichannelSynthetic.ps1','src/HeterogeneousSynthetic.ps1','tests/engineering/Invoke-TfiWave07E2Probe.ps1',
        'tests/engineering/Test-TfiWave07E3Profile.ps1','docs/engineering/TFI-WAVE-07E3.md',
        'src/modules/TFI.Metrics/TFI.Metrics.psm1','src/modules/TFI.Consolidation/TFI.Consolidation.psm1')
    $delta=@(git diff --name-only $base HEAD)
    Assert-7E3 ($LASTEXITCODE -eq 0 -and $delta.Count -eq $allow.Count -and @($delta|Where-Object {$_ -cnotin $allow}).Count -eq 0) 'exact delta'
    foreach ($rel in $delta) {
        $path=Join-Path $root $rel
        if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'TFI_7E3_PATH'}
        $bytes=[IO.File]::ReadAllBytes($path);$null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
        Assert-7E3 ($bom -eq ($rel -match '\.ps(m)?1$')) "encoding $rel"
        if ($bom) {
            $tokens=$null;$errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
            if (@($errors).Count) {$errors|Format-List|Out-Host;throw "TFI_7E3_PARSER $rel"}
        }
    }
    $prior=Read-7E3Json $PriorPipelineEvidence
    Assert-7E3 ((Get-FileHash -LiteralPath $PriorPipelineEvidence -Algorithm SHA256).Hash -ceq '257DDD743943FCC8FE4D2B6CF1A725D95A4CEE8CB84E71EB1F6D5607511634C2' -and
        $prior.SHA -ceq '88568851a46f769815069351e6bdc8f816b67236' -and $prior.Result.State -ceq 'Complete' -and
        $prior.Result.Revisions -eq 70 -and $prior.Result.Canonical -ceq 'beb1ad477f784b6a01073f531f57fa1bbed402fadb280d2da911a74e90b6ff0d') 'preserved native canonical baseline'
    $dir=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07e3-profile-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($dir)
    Write-Host "TFI_7E3_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion) OS=$([Environment]::OSVersion.Version)"
    Write-Host "TFI_7E3_EVIDENCE $dir"
    $probe=Join-Path $PSScriptRoot 'Invoke-TfiWave07E2Probe.ps1'
    foreach ($suite in @('Metrics','Consolidation')) {
        if ($Phase -cin @('All',$suite)) {
            Write-Host "TFI_7E3_SUITE_START $suite"
            & $exe -NoProfile -NonInteractive -File (Join-Path $root "tests/unit/Test-Tfi$suite.ps1") | Out-Host
            if ($LASTEXITCODE -ne 0) {throw "TFI_7E3_SUITE_FAIL $suite"}
            Assert-7E3Identity
            Write-Host "TFI_7E3_SUITE_OK $suite"
        }
    }
    if ($Phase -cin @('All','Profile')) {
    $file=Join-Path $dir 'pipeline-profile-70.json'
    & $exe -NoProfile -NonInteractive -File $probe -Root $root -ExpectedSha $ExpectedSha -ExpectedTree $ExpectedTree -Mode Pipeline -Size 70 -BudgetSeconds 300 -ProfileStages -Output $file | Out-Host
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7E3_PROFILE_CHILD'}
    $data=Read-7E3Json $file
    Assert-7E3 ($data.SHA -ceq $ExpectedSha -and $data.Tree -ceq $ExpectedTree -and $data.Mode -ceq 'Pipeline') 'profile identity'
    Write-Host ('TFI_7E3_PROFILE_RAW '+(ConvertTo-Json -InputObject $data -Depth 20 -Compress))
    Assert-7E3 ($data.Result.State -ceq 'Complete' -and $data.Result.Revisions -eq 70 -and $data.Result.Canonical -ceq $prior.Result.Canonical) 'profile preserves durable domain'
    $batchStages=@('State','Collection','SourcePolicy','Normalization','History','LedgerPreparation','Integrity','LedgerIndex','Commit')
    $eventStages=@('EventDispatch','MessageAnalysis','AnalysisSerialization','Classification','AttentionStatePreparation','Attention',
        'AttentionStateMaterialization','Metrics','ClassificationVersionCheck','ConsolidationEnvelope','ChangeMaterialization')
    $stages=@($data.Result.StageProfile)
    Assert-7E3 ($stages.Count -eq ($batchStages.Count+$eventStages.Count) -and @($stages.Stage|Sort-Object -Unique).Count -eq $stages.Count) 'exclusive stage catalog'
    foreach ($stage in $stages) {
        $count=if ($stage.Stage -cin $batchStages) {10} elseif ($stage.Stage -cin $eventStages) {70} else {0}
        Assert-7E3 ($count -gt 0 -and $stage.Count -eq $count -and $stage.TotalMs -ge 0 -and $stage.MaxMs -ge 0 -and
            $stage.MaxMs -le $stage.TotalMs -and -not [double]::IsInfinity([double]$stage.TotalMs) -and -not [double]::IsNaN([double]$stage.TotalMs)) "stage $($stage.Stage)"
    }
    $total=[double](($data.Result.ProcessingIncludingAcquisition.Samples|Measure-Object -Sum).Sum)
    $accounted=[double](($stages|Measure-Object -Property TotalMs -Sum).Sum)
    Assert-7E3 ($total -gt 0 -and $accounted -gt 0 -and $accounted -le ($total+1)) 'non-overlapping durations'
    Write-Host ('TFI_7E3_STAGE_PROFILE '+(ConvertTo-Json -InputObject @($stages|Sort-Object TotalMs -Descending) -Depth 6 -Compress))
    Write-Host ('TFI_7E3_PROFILE_SUM '+(ConvertTo-Json -InputObject ([pscustomobject]@{ProcessingMs=$total;AccountedMs=$accounted;WallMs=$data.WallMs;PriorWallMs=$prior.WallMs;SHA256=(Get-FileHash -LiteralPath $file).Hash}) -Compress))
    }
    if ($Phase -cin @('All','Supervisor')) {
    # Prova negativa de escopo antes de criar qualquer laboratório.
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    $rejected=$false
    try { $null=Invoke-TfiHeterogeneousSupervisor $null ([pscustomobject]@{Schema='TFI.Multichannel/1.4';Mode='Concurrent';Ai=[pscustomobject]@{Enabled=$false}}) 10 -EngineeringBudgetSeconds 5 }
    catch { if ($_.Exception.Message -ceq 'TFI_ENG_FINITE_SYNTHETIC_ONLY') {$rejected=$true} else {throw} }
    Assert-7E3 $rejected 'concurrent engineering budget refused before store'
    $file=Join-Path $dir 'supervisor-budget.json'
    & $exe -NoProfile -NonInteractive -File $probe -Root $root -ExpectedSha $ExpectedSha -ExpectedTree $ExpectedTree -Mode Supervisor -Size 250 -BudgetSeconds 300 -SupervisorBudgetSeconds 5 -Output $file | Out-Host
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7E3_SUPERVISOR_CHILD'}
    $d=Read-7E3Json $file
    Assert-7E3 ($d.SHA -ceq $ExpectedSha -and $d.Tree -ceq $ExpectedTree -and $d.Mode -ceq 'Supervisor' -and
        $d.Result.State -ceq 'TimeBudget' -and $d.Result.Observations -lt 342 -and $d.Result.Sources.Count -eq 4 -and
        $d.Result.EngineeringExecution.BudgetSeconds -eq 5 -and $d.Result.EngineeringExecution.LoopAndDrainMs -ge 5000 -and
        $d.Result.EngineeringExecution.Scope -ceq 'AdmissionAtSafeBoundary' -and $d.Result.Demand.Operations.Pending -eq 0 -and
        (Get-FileHash -LiteralPath $d.Result.Report -Algorithm SHA256).Hash -ceq $d.Result.ReportSHA256) 'bounded admission and final report'
    Write-Host ('TFI_7E3_BUDGET '+(ConvertTo-Json -InputObject ([pscustomobject]@{Observations=$d.Result.Observations;Rounds=$d.Result.Rounds;Execution=$d.Result.EngineeringExecution;WallMs=$d.WallMs;SHA256=(Get-FileHash -LiteralPath $file).Hash}) -Depth 6 -Compress))
    }
    Assert-7E3Identity
    Write-Host "TFI_7E3_PROFILE_GATE_OK phase=$Phase checks=$checks; full capacity still pending"
} finally {Pop-Location}
