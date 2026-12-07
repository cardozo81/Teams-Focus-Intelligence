#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [string]$VerifiedArtifacts,[ValidatePattern('\A[A-Fa-f0-9]{64}\z')][string]$ArtifactsSha256,
    [string]$QualityArtifact,[ValidatePattern('\A[A-Fa-f0-9]{64}\z')][string]$QualitySha256,
    [string]$GovernanceArtifact,[ValidatePattern('\A[A-Fa-f0-9]{64}\z')][string]$GovernanceSha256,
    [string]$ReviewA,[string]$ReviewB,[string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
function Write-7DJson($Value,[string]$File) {
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $Value -Depth 18 -Compress))
    $output=[IO.File]::Open($File,'CreateNew','Write','None')
    try {$output.Write($bytes,0,$bytes.Length);$output.Flush($true)} finally {$output.Dispose()}
}
function Assert-7D($Ok,[string]$Label) {
    if (-not $Ok) {throw "TFI_7D_FAIL $Label"}
    $script:checks7d++
    Write-Host "TFI_7D_CHECK $Label"
}
function Read-7DJson([string]$Path) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true)))
}
function Get-7DArtifact([string]$Path,[string]$Hash) {
    $file=Get-Item -LiteralPath $Path
    $temp=(Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')+'\'
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -gt 32MB -or
        -not $file.FullName.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase) -or $Hash -cnotmatch '\A[A-Fa-f0-9]{64}\z' -or
        (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ine $Hash) {throw 'TFI_7D_ARTIFACT_PIN'}
    $file.FullName
}
function Invoke-7DNativeTool([string]$Name,[string[]]$Arguments) {
    & (Join-Path $PSHOME 'powershell.exe') -NoProfile -File (Join-Path $PSScriptRoot $Name) @Arguments | Out-Host
    if ($LASTEXITCODE) {throw "TFI_7D_TOOL $Name"}
}
$base='1077326c7e5eb10e5f5ad6333bf890c9cd3b5c66'
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess -or
        (git branch --show-current) -cne 'main' -or (git rev-parse HEAD) -cne $ExpectedSha -or
        (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain -uall).Count) {throw 'TFI_7D_IDENTITY'}
    git merge-base --is-ancestor $base HEAD
    if ($LASTEXITCODE) {throw 'TFI_7D_BASE'}
    $delta=@(git diff --name-only $base HEAD)
    if (-not $delta.Count -or @($delta | Where-Object {$_ -match '^src/modules/TFI.Persistence/|^config/operational.bundle|^tests/engineering/Test-TfiWave07[ABC]'}).Count) {throw 'TFI_7D_PROTECTED_DELTA'}
    foreach ($name in $delta) {
        $path=Join-Path $root $name
        if ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'TFI_7D_PATH'}
        $bytes=[IO.File]::ReadAllBytes($path)
        $null=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
        $bom=$bytes.Length -ge 3 -and ($bytes[0..2] -join ',') -ceq '239,187,191'
        if ($bom -ne ($name -match '\.ps(m)?1$')) {throw "TFI_7D_BOM $name"}
        if ($name -match '\.ps(m)?1$') {
            $errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$null,[ref]$errors)
            if ($errors.Count) {$errors | Out-Host;throw "TFI_7D_PARSER $name"}
        } elseif ($name -clike '*.js') {
            & node --check $path
            if ($LASTEXITCODE) {throw "TFI_7D_JS $name"}
        }
    }
    Write-Host "TFI_7D_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion) x64"
    $evidence=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07d-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($evidence)
    Write-Host "TFI_7D_EVIDENCE $evidence"
    $script:checks7d=0
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/DemandIntelligence.ps1')
    . (Join-Path $root 'src/IndependentSemanticQuality.ps1')
    . (Join-Path $root 'src/OperationalConfiguration.ps1')
    . (Join-Path $root 'src/OperationalRepository.ps1')
    . (Join-Path $root 'src/DemandReview.ps1')
    . (Join-Path $PSScriptRoot 'Test-TfiWave07CDemand.ps1')
    . (Join-Path $PSScriptRoot 'Test-TfiWave07DQuality.ps1')
    . (Join-Path $PSScriptRoot 'Test-TfiWave07DRecovery.ps1')
    . (Join-Path $PSScriptRoot 'Test-TfiWave07DGovernance.ps1')
    $profileFile=Join-Path $root 'config/demand.synthetic.v1.json'
    $profile=(Read-TfiDemandProfile $profileFile '').Profile
    $quality=if ($QualityArtifact -or $QualitySha256) {
        Read-7DJson (Get-7DArtifact $QualityArtifact $QualitySha256)
    } else {Get-7DReferenceCases $profile (Get-7DReferenceProjection $root)}
    Assert-7D ($quality.Canonical -eq 18 -and $quality.FalseMerges -eq 0 -and $quality.UndueCompletion -eq 0 -and
        $quality.Metrics.CriticalViolations -eq 0 -and $quality.Metrics.Samples -eq 18) 'equivalência com 7C e guardas da referência congelada'
    Write-7DJson $quality (Join-Path $evidence 'quality.json')
    if ($ReviewA) {Write-7DJson (Compare-7DHumanReviews $ReviewA $ReviewB $quality) (Join-Path $evidence 'review-agreement.json')}
    elseif ($ReviewB) {throw 'TFI_7D_SECOND_REVIEW_ONLY'}
    & node (Join-Path $root 'src/operational/build-editor.js') --verify
    if ($LASTEXITCODE) {throw 'TFI_7D_EDITOR_BUILD'}
    $blind=Join-Path $evidence 'revisao-cega.html'
    & node (Join-Path $PSScriptRoot 'Build-TfiWave07DBlindReview.js') $blind
    if ($LASTEXITCODE) {throw 'TFI_7D_BLIND_BUILD'}
    $names=@('baseline','engine','sqlite','acquisition','pages','recovery')
    $values=@{}
    if ($VerifiedArtifacts -or $ArtifactsSha256) {
        $manifest=Read-7DJson (Get-7DArtifact $VerifiedArtifacts $ArtifactsSha256)
        Assert-TfiSupervisorShape $manifest ($names+@('Schema'))
        if ($manifest.Schema -cne 'TFI.Wave07D.VerifiedArtifacts/1.0') {throw 'TFI_7D_MANIFEST'}
        foreach ($n in $names) {
            $src=Get-7DArtifact $manifest.$n.Path $manifest.$n.Sha256
            [IO.File]::Copy($src,(Join-Path $evidence ($n+'.json')),$false)
            if ($n -ceq 'pages') {$renderDir=[IO.Path]::GetDirectoryName($src)}
            Write-Host "TFI_7D_PRESERVED $n SHA256=$($manifest.$n.Sha256)"
        }
    } else {
        $archive=Join-Path $evidence 'baseline.zip'
        git archive --format=zip --output=$archive $base
        if ($LASTEXITCODE) {throw 'TFI_7D_BASELINE_ARCHIVE'}
        $baselineRoot=Join-Path $evidence 'baseline-source'
        Expand-Archive -LiteralPath $archive -DestinationPath $baselineRoot
        Invoke-7DNativeTool 'Measure-TfiWave07DEngine.ps1' @('-Root',$baselineRoot,'-Stage','Baseline','-Output',(Join-Path $evidence 'baseline.json'))
        Invoke-7DNativeTool 'Measure-TfiWave07DEngine.ps1' @('-Stage','Candidate','-Output',(Join-Path $evidence 'engine.json'))
        Invoke-7DNativeTool 'Measure-TfiWave07DSqlite.ps1' @('-Output',(Join-Path $evidence 'sqlite.json'))
        Invoke-7DNativeTool 'Measure-TfiWave07DAcquisition.ps1' @('-Output',(Join-Path $evidence 'acquisition.json'))
        Invoke-7DNativeTool 'Measure-TfiWave07DEngine.ps1' @('-Stage','Candidate','-PagesOnly','-PageDir',$evidence,'-Output',(Join-Path $evidence 'pages.json'))
        $renderDir=$evidence
        $recoveryResult=Invoke-7DRecovery $root $evidence
        Write-7DJson $recoveryResult (Join-Path $evidence 'recovery.json')
    }
    foreach ($n in $names) {$values[$n]=Read-7DJson (Join-Path $evidence ($n+'.json'))}
    $left=$values.baseline.Rows;$right=$values.engine.Rows
    Assert-7D ($left.Count -eq 4 -and $right.Count -eq 4 -and $left[0].ProjectionSha256 -ceq $right[0].ProjectionSha256 -and
        $left[1].ProjectionSha256 -ceq $right[1].ProjectionSha256 -and $right[-1].Rows -eq 25000 -and $right[-1].Entities -eq 12500) 'benchmarks pareados e mesmo modelo canônico em 1k e 5k'
    Assert-7D ($values.sqlite.Count -eq 4 -and $values.sqlite[-1].Measured.Population.Revisions -eq 25000 -and
        $values.sqlite[-1].ProductionReadRows -eq 6001) 'SQLite a 25k e teto operacional preservado'
    $acquisition=$values.acquisition
    Assert-7D ($acquisition[0].Requested -eq 1000 -and $acquisition[0].Revisions -eq 1000) 'aquisição isolada qualificada no primeiro perfil'
    foreach ($page in $values.pages.Rows) {
        $name='scale-'+$page.Rows+'.html'
        $source=Get-7DArtifact (Join-Path $renderDir $name) $page.PageSha256
        if ($renderDir -ine $evidence) {[IO.File]::Copy($source,(Join-Path $evidence $name),$false)}
    }
    Assert-7D ($values.pages.Rows.Count -eq 4 -and -not $values.pages.Rows[-1].HtmlPayload) 'páginas por volume e degradação explícita'
    $proof=$values.recovery
    Assert-TfiOperationalBinding $proof.Lab $proof.Configuration $proof.DatabaseId
    $after=Read-7DRecoveryState $proof.Lab $proof.DatabaseId
    Assert-7D ((Get-TfiOutlookHash $after.Canonical) -ceq $proof.CanonicalSha256) 'fronteiras e projeção pós-recuperação conferidas'
    $governance=if ($GovernanceArtifact -or $GovernanceSha256) {
        $prior=Read-7DJson (Get-7DArtifact $GovernanceArtifact $GovernanceSha256)
        $binding=Read-TfiOperationalBinding $proof.ControlLab
        $store=Open-TfiPersistence -Name $proof.ControlLab -ReadOnly -Multichannel -OutlookSemantic -Calendar -Ai -ExpectedDatabaseId $binding.DatabaseId
        try {
            $records=@(Read-TfiDemandReviewRecords $store)
            Assert-7D ($records.Count -eq $prior.SyntheticRecords -and $records[-1].Hash -ceq $prior.Head -and
                $records[-1].Record.Origin -ceq 'SyntheticTest' -and $prior.Human -ceq 'Pending') 'encadeamento sintético da governança preservado'
            $prior
        } finally {Close-TfiPersistence $store}
    } else {Invoke-7DReviewGovernance $proof $profile}
    Write-7DJson $governance (Join-Path $evidence 'decisions-synthetic.json')
    $report=Join-Path $evidence 'multichannel-7d.html'
    [IO.File]::Copy($proof.Report,$report,$false)
    Assert-7D ((Get-FileHash -LiteralPath $report).Hash -ceq $proof.ReportSha256) 'cópia do HTML governado verificada'
    $editor=Join-Path $evidence 'central-7d.html'
    [IO.File]::Copy((Join-Path $root 'src/operational/editor.html'),$editor,$false)
    & node (Join-Path $PSScriptRoot 'Test-TfiWave07DChrome.js') $report $editor $blind $evidence $evidence $Chrome
    if ($LASTEXITCODE) {throw 'TFI_7D_BROWSER'}
    $browser=Read-7DJson (Join-Path $evidence 'chrome.json')
    $native=& (Join-Path $root 'src/Invoke-TfiOperationalConfiguration.ps1') -Action InspectDemandProfile -DemandProfilePath (Join-Path $evidence 'tfi-demand-profile.json')
    Assert-7D ($native.Fingerprint -ceq $browser.fingerprint -and $native.WindowDays -eq 45 -and $native.FollowUpHours -eq 96) 'perfil físico exportado, fingerprint e validação nativa'
    Assert-7D ((git rev-parse HEAD) -ceq $ExpectedSha -and @(git status --porcelain -uall).Count -eq 0) 'checkout preservado'
    $qualified=$acquisition[-1].Requested -eq 25000 -and $acquisition[-1].State -ceq 'Complete'
    Write-7DJson ([pscustomobject]@{Sha=$ExpectedSha;Tree=$ExpectedTree;NativeChecks=$script:checks7d;BrowserChecks=$browser.checks
        AcquisitionQualification=if ($qualified) {'Complete'} else {'Bounded'}
        Human=if ($ReviewA) {'Provided'} else {'Pending'};ReportSha256=$proof.ReportSha256}) (Join-Path $evidence 'gate.json')
    Write-Host "TFI_7D_VERIFIED SHA=$ExpectedSha TREE=$ExpectedTree checks=$script:checks7d AcquisitionComplete=$qualified"
} finally {Pop-Location}
