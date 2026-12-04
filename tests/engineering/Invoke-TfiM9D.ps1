#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedTree,
    [ValidateSet('M6','M7A','M7B','Fix','Monitor','Integration','Refresh','Personalization','SEM01','SEM02')][string[]]$Stages=@('M6','M7A','M7B','Fix','Monitor','Integration','Refresh','Personalization','SEM01','SEM02'),
    [ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or
    -not [Environment]::Is64BitProcess -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or
    $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage' -or (Get-ExecutionPolicy) -ne 'RemoteSigned' -or
    [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).DriveType -ne 'Fixed') { throw 'TFI_M9_ENVIRONMENT' }
function Git([string[]]$Arguments) {
    $out=@(& git.exe -C $root --no-optional-locks -c core.fsmonitor=false @Arguments)
    if ($LASTEXITCODE -ne 0) { throw ('TFI_M9_GIT_'+$Arguments[0]) }
    $out
}
function Assert-Physical([string]$Path) {
    $item=Get-Item -LiteralPath $Path -Force
    while ($null -ne $item) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_M9_PATH' }
        $item=if ($item -is [IO.FileInfo]) { $item.Directory } else { $item.Parent }
    }
}
function Assert-Workspace {
    if ((Git @('symbolic-ref','--short','HEAD')) -cne 'main' -or
        (Git @('rev-parse','HEAD')) -cne $ExpectedCommit -or (Git @('rev-parse','origin/main')) -cne $ExpectedCommit -or
        (Git @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        (Git @('remote','get-url','origin')) -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git' -or
        @(Git @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0) { throw 'TFI_M9_WORKSPACE' }
}
Assert-Physical $root
Assert-Physical (Join-Path $root '.git')
if (-not (Test-Path -LiteralPath (Join-Path $root '.git') -PathType Container)) { throw 'TFI_M9_GITDIR' }
Assert-Workspace
$base='a1409138b12f69ee1277c017099c08dd2a2332bd'
$baseTree='be62c0eb555c57f4e4009a1964e7bd6c9690903b'
$allowed=@(
    'CHANGELOG.md',
    'docs/engineering/TFI-PILOT-001-C3.md',
    'docs/project/PROJECT-STATUS.md',
    'docs/project/ROADMAP.md',
    'docs/engineering/TEST-PLAN.md',
    'docs/engineering/TFI-M9D.md',
    'tests/engineering/Invoke-TfiM9D.ps1',
    'tests/engineering/Test-TfiM9DSemantic.ps1',
    'tests/engineering/Test-TfiM9DSemanticRefinement.ps1'
)
if ((Git @('rev-parse',($base+'^{tree}'))) -cne $baseTree) { throw 'TFI_M9D_BASE_TREE' }
$null=Git @('merge-base','--is-ancestor',$base,$ExpectedCommit)
$delta=@(Git @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_M9D_DELTA' }
$null=Git @('merge-base','--is-ancestor','e22eff71a1409beb7655d2e024267cd9e856df02',$ExpectedCommit)
$deps=@('Start-TFI.ps1','src','config','contracts','synthetic-data','tests','docs/design/baselines/TFI-UX-BASELINE-001','.gitattributes')
$files=@(Git (@('ls-tree','-r',$ExpectedTree,'--')+$deps))
$parser=0
$documentEol=0
# Somente os três TXT documentais da baseline não têm eol=lf em .gitattributes.
# Não usar filtros Git nem gravar arquivos. Reconstituir exatamente o blob LF em memória.
$baselineText=@(
    'docs/design/baselines/TFI-UX-BASELINE-001/SHA256SUMS.txt',
    'docs/design/baselines/TFI-UX-BASELINE-001/TFI-Diretriz-Multicanal.txt',
    'docs/design/baselines/TFI-UX-BASELINE-001/TFI-Diretriz-UX-Reporting.txt'
)
function Get-TfiM9BlobHash([byte[]]$Bytes) {
    $header=[Text.Encoding]::ASCII.GetBytes(('blob '+$Bytes.Length.ToString([Globalization.CultureInfo]::InvariantCulture)+[char]0))
    $all=[byte[]]::new($header.Length+$Bytes.Length)
    [Array]::Copy($header,0,$all,0,$header.Length)
    [Array]::Copy($Bytes,0,$all,$header.Length,$Bytes.Length)
    $sha=[Security.Cryptography.SHA1]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($all)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
foreach ($entry in $files) {
    if ($entry -cnotmatch '^100(?:644|755) blob ([0-9a-f]{40})\t(.+)$') { throw 'TFI_M9_TREE_ENTRY' }
    $blob=$Matches[1]; $relative=$Matches[2]
    $path=Join-Path $root $relative
    Assert-Physical $path
    if ((Git @('hash-object','--no-filters','--',$path)) -cne $blob) {
        if ($relative -cnotin $baselineText) { throw ('TFI_M9_BYTES '+$relative) }
        $utf8=[Text.UTF8Encoding]::new($false,$true)
        $raw=[IO.File]::ReadAllBytes($path)
        $document=$utf8.GetString($raw)
        if ($document.Length -eq 0 -or $document[0] -eq [char]0xfeff -or
            $document -notmatch '\r\n' -or $document -match '(?<!\r)\n|\r(?!\n)') { throw ('TFI_M9_BYTES '+$relative) }
        $canonical=$utf8.GetBytes($document.Replace("`r`n","`n"))
        if ((Get-TfiM9BlobHash $canonical) -cne $blob) { throw ('TFI_M9_BYTES '+$relative) }
        $documentEol++
        Write-Host ('APROVADO: conteúdo documental idêntico; apenas CRLF de checkout: '+$relative)
    }
    # A baseline imutável tem hash próprio; não impor convenções de texto sobre artefatos não textuais.
    if ($relative -match '\.(ps1|psm1|psd1|json|jsonl|js|css|html|sql|cs|py|md|txt|csv)$' -or $relative -ceq '.gitattributes') {
        $text=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($path))
        $ps=$relative -match '\.(ps1|psm1|psd1)$'
        if ($ps -ne $text.StartsWith([string][char]0xfeff,[StringComparison]::Ordinal)) { throw ('TFI_M9_BOM '+$relative) }
        if ($ps) {
            $tokens=$null;$errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
            if ($errors.Count -gt 0) { throw ('TFI_M9_PARSER '+$relative) }
            $parser++
        }
    }
}
$baseline=Join-Path $root 'docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html'
if ((Get-FileHash -LiteralPath $baseline -Algorithm SHA256).Hash -ine 'af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938') { throw 'TFI_M9_BASELINE' }
Write-Host "TFI_M9_DOCUMENT_EOL_OK normalizados=$documentEol"
$release=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release).Release
Write-Host ("GATE M9D Windows {0}; PS {1}; x64; .NET {2}; SHA {3}; árvore {4}; arquivos {5}; parser {6}" -f [Environment]::OSVersion.Version,$PSVersionTable.PSVersion,$release,$ExpectedCommit,$ExpectedTree,$files.Count,$parser)
$plan=@('M6','M7A','M7B','Fix','Monitor','Integration','Refresh','Personalization','SEM01','SEM02')
$selected=@($plan | Where-Object { $_ -cin $Stages })
if ($selected.Count -eq 0 -or $selected.Count -ne $Stages.Count) { throw 'TFI_M9D_STAGE_SELECTION' }
if ('M6' -cnotin $selected -and @($selected | Where-Object { $_ -cin @('M7A','M7B','Fix') }).Count -gt 0 -and -not $Run) {
    throw 'TFI_M9D_RUN_REQUIRED: informe o Run do M6 aprovado.'
}
if (-not $Run) { $Run=[guid]::NewGuid().ToString('N').Substring(0,16) }
$exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
# Os prefixos e números são ASCII; a decodificação de stdout nativo pode variar na PS5.1.
$markers=@{
    M6='^M6_OK verifica\S*=16 laborat\S*='+$Run+'-c1$'
    M7A='^M7A_BROWSER_OK verifica\S*=5$'
    M7B='^M7B_BROWSER_OK verifica\S*=37$'
    Fix='^Fix_BROWSER_OK verifica\S*=9$'
    Monitor='^TFI_M8_MONITOR_OK casos=15$'
    Integration='^TFI_M8_INTEGRATION_OK casos=14 laborat\S*='
    Refresh='^M8D_BROWSER_OK verifica\S*=11$'
    Personalization='^TFI_M8_PERSONALIZATION_OK casos=14 laborat\S*='
    SEM01='^STATUS: M5-SEM-01 MEDICAO_CONCLUIDA perfis=2 observacoes=88 '
    SEM02='^STATUS: M5-SEM-02 MEDICAO_CONCLUIDA casos=68 '
}
$counts=@{M6=16;M7A=5;M7B=37;Fix=15;Monitor=15;Integration=14;Refresh=11;Personalization=14}
$checks=0;$evaluations=0;$completed=0
Write-Host "TFI_M9D_RUN $Run"
Push-Location $root
try {
    foreach ($stage in $selected) {
        Assert-Workspace
        $clock=[Diagnostics.Stopwatch]::StartNew()
        Write-Host "INÍCIO M9D $stage run=$Run"
        if ($stage -cin @('M6','M7A','M7B','Fix')) {
            $scriptPath=Join-Path $PSScriptRoot 'Invoke-TfiC1.ps1'
            $arguments=@('-ExpectedCommit',$ExpectedCommit,'-ExpectedTree',$ExpectedTree,'-Stages',$stage,'-Run',$Run)
        } elseif ($stage -cin @('Monitor','Integration','Refresh','Personalization')) {
            $scriptPath=Join-Path $PSScriptRoot 'Invoke-TfiM8.ps1'
            $arguments=@('-ExpectedCommit',$ExpectedCommit,'-ExpectedTree',$ExpectedTree,'-Stages',$stage)
        } else {
            $name=if ($stage -ceq 'SEM01') { 'Test-TfiM9DSemantic.ps1' } else { 'Test-TfiM9DSemanticRefinement.ps1' }
            $scriptPath=Join-Path $PSScriptRoot $name
            $arguments=@('-ExpectedCommit',$ExpectedCommit,'-ExpectedTree',$ExpectedTree)
        }
        $output=@(& $exe -NoLogo -NoProfile -NonInteractive -File $scriptPath @arguments | ForEach-Object { Write-Host $_; $_ })
        $code=$LASTEXITCODE
        if ($code -ne 0 -or @($output | Where-Object { [string]$_ -cmatch $markers[$stage] }).Count -ne 1) {
            throw "TFI_M9D_FAIL $stage exit=$code (marcador obrigatório ausente ou duplicado)"
        }
        if ($stage -ceq 'Fix' -and @($output | Where-Object { [string]$_ -cmatch '^OK ' }).Count -ne 6) { throw 'TFI_M9D_FIX_COUNT' }
        if ($stage -ceq 'Refresh' -and @($output | Where-Object { [string]$_ -cmatch '^TFI_M8_REFRESH_OK laborat\S*=' }).Count -ne 1) { throw 'TFI_M9D_REFRESH_MARKER' }
        if ($stage -ceq 'SEM01') {
            if (@($output | Where-Object { [string]$_ -cmatch '^SEM_CASE ' }).Count -ne 88 -or
                @($output | Where-Object { [string]$_ -cmatch '^SEM_SUMMARY ' }).Count -ne 2) { throw 'TFI_M9D_SEM01_COUNT' }
            $evaluations+=88
        } elseif ($stage -ceq 'SEM02') {
            if (@($output | Where-Object { [string]$_ -cmatch '^SEM02_CASE ' }).Count -ne 68 -or
                @($output | Where-Object { [string]$_ -cmatch '^SEM02_SUMMARY ' }).Count -ne 2 -or
                @($output | Where-Object { [string]$_ -cmatch '^SEM02_GATE ' }).Count -ne 1 -or
                @($output | Where-Object { [string]$_ -cmatch '^SEM02_INTEGRATION ' }).Count -ne 1) { throw 'TFI_M9D_SEM02_COUNT' }
            $evaluations+=68
        } else { $checks+=$counts[$stage] }
        Assert-Workspace
        $completed++
        Write-Host "TFI_M9D_STAGE_OK $stage exit=0 ms=$($clock.ElapsedMilliseconds) run=$Run workspace=preservado"
    }
} finally { Pop-Location; Assert-Workspace }
if ($completed -eq $plan.Count -and $checks -eq 127 -and $evaluations -eq 156) {
    Write-Host "TFI_M9D_EXECUTION_OK etapas=$completed verificações=$checks avaliações=$evaluations run=$Run"
} else {
    Write-Host "TFI_M9D_PARCIAL_OK etapas=$completed verificações=$checks avaliações=$evaluations run=$Run"
}
