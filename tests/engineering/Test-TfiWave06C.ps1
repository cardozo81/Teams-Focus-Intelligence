#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$ExistingLab,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe')
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Resolve-Path (Join-Path $PSScriptRoot '../..')
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) { throw 'TFI_6C_POWERSHELL_DESKTOP' }
    $base='c8a1d9440d2760c2abcee06436d15fd01f27f754'
    $sha=git rev-parse HEAD;$tree=git rev-parse 'HEAD^{tree}'
    if ($sha -cne $ExpectedSha -or $tree -cne $ExpectedTree -or (git rev-parse 'HEAD^') -cne '410d5587ebbb2d3c4c21328b72df1757503741e5' -or (git rev-parse 'HEAD^^') -cne '1eb084101a9fea79eed234fde7c5180cffa5390f' -or (git rev-parse 'HEAD^^^') -cne $base -or (git branch --show-current) -cne 'main' -or @(git status --porcelain -uall).Count) { throw 'TFI_6C_IDENTIDADE' }
    $allowed=@('src/OutlookActionProjection.sql','src/OutlookSemanticPersistent.ps1','src/OutlookActionReporting.ps1','src/MultichannelReporting.ps1','src/modules/TFI.Reporting/assets/multichannel.js','tests/engineering/Test-TfiOutlookAction.py','tests/engineering/Test-TfiOutlookAction.js','tests/engineering/Test-TfiWave06CChrome.js','tests/engineering/Test-TfiWave06C.ps1','src/CalendarNoticeProjection.sql','src/CalendarInsights.ps1','src/CalendarReporting.ps1','src/modules/TFI.Reporting/assets/views.js','tests/engineering/Test-TfiCalendarNotice.py','tests/engineering/Test-TfiGroupCadence.js','src/OperationalConfiguration.ps1','src/Invoke-TfiOperationalConfiguration.ps1','src/Start-TfiMultichannelMonitor.ps1','src/operational/editor-model.js','src/operational/editor-ui.js','src/operational/editor.css','src/operational/editor.template.html','src/operational/build-editor.js','src/operational/editor.html','tests/engineering/Test-TfiOperationalEditor.js','tests/engineering/Test-TfiOperationalConfiguration.ps1')
    $delta=@(git diff $base --name-only -- src tests)
    if (Compare-Object ($allowed|Sort-Object) ($delta|Sort-Object)) { throw 'TFI_6C_DELTA' }
    foreach ($file in @($delta|Where-Object {$_ -match '\.ps(m)?1$'})) {
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file),[ref]$tokens,[ref]$errors)
        if ($errors.Count) {throw ($errors|Out-String)}
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $file))
        if ($bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) {throw "TFI_6C_BOM $file"}
    }
    Write-Host "TFI_6C_ENV PS=$($PSVersionTable.PSVersion) Windows=$([Environment]::OSVersion.Version) Node=$(node --version) Chrome=$((Get-Item -LiteralPath $Chrome).VersionInfo.ProductVersion) SHA=$sha TREE=$tree"
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    $script:checks6c=0
    function Assert-6C($condition,[string]$criterion) {
        if (-not $condition) {throw "TFI_6C_FAIL $criterion"}
        $script:checks6c++
    }
    $cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
    $cfg.Ai.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.Outlook.Enabled=$true
    $s=ConvertTo-TfiMultichannelSettings $cfg
    $store=Open-TfiPersistence -Name $ExistingLab -Multichannel -OutlookSemantic -Calendar -Ai -ReadOnly
    try {
        $reports=Join-Path $store.Directory 'reports'
        $prior=@{}
        foreach ($name in @('multichannel.html','multichannel-ux.html','multichannel-6b.html','multichannel-6b-complete.html','multichannel-6b-fallback.html','multichannel-6b-empty.html','multichannel-6b-teams.html')) {
            $path=Join-Path $reports $name
            if ([IO.File]::Exists($path)) {$prior[$path]=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash}
        }
        $team=Get-TfiSyntheticInsights $store $s.TeamsSettings.Sources[0].InstanceId
        $out=Get-TfiOutlookInsights ([pscustomobject]@{Store=$store;Instance=$s.Outlook.InstanceId;Variant='2.0'})
        $cal=Get-TfiCalendarInsights $store $s.Calendar
        $ai=Get-TfiAiInsights $store $s.Ai 'Simulated';$ai.Quality=@(Measure-TfiAiQuality $s.Ai)
        Assert-6C ($team.Summary.Observations -eq 8 -and $out.Summary.CurrentMessages -eq 43) 'base anterior preservada'
        Assert-6C ($out.Action.Schema -ceq 'TFI.Communication.Action/1.0' -and $out.Action.State -ceq 'Available' -and $out.Action.Coverage -ceq 'Unknown') 'projecao de acao disponivel, cobertura conservadora'
        $rows=@($out.Action.Rows)
        Assert-6C ($rows.Count -gt 0) 'linhas materializadas'
        foreach ($row in $rows) {
            Assert-6C (-not @($row.PSObject.Properties.Name|Where-Object {$_ -in @('message','instance','response_parent','response_parent_revision','body','subject','sender')} ).Count) 'sem identidade ou texto privado'
        }
        $current=($rows|Where-Object basis -CEQ 'Current'|Measure-Object value -Sum).Sum
        $history=($rows|Where-Object basis -CEQ 'History'|Measure-Object value -Sum).Sum
        Assert-6C ($current -eq 43 -and $history -eq 52) 'estoque e historico reconciliados'
        Assert-6C ($cal.NoticeEvidence.Schema -ceq 'TFI.Calendar.NoticeEvidence/1.0' -and $cal.NoticeEvidence.State -ceq 'Available') 'projecao de notificacoes disponivel'
        $notices=($cal.NoticeEvidence.Rows|Measure-Object Notices -Sum).Sum
        $candidates=($cal.NoticeEvidence.Rows|Measure-Object Candidates -Sum).Sum
        Assert-6C ($notices -eq $cal.Summary.Notices -and $notices -eq 9 -and $candidates -eq 9 -and $candidates -eq ($cal.Relations|Measure-Object Value -Sum).Sum) 'notificacoes e candidatos reconciliados sem duplicacao'
        Assert-6C (($cal.NoticeEvidence.Rows|Where-Object RelationState -CEQ 'StableObserved'|Measure-Object Notices -Sum).Sum -eq 4) 'evidencias historicas estaveis preservadas'
        Assert-6C (($cal.NoticeEvidence.Rows|Where-Object RelationState -CEQ 'MultipleCandidates'|Measure-Object Notices -Sum).Sum -eq 1) 'multiplicidade de candidatos nao duplica notificacao'
        Assert-6C ($cal.Summary.GrossMinutes -eq 840 -and $cal.Summary.OccupiedMinutes -eq 810 -and $cal.Summary.ConflictMinutes -eq 30) 'ocupacao anterior preservada'
        $file='multichannel-6cd-'+[Guid]::NewGuid().ToString('N').Substring(0,12)+'.html'
        $report=Write-TfiMultichannelReport $store $ExistingLab $team $out 'Completed' 'Completed' 'Concurrent' $cal $ai -ReportFile $file
        foreach ($path in $prior.Keys) {
            Assert-6C ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ceq $prior[$path]) 'HTML anterior preservado'
        }
    } finally {Close-TfiPersistence $store}
    & node (Join-Path $PSScriptRoot 'Test-TfiOutlookAction.js')
    if ($LASTEXITCODE -ne 0) {throw 'TFI_6C_JS'}
    & node (Join-Path $PSScriptRoot 'Test-TfiGroupCadence.js')
    if ($LASTEXITCODE -ne 0) {throw 'TFI_6C_CADENCE_JS'}
    & node (Join-Path $PSScriptRoot 'Test-TfiOperationalEditor.js')
    if ($LASTEXITCODE -ne 0) {throw 'TFI_6E_EDITOR_JS'}
    & node (Join-Path $root 'src/operational/build-editor.js') --verify
    if ($LASTEXITCODE -ne 0) {throw 'TFI_6E_BUILD'}
    & (Join-Path $PSScriptRoot 'Test-TfiOperationalConfiguration.ps1')
    & node (Join-Path $PSScriptRoot 'Test-TfiWave06CChrome.js') $report $Chrome (Join-Path $root 'src/operational/editor.html')
    if ($LASTEXITCODE -ne 0) {throw 'TFI_6C_CHROME'}
    if (@(git status --porcelain -uall).Count) {throw 'TFI_6C_WORKTREE'}
    $hash=(Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash
    Write-Host "TFI_6C_OK PS_CHECKS=$script:checks6c SHA=$sha TREE=$tree SHA256=$hash"
    Write-Host "RELATORIO_ACEITE $report"
} finally {Pop-Location}
