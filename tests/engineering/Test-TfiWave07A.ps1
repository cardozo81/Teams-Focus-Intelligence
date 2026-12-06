#requires -Version 5.1
[CmdletBinding()]
param([string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess) {throw 'TFI_7A_PS51_X64'}
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$sha=(& git -C $root rev-parse HEAD)
if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_GIT'}
$tree=(& git -C $root rev-parse 'HEAD^{tree}')
if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_GIT_TREE'}
$before=@(& git -C $root status --porcelain)
if ($LASTEXITCODE -ne 0 -or $before.Count -ne 0) {throw 'TFI_7A_WORKSPACE_DIRTY'}
if (-not [IO.File]::Exists($Chrome)) {throw 'TFI_7A_CHROME_MISSING'}
$dir=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07a-'+[guid]::NewGuid().ToString('N'))
if ([IO.Directory]::Exists($dir)) {throw 'TFI_7A_EVIDENCE_EXISTS'}
$null=[IO.Directory]::CreateDirectory($dir)
Write-Host "TFI_7A_ENV SHA=$sha TREE=$tree PS=$($PSVersionTable.PSVersion) OS=$([Environment]::OSVersion.Version) x64"
Write-Host "TFI_7A_EVIDENCE $dir"
$cli=Join-Path $root 'src/Invoke-TfiOperationalConfiguration.ps1'
& node (Join-Path $root 'src/operational/build-editor.js') --verify
if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_BUILD'}
& node (Join-Path $PSScriptRoot 'Test-TfiWave07AEditor.js') $dir
if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_JS'}
& node (Join-Path $PSScriptRoot 'Test-TfiWave07AChrome.js') (Join-Path $root 'src/operational/editor.html') $Chrome $dir
if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_CHROME'}
$checks=0
foreach ($name in @('bundle10.json','bundle11.json','chrome-bundle10.json','chrome-bundle11.json')) {
    $file=Join-Path $dir $name
    $plan=& $cli -Action Inspect -Path $file
    $hash=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    $expected=if ($name.EndsWith('11.json')) {'TFI.Operational.Plan/1.1'} else {'TFI.Operational.Plan/1.0'}
    if ($plan.Fingerprint -cne $hash -or $plan.Schema -cne $expected -or $plan.State -cne 'ValidatedSyntheticConfiguration' -or $plan.RealSources -cne 'Prohibited' -or $plan.Sound -cne 'Disabled' -or @($plan.Channels).Count -ne 4) {throw "TFI_7A_INSPECT $name"}
    if ($name -ceq 'chrome-bundle11.json' -and (-not $plan.AiEnabled -or $plan.Preferences.GroupCount -ne 1)) {throw 'TFI_7A_CHROME_ROUNDTRIP'}
    $planPath=Join-Path $dir ($name+'.plan.json')
    [IO.File]::WriteAllText($planPath,(ConvertTo-Json -InputObject $plan -Depth 20),[Text.UTF8Encoding]::new($false,$true))
    Write-Host "TFI_7A_INSPECT_OK $name $hash"
    $checks++
}
$after=@(& git -C $root status --porcelain)
if ($LASTEXITCODE -ne 0 -or $after.Count -ne 0 -or (& git -C $root rev-parse HEAD) -cne $sha) {throw 'TFI_7A_WORKSPACE_CHANGED'}
Write-Host "TFI_7A_NATIVE_OK checks=$checks"
Write-Host 'TFI_7A_GATE_OK'
