#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
      [string]$LabEmlPath='',[switch]$AuthorizedFictionalLab,
      [string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
function Assert-AltIdentity {
    if ((git rev-parse HEAD) -cne $ExpectedSha -or $LASTEXITCODE -ne 0 -or
        (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or $LASTEXITCODE -ne 0 -or
        @(git status --porcelain -uall).Count -ne 0 -or $LASTEXITCODE -ne 0) {throw 'TFI_ALT04_IDENTITY'}
}
function Invoke-NodeGate([string]$File,[string[]]$Arguments=@()) {
    & node $File @Arguments
    if ($LASTEXITCODE -ne 0) {throw "TFI_ALT04_NODE $File"}
}
Push-Location $root
try {
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_ALT04_ENV'}
    Assert-AltIdentity
    if (-not [IO.File]::Exists($Chrome)) {throw 'TFI_ALT04_CHROME_MISSING'}
    if ($LabEmlPath.Length -and -not $AuthorizedFictionalLab) {throw 'TFI_ALT04_AUTHORIZATION'}
    Write-Host "TFI_ALT04_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion)"
    $base='3666a31b22471b76c7ddebb6012c24442de532ed'
    $delta=@(git diff --name-only $base HEAD)
    if ($LASTEXITCODE -ne 0) {throw 'TFI_ALT04_DIFF'}
    foreach ($rel in @($delta | Where-Object {$_ -match '\.ps[md]?1$'})) {
        $file=Join-Path $root $rel;$bytes=[IO.File]::ReadAllBytes($file)
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) {throw "TFI_ALT04_BOM $rel"}
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
        if (@($errors).Count) {throw "TFI_ALT04_PARSER $rel"}
    }
    Write-Host 'TFI_ALT04_PARSER_OK'
    Invoke-NodeGate 'src/operational/build-editor.js' @('--verify')
    Invoke-NodeGate 'src/operational/build-acquisition.js' @('--verify')
    Invoke-NodeGate 'tests/engineering/Test-TfiAcquisitionEditor.js'
    Invoke-NodeGate 'tests/engineering/Test-TfiOutlookExportLab.js'
    & (Join-Path $root 'tests/engineering/Test-TfiAcquisitionInspect.ps1')
    & (Join-Path $root 'tests/engineering/Test-TfiOutlookClient.ps1')
    $config=Join-Path $root 'config/acquisition.example.json';$policy=Join-Path $root 'config/outlook-client.example.json'
    $inspection=& (Join-Path $root 'src/operational/Inspect-TfiAcquisition.ps1') -ConfigurationPath $config -OutlookPolicyPath $policy -ProbeOutlookEnvironment -IncludeEvidence
    if ($inspection.Schema -cne 'TFI.Acquisition.Inspection/1.2' -or -not $inspection.ConfigurationValid -or $inspection.OperationalReady -or
        $inspection.InputFingerprint.ConfigurationSha256 -cne (Get-FileHash -LiteralPath $config -Algorithm SHA256).Hash.ToLowerInvariant() -or
        $inspection.InputFingerprint.OutlookPolicySha256 -cne (Get-FileHash -LiteralPath $policy -Algorithm SHA256).Hash.ToLowerInvariant()) {throw 'TFI_ALT04_EVIDENCE'}
    Write-Host "TFI_ALT04_INVENTORY New=$($inspection.OutlookInventory.New) Classic=$($inspection.OutlookInventory.Classic) Selected=$($inspection.OutlookClient.SelectedClient) State=$($inspection.OutlookClient.State)"
    $evidence=Join-Path ([IO.Path]::GetTempPath()) ('tfi-alt04-evidence-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($evidence)
    [IO.File]::WriteAllText((Join-Path $evidence 'inspection.json'),(ConvertTo-Json -InputObject $inspection -Depth 12),[Text.UTF8Encoding]::new($false,$true))
    Write-Host "TFI_ALT04_EVIDENCE_DIR $evidence"
    Invoke-NodeGate 'tests/engineering/Test-TfiAcquisitionChrome.js' @((Join-Path $root 'src/operational/editor.html'),$Chrome,$evidence)
    if ($LabEmlPath.Length) {
        Invoke-NodeGate 'src/adapters/input/TFI.Source.OutlookExportLab/inspect-eml-lab.js' @('--authorized-fictional-lab',$LabEmlPath)
    } else {Write-Host 'TFI_ALT04_EXPORT_NOT_RUN'}
    Assert-AltIdentity
    Write-Host 'TFI_ALT04_GATE_OK'
} finally {Pop-Location}
