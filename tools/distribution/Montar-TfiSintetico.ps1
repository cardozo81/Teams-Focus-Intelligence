#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$OutputDirectory=(Join-Path $env:USERPROFILE 'Downloads'),
    [switch]$PreparacaoLocal
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if (-not $PreparacaoLocal) { throw 'TFI_SINT_SOMENTE_MAQUINA_PESSOAL' }
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'TFI_SINT_RUNTIME' }
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'TFI_SINT_ELEVACAO' }
$source='76a13d11383662c552c3ffa8c410fb48487c9377'
$tree='4cf015fd924bb981cb07b70968bc9faae48c7c97'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$git=(Get-Command git.exe -CommandType Application -ErrorAction Stop).Source
function Invoke-GitChecked([string[]]$Arguments) {
    $lines=@(& $git -C $repo @Arguments)
    if ($LASTEXITCODE -ne 0) { throw 'TFI_SINT_GIT' }
    $lines
}
function Assert-LocalDirectory([string]$Path) {
    $d=[IO.DirectoryInfo]::new($Path)
    if ([IO.DriveInfo]::new($d.Root.FullName).DriveType -ne 'Fixed') { throw 'TFI_SINT_CAMINHO' }
    for ($a=$d;$null -ne $a;$a=$a.Parent) {
        if (-not $a.Exists -or ($a.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'TFI_SINT_CAMINHO' }
    }
}
Assert-LocalDirectory $repo
$out=(Get-Item -LiteralPath $OutputDirectory -Force).FullName
Assert-LocalDirectory $out
if ((Invoke-GitChecked @('branch','--show-current')) -cne 'main') { throw 'TFI_SINT_BRANCH' }
$head=Invoke-GitChecked @('rev-parse','HEAD')
if ($head -cne (Invoke-GitChecked @('rev-parse','origin/main')) -or @(Invoke-GitChecked @('status','--porcelain')).Count -ne 0) { throw 'TFI_SINT_WORKSPACE' }
if ((Invoke-GitChecked @('rev-parse',($source+'^{tree}'))) -cne $tree) { throw 'TFI_SINT_TREE' }
$null=Invoke-GitChecked @('merge-base','--is-ancestor',$source,$head)
$entries=@(Invoke-GitChecked @('ls-tree','-r',$source,'--','Start-TFI.ps1','src','config','contracts/v1/registry.json','synthetic-data/scenarios/catalog.v1.json'))
$expected=@{}
foreach ($line in $entries) {
    if ($line -cnotmatch '\A100644 blob ([0-9a-f]{40})\t([A-Za-z0-9_./-]+)\z') { throw 'TFI_SINT_TREE_ENTRY' }
    $sha=$Matches[1];$p=$Matches[2]
    if ($p -cin @('src/Invoke-TfiPersistentSynthetic.ps1','src/modules/TFI.Attention/TFI.Attention.Perf03.psm1','src/modules/TFI.Consolidation/TFI.Consolidation.Perf01.psm1','config/dictionaries/product.sem02.synthetic.json')) { continue }
    $expected.Add($p,$sha)
}
if ($expected.Count -ne 62) { throw 'TFI_SINT_TREE_COUNT' }
$work=Join-Path $out ('TFI-SINT-MONTAGEM-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $work
$stage=Join-Path $work 'pacote'
$archive=Join-Path $work 'origem.zip'
$paths=@($expected.Keys | Sort-Object)
$null=Invoke-GitChecked (@('archive','--format=zip',('--output='+$archive),$source,'--')+$paths)
Expand-Archive -LiteralPath $archive -DestinationPath $stage
foreach ($p in $paths) {
    $file=Join-Path $stage $p
    if ((Invoke-GitChecked @('hash-object','--no-filters','--',$file)) -cne $expected[$p]) { throw 'TFI_SINT_BLOB' }
}
foreach ($name in @('Executar-Demo-TFI.ps1','LEIA-ME-SINTETICO.md')) {
    $original=Join-Path $PSScriptRoot $name
    $blob=Invoke-GitChecked @('rev-parse',($head+':tools/distribution/'+$name))
    if ((Invoke-GitChecked @('hash-object','--no-filters','--',$original)) -cne $blob) { throw 'TFI_SINT_SUPORTE_BLOB' }
    Copy-Item -LiteralPath $original -Destination (Join-Path $stage $name)
}
$items=@(Get-ChildItem -LiteralPath $stage -Force -Recurse)
if (@($items | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count -ne 0) { throw 'TFI_SINT_CAMINHO' }
$files=@($items | Where-Object { -not $_.PSIsContainer } | Sort-Object FullName)
if ($files.Count -ne 64) { throw 'TFI_SINT_COUNT' }
$utf8=[Text.UTF8Encoding]::new($false,$true)
$manifestEntries=@(foreach ($f in $files) {
    [ordered]@{Path=$f.FullName.Substring($stage.Length+1).Replace('\','/');SHA256=(Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash}
})
$manifest=[ordered]@{Schema='TFI-SINT-PORTATIL-1';SourceCommit=$source;SourceTree=$tree;AssemblyCommit=$head;Files=$manifestEntries}
[IO.File]::WriteAllText((Join-Path $stage 'MANIFESTO-SINTETICO.json'),($manifest | ConvertTo-Json -Depth 5),$utf8)
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=Join-Path $work 'TFI-SINT-PORTATIL-76a13d1.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($stage,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
$z=[IO.Compression.ZipFile]::OpenRead($zip)
$sha256=[Security.Cryptography.SHA256]::Create()
try {
    $map=@{}
    foreach ($e in $manifestEntries) { $map.Add($e.Path,$e.SHA256) }
    $map.Add('MANIFESTO-SINTETICO.json',(Get-FileHash -LiteralPath (Join-Path $stage 'MANIFESTO-SINTETICO.json') -Algorithm SHA256).Hash)
    foreach ($entry in $z.Entries) {
        if ($entry.Name -eq '') { continue }
        $p=$entry.FullName.Replace('\','/')
        if (-not $map.ContainsKey($p)) { throw 'TFI_SINT_ZIP_ENTRY' }
        $stream=$entry.Open()
        try { $hash=[BitConverter]::ToString($sha256.ComputeHash($stream)).Replace('-','') } finally { $stream.Dispose() }
        if ($hash -ne $map[$p]) { throw 'TFI_SINT_ZIP_HASH' }
        $map.Remove($p)
    }
    if ($map.Count -ne 0) { throw 'TFI_SINT_ZIP_COUNT' }
} finally { $z.Dispose();$sha256.Dispose() }
if ((Invoke-GitChecked @('rev-parse','HEAD')) -cne $head -or @(Invoke-GitChecked @('status','--porcelain')).Count -ne 0) { throw 'TFI_SINT_WORKSPACE' }
Write-Host ('TFI_SINT_MONTADO arquivos=65 sha256='+(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash)
Write-Host ('ZIP LOCAL: '+$zip)
Write-Host ('PASTA MONTADA: '+$stage)
Write-Host 'Candidato nao homologado. Validar a extracao final na maquina pessoal antes de transferir; somente com autorizacao especifica da TI.'
