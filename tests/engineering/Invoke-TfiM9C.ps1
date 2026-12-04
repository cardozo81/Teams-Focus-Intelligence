#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{40}\z')][string]$ExpectedTree,
    [ValidateSet('Benchmark','Operation')][string[]]$Stages=@('Benchmark','Operation')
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
Write-Host ("GATE M9C Windows {0}; PS {1}; x64; .NET {2}; SHA {3}; árvore {4}; arquivos {5}; parser {6}" -f [Environment]::OSVersion.Version,$PSVersionTable.PSVersion,$release,$ExpectedCommit,$ExpectedTree,$files.Count,$parser)
$exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
foreach ($stage in $Stages) {
    Assert-Workspace
    $clock=[Diagnostics.Stopwatch]::StartNew()
    Write-Host "INÍCIO M9C $stage"
    if ($stage -ceq 'Benchmark') {
        $run=[guid]::NewGuid().ToString('N').Substring(0,16)
        & $exe -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'Test-TfiPersistence02.ps1') -Stage Benchmark -Run $run
    } else {
        & $exe -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'Test-TfiM9COperation.ps1')
    }
    $code=$LASTEXITCODE
    if ($code -ne 0) { throw "TFI_M9C_FAIL $stage exit=$code" }
    Assert-Workspace
    Write-Host "TFI_M9C_STAGE_OK $stage exit=0 ms=$($clock.ElapsedMilliseconds) workspace=preservado"
}
Write-Host ('TFI_M9C_EXECUTION_OK etapas='+($Stages -join ','))
