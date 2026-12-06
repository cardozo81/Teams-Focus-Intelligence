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
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath
Push-Location $root
try {
    $candidate='651baa60a2b82d4e7db0fabedb5e951ff5e0063f'
    $candidateTree='fdc31555fb36bfa9f68cdbbf93735d6e8b65ce7c'
    $sha=git rev-parse HEAD
    $tree=git rev-parse 'HEAD^{tree}'
    $parent=git rev-parse 'HEAD^'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess -or
        (git branch --show-current) -cne 'main' -or $sha -cne $ExpectedSha -or $tree -cne $ExpectedTree -or
        $parent -cne $candidate -or (git rev-parse ($candidate+'^{tree}')) -cne $candidateTree -or
        @(git status --porcelain -uall).Count) { throw 'TFI_6B_RESIDUAL_IDENTIDADE' }
    $allowed=@('docs/engineering/TFI-WAVE-06B.md','tests/engineering/Test-TfiWave06BChrome.js',
        'tests/engineering/TfiChromeTeardown.js','tests/engineering/Test-TfiChromeTeardown.js',
        'tests/engineering/Test-TfiWave06BResidual.ps1')
    $changed=@(git diff --no-renames --name-only $candidate $sha)
    if ($LASTEXITCODE -ne 0 -or (Compare-Object ($allowed | Sort-Object) ($changed | Sort-Object))) {
        throw 'TFI_6B_RESIDUAL_ESCOPO'
    }

    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile($PSCommandPath,[ref]$tokens,[ref]$errors)
    if ($errors.Count -or ([IO.File]::ReadAllBytes($PSCommandPath)[0..2] -join ',') -cne '239,187,191') {
        throw 'TFI_6B_RESIDUAL_PARSER'
    }
    $reports=$env:LOCALAPPDATA
    foreach ($part in @('TFI-PERSIST-02',$ExistingLab,'reports')) {
        $reports=Join-Path $reports $part
        $item=Get-Item -LiteralPath $reports
        if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'TFI_6B_RESIDUAL_DIRETORIO'
        }
    }
    # Impressões dos HTMLs preservados da execução humana interrompida.
    $hashes=[ordered]@{
        'multichannel-6b.html'='8D894D62D29CCEB5F4931DA4F7859DBF8AF4EB878CBA59C7BE179E1547FC938F'
        'multichannel-6b-complete.html'='16A1F35BAE6E8D6670C3E262294B385C9741C08A7CBAB2FC4DB3C7EBF4760F2A'
        'multichannel-6b-empty.html'='64A86DC05613A4BAFF06E689E21752471CC5EFAAC71CB3ED0E4B5387FE3E607E'
        'multichannel-6b-fallback.html'='7ED9903B4F55296932511BC48BB338EC7DB28518FC007CFF3DDE514D134651BA'
        'multichannel-6b-teams.html'='FC2FC012C3B88A8895DC7C1AC0D73B24E280698588425DA8BD41576F8BD51B4F'
    }
    $files=@{}
    foreach ($name in $hashes.Keys) {
        $file=Join-Path $reports $name
        $item=Get-Item -LiteralPath $file
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -cne $hashes[$name]) {
            throw "TFI_6B_RESIDUAL_HTML $name"
        }
        $html=[IO.File]::ReadAllText($file,[Text.UTF8Encoding]::new($false,$true))
        $assets=@('components.js','views.js','navigation.js','report.css')
        if ($name -cne 'multichannel-6b-teams.html') {$assets+=@('multichannel.css','multichannel.js')}
        if ($name -cin @('multichannel-6b.html','multichannel-6b-complete.html')) {$assets+=@('agenda.css','agenda-analysis.js','agenda-ui.js')}
        foreach ($asset in $assets) {
            $source=[IO.File]::ReadAllText((Join-Path $root "src/modules/TFI.Reporting/assets/$asset")).Replace("`r`n","`n")
            if (-not $html.Contains($source)) {throw "TFI_6B_RESIDUAL_ASSET $name $asset"}
        }
        $files[$name]=$file
    }
    Write-Host "TFI_6B_RESIDUAL_ENV SHA=$sha TREE=$tree HTMLS=$($files.Count) Chrome=$((Get-Item -LiteralPath $Chrome).VersionInfo.ProductVersion)"
    & node (Join-Path $PSScriptRoot 'Test-TfiChromeTeardown.js')
    if ($LASTEXITCODE -ne 0) { throw 'TFI_6B_RESIDUAL_TEARDOWN_TEST' }
    $report=$files['multichannel-6b.html']
    & node (Join-Path $PSScriptRoot 'Test-TfiWave06BChrome.js') $report $Chrome $files['multichannel-6b-empty.html'] $files['multichannel-6b-teams.html'] $files['multichannel-6b-fallback.html']
    if ($LASTEXITCODE -ne 0) { throw 'TFI_6B_RESIDUAL_CHROME' }
    Write-Host "TFI_6B_RESIDUAL_OK SHA=$sha TREE=$tree SHA256=$($hashes['multichannel-6b.html'])"
    Write-Host "RELATORIO_ACEITE $report"
} finally { Pop-Location }
