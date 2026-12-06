#requires -Version 5.1
[CmdletBinding()]
param([string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'),[string]$ResidualFrom)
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
if ($ResidualFrom) {
    # Preserva o gate Node e build aprovados pelo responsável no SHA de referência.
    $validated='4221efc22503f3e20e0e2e79adc60137378a9609'
    $validatedTree='04906c2b1434273285b34dcc6ec1de43d461a22e'
    $refTree=(& git -C $root rev-parse "$validated^{tree}")
    if ($LASTEXITCODE -ne 0 -or $refTree -cne $validatedTree) {throw 'TFI_7A_RESIDUAL_BASE'}
    # Toda a superfície de execução anterior deve ser idêntica, exceto os dois executores de gate.
    $changed=@(& git -C $root diff --name-only $validated HEAD)
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_RESIDUAL_DIFF'}
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/engineering/TFI-WAVE-07A-CENTRAL.md','docs/project/PROJECT-STATUS.md','docs/project/ROADMAP.md','tests/engineering/Test-TfiWave07A.ps1','tests/engineering/Test-TfiWave07AChrome.js')
    if (@($changed | Where-Object {$_ -cnotin $allowed}).Count -ne 0) {throw 'TFI_7A_RESIDUAL_EXECUTABLE_CHANGED'}
    $tempRoot=(Get-Item -LiteralPath ([IO.Path]::GetTempPath()) -ErrorAction Stop).FullName.TrimEnd('\')
    $prior=Get-Item -LiteralPath $ResidualFrom -ErrorAction Stop
    if (-not $prior.PSIsContainer -or ($prior.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $prior.Parent.FullName.TrimEnd('\') -ine $tempRoot -or $prior.Name -cnotmatch '^tfi-wave07a-[a-f0-9]{32}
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
) {throw 'TFI_7A_RESIDUAL_PATH'}
    $pins=@{
        'bundle10.json'='0d9b62b45b7c99564248c196720b7470467e60ba96d6a4b9b71a7370ceb8e196'
        'bundle11.json'='39745f289a54da4dc1e3b66e746377edbe0f19ec3d367b604feb0eb4fa963764'
    }
    foreach ($name in @('bundle10.json','bundle11.json')) {
        $file=Get-Item -LiteralPath (Join-Path $prior.FullName $name) -ErrorAction Stop
        if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -lt 2 -or $file.Length -gt 262144) {throw "TFI_7A_RESIDUAL_FILE $name"}
        $bytes=[IO.File]::ReadAllBytes($file.FullName)
        $hasher=[Security.Cryptography.SHA256]::Create()
        try {$hash=([BitConverter]::ToString($hasher.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()} finally {$hasher.Dispose()}
        if ($hash -cne $pins[$name]) {throw "TFI_7A_RESIDUAL_HASH $name"}
        $target=Join-Path $dir $name
        $stream=[IO.File]::Open($target,'CreateNew','Write','None')
        try {$stream.Write($bytes,0,$bytes.Length)} finally {$stream.Dispose()}
        Write-Host "TFI_7A_RESIDUAL_ARTIFACT_OK $name $hash"
    }
    Write-Host "TFI_7A_RESIDUAL_PRESERVED SHA=$validated BUILD=OK JS=85"
} else {
    & node (Join-Path $root 'src/operational/build-editor.js') --verify
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_BUILD'}
    & node (Join-Path $PSScriptRoot 'Test-TfiWave07AEditor.js') $dir
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7A_JS'}
}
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
