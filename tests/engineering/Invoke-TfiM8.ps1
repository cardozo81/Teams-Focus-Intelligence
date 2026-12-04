#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedTree,
    [ValidateSet('Monitor','Integration','Refresh','Personalization','Telemetry','Visual','ObsCost')][string[]]$Stages=@('Monitor','Integration','Refresh','Personalization'),
    [ValidatePattern('\Am8-[A-Za-z0-9][A-Za-z0-9_-]{0,59}\z')][string]$VisualLab)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
function Git([string[]]$Arguments) {
    $items=@(& git.exe -C $root @Arguments)
    if ($LASTEXITCODE -ne 0) { throw ('TFI_M8_GIT_'+$Arguments[0]) }
    $items
}
function Assert-Workspace {
    if ((Git @('symbolic-ref','--short','HEAD')) -cne 'main' -or
        (Git @('rev-parse','HEAD')) -cne $ExpectedCommit -or (Git @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        (Git @('remote','get-url','origin')) -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git' -or
        @(Git @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0) { throw 'TFI_M8_WORKSPACE' }
}
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or
    -not [Environment]::Is64BitProcess -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or
    $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage' -or (Get-ExecutionPolicy) -ne 'RemoteSigned' -or
    [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).DriveType -ne 'Fixed') { throw 'TFI_M8_ENVIRONMENT' }
Assert-Workspace
$null=Git @('merge-base','--is-ancestor','67728d5e2d87fcbca9bf3d5744016b8231e30cec',$ExpectedCommit)
$deps=@('Start-TFI.ps1','src','config','contracts','synthetic-data','tests/fixtures','tests/engineering/Invoke-TfiM8.ps1',
    'tests/engineering/Test-TfiM8Monitor.ps1','tests/engineering/Test-TfiM8Integration.ps1',
    'tests/engineering/Test-TfiM8Refresh.ps1','tests/engineering/Test-TfiC1Browser.js','tests/engineering/Test-TfiM8Personalization.ps1',
    'tests/engineering/Test-TfiM8Telemetry.ps1','tests/engineering/Test-TfiReportPeriod.js',
    'tests/engineering/Test-TfiM8Visual.ps1','tests/engineering/Test-TfiM8ObsCost.ps1','docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html')
$files=@(Git (@('ls-tree','-r',$ExpectedTree,'--')+$deps))
foreach ($entry in $files) {
    if ($entry -cnotmatch '^100(?:644|755) blob ([0-9a-f]{40})\t(.+)$') { throw 'TFI_M8_TREE_ENTRY' }
    $blob=$Matches[1]; $relative=$Matches[2]
    $path=Join-Path $root $relative
    $item=Get-Item -LiteralPath $path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_M8_PATH' }
    for ($dir=$item.Directory;$null -ne $dir;$dir=$dir.Parent) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_M8_PATH' }
    }
    if ((Git @('hash-object','--no-filters','--',$path)) -cne $blob) { throw ('TFI_M8_BYTES '+$relative) }
    $text=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($path))
    $isPs=$relative -match '\.(ps1|psm1|psd1)$'
    if ($isPs -ne $text.StartsWith([string][char]0xfeff,[StringComparison]::Ordinal)) { throw ('TFI_M8_BOM '+$relative) }
    if ($isPs) {
        $tokens=$null; $errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { throw ('TFI_M8_PARSER '+$relative) }
    }
}
$release=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release).Release
Write-Host ("GATE M8 Windows {0}; PS {1}; x64; .NET {2}; SHA {3}; árvore {4}; arquivos {5}" -f [Environment]::OSVersion.Version,$PSVersionTable.PSVersion,$release,$ExpectedCommit,$ExpectedTree,$files.Count)
$exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
foreach ($stage in $Stages) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    Write-Host "INÍCIO $stage"
    $entry=Join-Path $PSScriptRoot ("Test-TfiM8"+$stage+".ps1")
    if ($stage -cin @('Visual','ObsCost')) {
        if (-not $VisualLab) { throw 'TFI_M8_READONLY_LAB_REQUIRED' }
        & $exe -NoProfile -NonInteractive -File $entry -Lab $VisualLab
    } else { & $exe -NoProfile -NonInteractive -File $entry }
    if ($LASTEXITCODE -ne 0) { throw "TFI_M8_GATE $stage exit=$LASTEXITCODE" }
    Assert-Workspace
    Write-Host "FIM $stage exit=0 duração_ms=$($clock.ElapsedMilliseconds) workspace=preservado"
}
Write-Host 'TFI_M8_GATES_OK'
