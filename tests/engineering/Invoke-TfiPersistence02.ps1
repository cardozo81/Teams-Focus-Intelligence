#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedTree,
    [ValidateSet('Schema','Vertical','Complement','Recovery','Capacity','Interop','Benchmark','Affected')][string[]]$Stages=@('Schema','Vertical','Complement','Recovery','Capacity','Interop','Benchmark','Affected'),
    [switch]$IndexCandidate
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$progressPreference='SilentlyContinue'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$base='a59e5ec1fbd098507775f11b0970a1204dcb39fb'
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
        if ($ExpectedCommit -cnotin @($base,'91deae29eacc6a52bf9cb4525f97c6a555c39a6d') -or (Git @('write-tree')) -cne $ExpectedTree -or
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
$dependencies=@('src','config','contracts','synthetic-data','tests/fixtures','tests/unit/Test-TfiConsolidation.ps1',
    'tests/unit/Test-TfiConsolidationIncremental.ps1','tests/synthetic/Test-TfiSynthetic.ps1',
    'tests/engineering/Perf02.Corpus.ps1','tests/engineering/Persist02.Benchmark.ps1','tests/engineering/Test-TfiPersistence02.ps1','tests/engineering/Invoke-TfiPersistence02.ps1')
$files=Git (@('ls-tree','-r',$ExpectedTree,'--')+$dependencies)
foreach ($entry in $files) {
    if ($entry -cnotmatch '^100(?:644|755) blob ([0-9a-f]{40})\t(.+)$') { throw 'TFI_GATE_TREE_ENTRY' }
    Assert-Physical $Matches[2] $Matches[1]
}
$release=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release).Release
Write-Host ("GATE 0 Windows {0}; PowerShell {1}; x64; .NET {2}; RemoteSigned; base {3}; árvore {4}; arquivos {5}" -f
    [Environment]::OSVersion.Version,$PSVersionTable.PSVersion,$release,$ExpectedCommit,$ExpectedTree,$files.Count)
$exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
$worker=Join-Path $PSScriptRoot 'Test-TfiPersistence02.ps1'
$run=[guid]::NewGuid().ToString('N').Substring(0,16)
foreach ($stage in $Stages) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    Write-Host ("INÍCIO {0} laboratório={1}" -f $stage,$run)
    if ($stage -ceq 'Affected') {
        foreach ($path in @('tests/synthetic/Test-TfiSynthetic.ps1','tests/unit/Test-TfiConsolidation.ps1','tests/unit/Test-TfiConsolidationIncremental.ps1')) {
            & $exe -NoProfile -NonInteractive -File (Join-Path $root $path)
            if ($LASTEXITCODE -ne 0) { throw ('TFI_GATE_AFFECTED '+$path) }
        }
    } elseif ($stage -ceq 'Interop') {
        foreach ($step in @('NativeWrite','EmbeddedWrite','NativeRead')) {
            $provider=if ($step -ceq 'EmbeddedWrite') {'Embedded'} else {'WindowsNative'}
            & $exe -NoProfile -NonInteractive -File $worker -Stage Interop -Run $run -Step $step -Provider $provider
            if ($LASTEXITCODE -ne 0) { throw ('TFI_GATE_INTEROP '+$step) }
        }
    } else {
        & $exe -NoProfile -NonInteractive -File $worker -Stage $stage -Run $run
        if ($LASTEXITCODE -ne 0) { throw ('TFI_GATE_FAIL '+$stage) }
    }
    Assert-Workspace
    Write-Host ("FIM {0} exit=0 duração_ms={1} workspace=preservado" -f $stage,$timer.ElapsedMilliseconds)
}
