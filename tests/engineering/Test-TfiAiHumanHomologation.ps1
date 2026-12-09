#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [switch]$OpenUi
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_HUMAN_GATE_DESKTOP_X64'}
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_HUMAN_GATE_NON_ELEVATED'}
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$git=(Get-Command git.exe -CommandType Application -ErrorAction Stop).Source
function Read-Git([string[]]$Arguments) {
    $value=& $git -C $root @Arguments
    if ($LASTEXITCODE -ne 0) {throw 'TFI_HUMAN_GATE_GIT'}
    return $value
}
function Assert-Identity {
    if ((Read-Git @('rev-parse','HEAD')) -cne $ExpectedSha -or
        (Read-Git @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        @(Read-Git @('status','--porcelain','--untracked-files=all')).Count -ne 0) {throw 'TFI_HUMAN_GATE_IDENTITY'}
}
Assert-Identity
$evidence=Join-Path ([IO.Path]::GetTempPath()) ('tfi-ai-homologation-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($evidence)
$utf8=[Text.UTF8Encoding]::new($false,$true)
$exe=Join-Path $PSHOME 'powershell.exe'
$steps=[Collections.Generic.List[object]]::new()
$demo=$null;$outcome='Failed';$stage='Identity'
Write-Host ('TFI_HUMAN_GATE SHA='+$ExpectedSha+' TREE='+$ExpectedTree+' PS='+$PSVersionTable.PSVersion+' OS='+[Environment]::OSVersion.Version)
Write-Host ('TFI_HUMAN_EVIDENCE '+$evidence)
function Quote-Arg([string]$Value) {
    if ($Value.Contains('"') -or $Value -match '[\r\n]' -or $Value.EndsWith('\')) {throw 'TFI_HUMAN_GATE_ARGUMENT'}
    '"'+$Value+'"'
}
function Invoke-Focal([string]$Name,[string]$Program,[string[]]$Arguments,[string]$Marker) {
    $stdout=Join-Path $evidence ($Name+'.stdout.txt');$stderr=Join-Path $evidence ($Name+'.stderr.txt')
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $argLine=(@($Arguments | ForEach-Object {if ($_ -cmatch '\A-{1,2}[A-Za-z][A-Za-z0-9-]*\z') {$_} else {Quote-Arg $_}}) -join ' ')
    $proc=Start-Process -FilePath $Program -ArgumentList $argLine -WorkingDirectory $root -RedirectStandardOutput $stdout -RedirectStandardError $stderr -PassThru -Wait -NoNewWindow
    try {$code=$proc.ExitCode} finally {$proc.Dispose()}
    $clock.Stop()
    $lines=@(Get-Content -LiteralPath $stdout)
    $matches=@($lines | Where-Object {$_.StartsWith($Marker,[StringComparison]::Ordinal)})
    $passed=$code -eq 0 -and $matches.Count -eq 1
    $steps.Add([pscustomobject]@{Name=$Name;ExitCode=$code;MarkerPresent=($matches.Count -eq 1);Passed=$passed;ElapsedMs=$clock.ElapsedMilliseconds})
    Write-Host ('TFI_HUMAN_STEP '+$Name+' exit='+$code+' marker='+($matches.Count -eq 1))
    if (-not $passed) {throw ('TFI_HUMAN_GATE_STEP '+$Name)}
    foreach ($line in $matches) {Write-Host $line}
    return ,$lines
}
try {
    # Node is optional: there is already V8 evidence for these three suites. No installation.
    $node=Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue
    if ($null -ne $node) {
        $stage='EditorBuild'
        $null=Invoke-Focal $stage $node.Source @('src/operational/build-editor.js','--verify') 'TFI_6E_BUILD_OK'
        $stage='InternationalEditor'
        $null=Invoke-Focal $stage $node.Source @('tests/engineering/Test-TfiAiInternationalEditor.js') 'TFI_AI_INTERNATIONAL_EDITOR_OK'
        $stage='ProbeEditor'
        $null=Invoke-Focal $stage $node.Source @('tests/engineering/Test-TfiAiProbeEditor.js') 'TFI_AI_PROBE_EDITOR_OK'
        $stage='EvaluationEditor'
        $null=Invoke-Focal $stage $node.Source @('tests/engineering/Test-TfiAiExternalEvaluationEditor.js') 'TFI_AI_EXTERNAL_EVAL_EDITOR_OK'
    } else {
        $steps.Add([pscustomobject]@{Name='Node';Passed=$null;State='NotInstalled';Reason='V8 evidence exists; native gate still required'})
        Write-Host 'TFI_HUMAN_STEP Node skipped=not-installed'
    }
    $stage='InternationalNative'
    $null=Invoke-Focal $stage $exe @('-NoProfile','-NonInteractive','-File',(Join-Path $PSScriptRoot 'Test-TfiAiInternationalProviders.ps1')) 'TFI_AI_INTERNATIONAL_GATE_OK'
    $stage='IntegratedNative'
    $lines=Invoke-Focal $stage $exe @('-NoProfile','-NonInteractive','-File',(Join-Path $PSScriptRoot 'Test-TfiAiExternalEvaluation.ps1'),'-Integrated') 'TFI_AI_EXTERNAL_GATE_OK'
    $stage='DemoEvidence'
    $record=@($lines | Where-Object {$_.StartsWith('TFI_AI_HUMAN_DEMO ',[StringComparison]::Ordinal)})
    if ($record.Count -ne 1) {throw 'TFI_HUMAN_GATE_DEMO'}
    $demo=ConvertFrom-Json -InputObject ($record[0].Substring('TFI_AI_HUMAN_DEMO '.Length))
    if ($demo.Lab -cnotmatch '\Awave05-ai-[a-f0-9]{32}\z' -or $demo.DatabaseId -cnotmatch '\A[a-f0-9]{32}\z' -or $demo.Rows -lt 1) {throw 'TFI_HUMAN_GATE_DEMO'}
    $reportDir=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('TFI-PERSIST-02\'+$demo.Lab+'\reports')
    $report=Join-Path $reportDir 'multichannel.html'
    if ($demo.ReportPath -ine $report -or -not [IO.File]::Exists($report)) {throw 'TFI_HUMAN_GATE_REPORT'}
    foreach ($pair in @(@('editor.html','configuration.html'),@('acquisition.html','acquisition.html'))) {
        $source=Join-Path $root ('src\operational\'+$pair[0]);$target=Join-Path $reportDir $pair[1]
        if (-not [IO.File]::Exists($target) -or (Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $target).Hash) {throw 'TFI_HUMAN_GATE_ASSET'}
    }
    $stage='FinalIdentity';Assert-Identity
    $outcome='PassedOfflineGate'
    Write-Host ('TFI_HUMAN_REPORT '+$report)
    Write-Host ('TFI_HUMAN_BUNDLE '+$demo.BundlePath)
    Write-Host ('TFI_HUMAN_EVALUATION '+$demo.EvaluationPath)
    Write-Host 'TFI_AI_HUMAN_GATE_OK scope=offline-synthetic api=not-tested ux=manual-pending'
} catch {
    Write-Host ('TFI_AI_HUMAN_GATE_FAILED stage='+$stage)
    throw
} finally {
    $summary=[pscustomobject]@{Schema='TFI.Ai.HumanGate/1.0';Sha=$ExpectedSha;Tree=$ExpectedTree;PowerShell=[string]$PSVersionTable.PSVersion;OS=[string][Environment]::OSVersion.Version
        Outcome=$outcome;Stage=$stage;NetworkAuthorization=$false;CommercialApi='NotTested';HumanUi='Pending';Steps=@($steps.ToArray());Demo=$demo}
    [IO.File]::WriteAllText((Join-Path $evidence 'summary.json'),(ConvertTo-Json -InputObject $summary -Depth 10),$utf8)
    Write-Host ('TFI_HUMAN_SUMMARY '+(Join-Path $evidence 'summary.json'))
}
if ($OpenUi -and $outcome -ceq 'PassedOfflineGate') {
    Start-Process -FilePath $report
    Start-Process -FilePath $exe -ArgumentList ('-NoProfile -STA -File '+(Quote-Arg (Join-Path $root 'src\Start-TfiControlCenter.ps1')))
}
