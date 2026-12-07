#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [Parameter(Mandatory)][string]$BaselineRoot,
    [ValidateSet('All','Contracts','ResidualAll','ResidualContracts','Scale','Pipeline','Supervisor')][string]$Phase='All',
    [ValidateRange(60,300)][int]$AcquisitionBudgetSeconds=120,
    [ValidateRange(120,600)][int]$PipelineBudgetSeconds=300,
    [string]$PriorValidationProfile=(Join-Path $env:TEMP 'tfi-wave07e-8fe93b4c2d954e01ba608b22f85e33e1/validation-profile.json')
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$baseRoot=(Resolve-Path -LiteralPath $BaselineRoot).Path
$baseSha='68772a5995ec362b4dac7e32baa6290a7710e71e'
$baseTree='8d459a2d5504c598ad1f92da383e2290c6bb237e'
$utf8=[Text.UTF8Encoding]::new($false,$true)
$exe=Join-Path $PSHOME 'powershell.exe'
$probe=Join-Path $PSScriptRoot 'Invoke-TfiWave07E2Probe.ps1'
Push-Location $root
try {
    function Assert-7E2Gate([bool]$Pass,[string]$Name) {
        if (-not $Pass) {throw "TFI_7E2_FAIL $Name"}
        $script:checks7e2++;Write-Host "TFI_7E2_CHECK $Name"
    }
    function Assert-7E2Root([string]$Path,[string]$Sha,[string]$Tree) {
        Push-Location $Path
        try {
            if ((git rev-parse HEAD) -cne $Sha -or (git rev-parse 'HEAD^{tree}') -cne $Tree -or
                @(git status --porcelain -uall).Count) {throw 'TFI_7E2_WORKSPACE'}
        } finally {Pop-Location}
    }
    $script:checks7e2=0
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or $root -ieq $baseRoot) {throw 'TFI_7E2_ENV'}
    Assert-7E2Root $root $ExpectedSha $ExpectedTree
    Assert-7E2Root $baseRoot $baseSha $baseTree
    # Hotfix apenas do gate/documentação: o candidato funcional anterior permanece intacto.
    $priorCandidate='823427d292154926eb47385bc9ef30f26e1a8101'
    $priorTree='6465db6d9bcde96314e94507e3838c28be681b4a'
    if ((git rev-parse 'HEAD^') -cne $priorCandidate -or
        (git rev-parse ($priorCandidate+'^{tree}')) -cne $priorTree -or
        (git rev-parse ($priorCandidate+'^')) -cne $baseSha) {throw 'TFI_7E2_PARENT'}
    $hotfixDelta=@(git diff --name-only $priorCandidate HEAD)
    if ($LASTEXITCODE -ne 0 -or $hotfixDelta.Count -ne 2 -or
        @($hotfixDelta|Where-Object {$_ -cnotin @('tests/engineering/Test-TfiWave07E2.ps1','docs/engineering/TFI-WAVE-07E2.md')}).Count) {
        throw 'TFI_7E2_HOTFIX_DELTA'
    }
    $allow=@('AGENTS.md','docs/engineering/TFI-WAVE-07E2.md',
        'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1','src/modules/TFI.Contracts/TFI.Contracts.psm1',
        'src/modules/TFI.Collection/TFI.Collection.psm1','src/modules/TFI.Normalization/TFI.Normalization.psm1',
        'tests/engineering/Invoke-TfiWave07E2Probe.ps1','tests/engineering/Test-TfiWave07E2.ps1')
    $delta=@(git diff --name-only $baseSha HEAD)
    if ($LASTEXITCODE -ne 0 -or $delta.Count -ne $allow.Count -or @($delta|Where-Object {$_ -cnotin $allow}).Count) {throw 'TFI_7E2_DELTA'}
    foreach ($rel in $delta) {
        $path=Join-Path $root $rel
        $item=Get-Item -LiteralPath $path -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'TFI_7E2_PATH'}
        $bytes=[IO.File]::ReadAllBytes($path);$null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
        if ($bom -ne ($rel -match '\.ps(m)?1$')) {throw 'TFI_7E2_ENCODING'}
        if ($bom) {
            $tokens=$null;$errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
            if (@($errors).Count) {$errors|Format-List|Out-Host;throw "TFI_7E2_PARSER $rel"}
        }
    }
    $dir=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07e2-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($dir)
    Write-Host "TFI_7E2_ENV SHA=$ExpectedSha TREE=$ExpectedTree BASE=$baseSha PS=$($PSVersionTable.PSVersion) OS=$([Environment]::OSVersion.Version)"
    Write-Host "TFI_7E2_EVIDENCE $dir"
    function Get-7E2Json($Value) {ConvertTo-Json -InputObject $Value -Depth 20 -Compress}
    function Write-7E2Evidence($Value,[string]$Name) {
        $file=Join-Path $dir $Name
        $bytes=$utf8.GetBytes((Get-7E2Json $Value))
        $fd=[IO.File]::Open($file,'CreateNew','Write','None')
        try {$fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)} finally {$fd.Dispose()}
        Write-Host "TFI_7E2_ARTIFACT $Name SHA256=$((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)"
    }
    function Invoke-7E2Probe([string]$Mode,[string]$Version,[int]$Size,[int]$Budget,[string]$Name) {
        $path=Join-Path $dir ($Name+'.json')
        $which=if ($Version -ceq 'Base') {$baseRoot} else {$root}
        $sha=if ($Version -ceq 'Base') {$baseSha} else {$ExpectedSha}
        $tree=if ($Version -ceq 'Base') {$baseTree} else {$ExpectedTree}
        & $exe -NoProfile -NonInteractive -File $probe -Root $which -ExpectedSha $sha -ExpectedTree $tree -Mode $Mode -Output $path -Size $Size -BudgetSeconds $Budget | Out-Host
        if ($LASTEXITCODE -ne 0 -or -not [IO.File]::Exists($path)) {throw "TFI_7E2_CHILD $Name"}
        $data=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path,$utf8))
        Assert-7E2Gate ($data.Schema -ceq 'TFI.Wave07E2.Probe/1.0' -and $data.Mode -ceq $Mode -and $data.SHA -ceq $sha -and $data.Tree -ceq $tree -and
            $data.Result.State -cin @('Complete','TimeBudget')) "probe identity $Name"
        Write-Host "TFI_7E2_ARTIFACT $Name.json SHA256=$((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash)"
        $data
    }
    $status=[ordered]@{Contracts='NotRun';Scale='NotRun';Pipeline='NotRun';Supervisor='NotRun'}
    if ($Phase -cin @('All','Contracts')) {
        foreach ($suite in @('tests/contracts/Test-TfiContracts.ps1','tests/synthetic/Test-TfiSynthetic.ps1',
                'tests/unit/Test-TfiCollection.ps1','tests/unit/Test-TfiNormalization.ps1')) {
            & $exe -NoProfile -NonInteractive -File (Join-Path $root $suite) | Out-Host
            if ($LASTEXITCODE -ne 0) {throw "TFI_7E2_SUITE $suite"}
            Write-Host "TFI_7E2_SUITE_OK $suite"
        }
        Import-Module (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1') -Force
        $adapter=Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -Force -PassThru
        $fixture=Join-Path $dir 'catalog-cache-fixture.json'
        [IO.File]::WriteAllText($fixture,'{"Version":"a"}',$utf8)
        $stamp=[IO.File]::GetLastWriteTimeUtc($fixture)
        $a=& $adapter {param($p) Get-TfiSyntheticCatalogSnapshot $p} $fixture
        [IO.File]::WriteAllText($fixture,'{"Version":"b"}',$utf8);[IO.File]::SetLastWriteTimeUtc($fixture,$stamp)
        $b=& $adapter {param($p) Get-TfiSyntheticCatalogSnapshot $p} $fixture
        Assert-7E2Gate ($a.Hash -cne $b.Hash -and $a.Catalog.Version -ceq 'a' -and $b.Catalog.Version -ceq 'b') 'catalog same size/mtime changed'
        [IO.File]::WriteAllText($fixture,'{"Version":',$utf8)
        $rejected=$false
        try {$null=& $adapter {param($p) Get-TfiSyntheticCatalogSnapshot $p} $fixture} catch {$rejected=$true}
        Assert-7E2Gate $rejected 'invalid current catalog never returns stale cache'
        [IO.File]::WriteAllText($fixture,'{"Version":"a"}',$utf8)
        $again=& $adapter {param($p) Get-TfiSyntheticCatalogSnapshot $p} $fixture
        Assert-7E2Gate ($again.Hash -ceq $a.Hash -and $again.Catalog.Version -ceq 'a') 'catalog recovery by exact text'
        $cfg=[pscustomobject]@{CatalogVersion='1.0';InstanceId='wave07e2-proof';Seed=17;StartUtc='2026-12-02T12:00:00Z';IntervalSeconds=1;Cycles=1;BurstCount=7;ScenarioIds=@('SIM-024')}
        $batch=Get-TfiSyntheticBatch -Configuration $cfg -BatchSize 7
        Assert-7E2Gate ($null -eq $batch.Error -and $batch.Events.Count -eq 7) 'proof fixture'
        $valid=Test-TfiContract -Contract SourceEvent -SourceRows $batch.Events -OrdinaryProof
        Assert-7E2Gate ($valid.IsValid -and $null -eq $valid.InvalidIndex) 'ordinary positive proof'
        $bad=ConvertFrom-Json -InputObject (Get-7E2Json $batch.Events[0]);$bad.EventRevision=0
        $invalid=Test-TfiContract -Contract SourceEvent -SourceRows @($batch.Events[0],$bad,$batch.Events[1]) -OrdinaryProof
        Assert-7E2Gate (-not $invalid.IsValid -and $invalid.InvalidIndex -eq 1) 'invalid row no proof'
        $unusual=ConvertFrom-Json -InputObject (Get-7E2Json $batch.Events[0]);$unusual.PSObject.Properties.Remove('Text')
        $unusual|Add-Member -MemberType ScriptProperty -Name Text -Value {throw 'proof must not evaluate getter'}
        $declined=Test-TfiContract -Contract SourceEvent -SourceRows @($batch.Events[0],$unusual,$batch.Events[1]) -OrdinaryProof
        Assert-7E2Gate (-not $declined.IsValid -and $null -eq $declined.InvalidIndex -and $declined.Errors.Count -eq 0) 'getter not evaluated'
        $old=Test-TfiContract -Contract SourceEvent -SourceRows $batch.Events
        Assert-7E2Gate ($old.IsValid -and -not (Test-TfiContract -Contract SourceEvent -MetricRows $batch.Events).IsValid) 'existing batch boundaries preserved'
    }
    if ($Phase -cin @('ResidualAll','ResidualContracts')) {
        Write-Host "TFI_7E2_PRESERVED source=human-log SHA=$priorCandidate TREE=$priorTree suites=194 focal=8"
        Write-Host 'TFI_7E2_PRESERVED scope=contracts,synth,collection,normalization,cache,ordinary-proof; not reexecuted'
    }
    if ($Phase -cin @('All','Contracts','ResidualAll','ResidualContracts')) {
        $priorHash='F86444CE6C407AC9A2796BDABF58199C558A51F80671F14BCE8D2F1F61E0CAD6'
        $priorState='Unavailable';$priorSummary=$null
        if ([IO.File]::Exists($PriorValidationProfile) -and ([IO.FileInfo]::new($PriorValidationProfile)).Length -le 65536 -and
            (Get-FileHash -LiteralPath $PriorValidationProfile -Algorithm SHA256).Hash -ceq $priorHash) {
            # Desktop 5.1 entrega o array JSON como um único objeto de pipeline.
            # Atribuição separada + enumeração explícita evita @(@(...)).
            $decoded=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($PriorValidationProfile,$utf8))
            $prior=@($decoded | ForEach-Object {$_})
            if ($prior.Count -ne 10) {throw 'TFI_7E2_PRIOR_PROFILE_SHAPE'}
            foreach ($entry in $prior) {
                if ($entry -isnot [pscustomobject] -or
                    @($entry.PSObject.Properties.Name).Count -ne 4 -or
                    @('Mode','Round','Rows','Ms' | Where-Object {$_ -cnotin $entry.PSObject.Properties.Name}).Count -or
                    $entry.Mode -cnotin @('Scalar','Batch') -or $entry.Rows -ne 100 -or
                    $entry.Round -notin 1..5 -or $entry.Ms -is [string] -or
                    [double]::IsNaN([double]$entry.Ms) -or [double]::IsInfinity([double]$entry.Ms) -or
                    [double]$entry.Ms -lt 0) {throw 'TFI_7E2_PRIOR_PROFILE_SHAPE'}
            }
            $priorSummary=@(foreach ($mode in @('Scalar','Batch')) {
                $samples=@($prior|Where-Object {$_.Mode -ceq $mode})
                $rounds=@($samples|ForEach-Object {$_.Round}|Sort-Object -Unique)
                $times=@($samples|ForEach-Object {[double]$_.Ms}|Sort-Object)
                if ($times.Count -ne 5 -or $rounds.Count -ne 5) {throw 'TFI_7E2_PRIOR_PROFILE_SHAPE'}
                [pscustomobject]@{Mode=$mode;Count=$times.Count;P50Ms=$times[2];MaxMs=$times[-1]}
            })
            Assert-7E2Gate ($priorSummary.Count -eq 2) 'prior validation profile PS5.1 array enumeration'
            $priorState='HashVerified'
        }
        Write-7E2Evidence ([pscustomobject]@{State=$priorState;ExpectedHash=$priorHash;Summary=$priorSummary}) 'prior-validation.json'
        $left=Invoke-7E2Probe Parity Base 1000 $AcquisitionBudgetSeconds 'parity-base'
        $right=Invoke-7E2Probe Parity Candidate 1000 $AcquisitionBudgetSeconds 'parity-candidate'
        Assert-7E2Gate ((Get-7E2Json $left.Result.Semantic) -ceq (Get-7E2Json $right.Result.Semantic)) 'source and boundaries canonical parity'
        $timing=@(foreach ($batchSize in @(3,7)) {
            foreach ($stage in @('Adapter','Collection','Normalization')) {
                $before=@($left.Result.StageSamples|Where-Object {$_.Stage -ceq $stage -and $_.BatchSize -eq $batchSize}|ForEach-Object {[double]$_.Milliseconds}|Sort-Object)
                $after=@($right.Result.StageSamples|Where-Object {$_.Stage -ceq $stage -and $_.BatchSize -eq $batchSize}|ForEach-Object {[double]$_.Milliseconds}|Sort-Object)
                Assert-7E2Gate ($before.Count -eq 5 -and $after.Count -eq 5) "stage sample count $stage batch $batchSize"
                [pscustomobject]@{Stage=$stage;BatchSize=$batchSize;CountPerVersion=5;BaseP50Ms=$before[2];CandidateP50Ms=$after[2];BaseMaxMs=$before[-1];CandidateMaxMs=$after[-1]}
            }
        })
        Write-7E2Evidence $timing 'boundary-timings.json'
        Write-Host ('TFI_7E2_BOUNDARY_TIMINGS '+(Get-7E2Json $timing))
        $status.Contracts=if ($Phase -cin @('ResidualAll','ResidualContracts')) {'ResidualComplete'} else {'Complete'}
        Write-Host 'TFI_7E2_CONTRACTS_OK'
    }
    if ($Phase -cin @('All','ResidualAll','Scale')) {
        $b=Invoke-7E2Probe Acquisition Base 1000 $AcquisitionBudgetSeconds 'acquisition-base-1000'
        $a=Invoke-7E2Probe Acquisition Candidate 1000 $AcquisitionBudgetSeconds 'acquisition-candidate-1000'
        Assert-7E2Gate ($a.Result.State -ceq 'Complete' -and $b.Result.State -ceq 'Complete' -and $a.Result.Revisions -eq 1000 -and $b.Result.Revisions -eq 1000) 'paired 1k acquisition'
        $rows=[Collections.Generic.List[object]]::new();$rows.Add($b);$rows.Add($a)
        $status.Scale='Complete'
        foreach ($size in @(5000,10000,25000)) {
            $r=Invoke-7E2Probe Acquisition Candidate $size $AcquisitionBudgetSeconds "acquisition-candidate-$size"
            $rows.Add($r)
            if ($r.Result.State -cne 'Complete') {$status.Scale='TimeBudget';break}
        }
        Write-7E2Evidence $rows.ToArray() 'acquisition-summary.json'
        $overview=@(foreach ($r in $rows) {
            [pscustomobject]@{SHA=$r.SHA;Requested=$r.Result.Requested;Revisions=$r.Result.Revisions;State=$r.Result.State;WallMs=$r.WallMs
                CpuMs=$r.CpuMs;P95Ms=$r.Result.Latency.P95;Samples=$r.Result.Latency.Count}
        })
        Write-Host ('TFI_7E2_ACQUISITION '+(Get-7E2Json $overview))
        Write-Host "TFI_7E2_SCALE state=$($status.Scale)"
    }
    if ($Phase -cin @('All','ResidualAll','Pipeline')) {
        $before=Invoke-7E2Probe Pipeline Base 70 $PipelineBudgetSeconds 'pipeline-base-70'
        $after=Invoke-7E2Probe Pipeline Candidate 70 $PipelineBudgetSeconds 'pipeline-candidate-70'
        Assert-7E2Gate ($before.Result.State -ceq 'Complete' -and $after.Result.State -ceq 'Complete' -and
            $before.Result.Revisions -eq 70 -and $after.Result.Revisions -eq 70 -and $before.Result.Canonical -ceq $after.Result.Canonical) 'paired durable Teams pipeline'
        $rows=[Collections.Generic.List[object]]::new();$rows.Add($before);$rows.Add($after)
        $status.Pipeline='Complete'
        foreach ($size in @(250,1000)) {
            $r=Invoke-7E2Probe Pipeline Candidate $size $PipelineBudgetSeconds "pipeline-candidate-$size"
            $rows.Add($r)
            if ($r.Result.State -cne 'Complete') {$status.Pipeline='TimeBudget';break}
        }
        Write-7E2Evidence $rows.ToArray() 'pipeline-summary.json'
        $overview=@(foreach ($r in $rows) {
            [pscustomobject]@{SHA=$r.SHA;Requested=$r.Result.Requested;Revisions=$r.Result.Revisions;State=$r.Result.State
                WallMs=$r.WallMs;CpuMs=$r.CpuMs;Canonical=$r.Result.Canonical;Lab=$r.Result.Lab}
        })
        Write-Host ('TFI_7E2_PIPELINE '+(Get-7E2Json $overview))
        Write-Host "TFI_7E2_PIPELINE state=$($status.Pipeline)"
    }
    if ($Phase -cin @('All','ResidualAll','Supervisor')) {
        $s=Invoke-7E2Probe Supervisor Candidate 250 $PipelineBudgetSeconds 'supervisor-candidate'
        Assert-7E2Gate ($s.Result.State -ceq 'Complete' -and $s.Result.Observations -eq 342 -and $s.Result.Sources.Count -eq 4 -and
            (Get-FileHash -LiteralPath $s.Result.Report -Algorithm SHA256).Hash -ceq $s.Result.ReportSHA256) 'normal monitor and HTML evidence'
        $status.Supervisor='Complete'
        Write-Host ('TFI_7E2_SUPERVISOR '+(Get-7E2Json ($s.Result|Select-Object Lab,Observations,Rounds,Report,ReportSHA256)))
    }
    Assert-7E2Root $root $ExpectedSha $ExpectedTree
    Assert-7E2Root $baseRoot $baseSha $baseTree
    Write-7E2Evidence ([pscustomobject]@{SHA=$ExpectedSha;Tree=$ExpectedTree;Phase=$Phase;Checks=$script:checks7e2;Stages=[pscustomobject]$status}) 'gate-summary.json'
    Write-Host ('TFI_7E2_GATE_VERIFIED '+(Get-7E2Json ([pscustomobject]@{SHA=$ExpectedSha;Tree=$ExpectedTree;Phase=$Phase;Checks=$script:checks7e2;Stages=[pscustomobject]$status})))
} finally {Pop-Location}
