#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedTree,
    [ValidateSet('M6','M7A','M7B','Fix')][string[]]$Stages=@('M6','M7A','M7B'),[ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run=[guid]::NewGuid().ToString('N').Substring(0,16),
    [switch]$IndexCandidate
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$progressPreference='SilentlyContinue'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$base='cb5f9e6897c6023c631ba8606098daa77a185348'
function Git([string[]]$Arguments) {
    $items=@(& git.exe -C $root @Arguments)
    if ($LASTEXITCODE -ne 0) { throw ('TFI_GATE_GIT_'+$Arguments[0]) }
    $items
}
function Assert-Workspace {
    if ((Git @('symbolic-ref','--short','HEAD')) -cne 'main' -or
        (Git @('rev-parse','HEAD')) -cne $ExpectedCommit -or
        (Git @('remote','get-url','origin')) -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git') { throw 'TFI_GATE_WORKSPACE' }
    if ($IndexCandidate) {
        if ($ExpectedCommit -cnotin @($base,'a09dacaf69eaf359df6f85e828b841c10d6f1de3') -or (Git @('write-tree')) -cne $ExpectedTree -or
            @(Git @('diff','--name-only')).Count -ne 0 -or @(Git @('ls-files','--others','--exclude-standard')).Count -ne 0) { throw 'TFI_GATE_INDEX' }
    } elseif ((Git @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        @(Git @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0) { throw 'TFI_GATE_WORKSPACE' }
}
function Assert-Physical([string]$Relative,[string]$Blob) {
    $path=Join-Path $root $Relative
    $item=Get-Item -LiteralPath $path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_GATE_PATH' }
    for ($dir=$item.Directory;$null -ne $dir;$dir=$dir.Parent) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_GATE_PATH' }
    }
    if ((Git @('hash-object','--no-filters','--',$path)) -cne $Blob) { throw ('TFI_GATE_BYTES '+$Relative) }
    $bytes=[IO.File]::ReadAllBytes($path)
    $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    $isPowerShell=$Relative -match '\.(ps1|psm1|psd1)$'
    if ($isPowerShell -ne $text.StartsWith([string][char]0xfeff,[StringComparison]::Ordinal)) { throw ('TFI_GATE_BOM '+$Relative) }
    if ($isPowerShell) {
        $tokens=$null; $errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { throw ('TFI_GATE_PARSER '+$Relative) }
    }
}
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
    $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
    $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or
    $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage' -or (Get-ExecutionPolicy) -ne 'RemoteSigned' -or
    [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).DriveType -ne 'Fixed') { throw 'TFI_GATE_ENVIRONMENT' }
Assert-Workspace
$null=Git @('merge-base','--is-ancestor',$base,$ExpectedCommit)
$dependencies=@('src','config','contracts','synthetic-data','tests/fixtures',
    'tests/engineering/Invoke-TfiC1.ps1','tests/engineering/Test-TfiC1Insights.ps1','tests/engineering/Test-TfiC1Reporting.ps1',
    'tests/engineering/Test-TfiC1Browser.js','docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html')
$files=Git (@('ls-tree','-r',$ExpectedTree,'--')+$dependencies)
foreach ($entry in $files) {
    if ($entry -cnotmatch '^100(?:644|755) blob ([0-9a-f]{40})\t(.+)$') { throw 'TFI_GATE_TREE_ENTRY' }
    Assert-Physical $Matches[2] $Matches[1]
}
$release=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release).Release
Write-Host ("GATE 0 Windows {0}; PowerShell {1}; x64; .NET {2}; RemoteSigned; base {3}; árvore {4}; arquivos {5}" -f
    [Environment]::OSVersion.Version,$PSVersionTable.PSVersion,$release,$ExpectedCommit,$ExpectedTree,$files.Count)
$exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
$baseline=Join-Path $root 'docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html'
if ((Get-Item -LiteralPath $baseline).Length -ne 268305 -or
    (Get-FileHash -LiteralPath $baseline -Algorithm SHA256).Hash -ine 'af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938') { throw 'TFI_C1_BASELINE' }
foreach ($stage in $Stages) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    Write-Host "INÍCIO $stage laboratório=$Run"
    if ($stage -ceq 'M6') {
        & $exe -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'Test-TfiC1Insights.ps1') -Run $Run
    } else {
        & $exe -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'Test-TfiC1Reporting.ps1') -Run $Run -Stage $stage
    }
    if ($LASTEXITCODE -ne 0) { throw "TFI_C1_GATE $stage exit=$LASTEXITCODE" }
    Assert-Workspace
    Write-Host "FIM $stage exit=0 duração_ms=$($timer.ElapsedMilliseconds) workspace=preservado"
}
