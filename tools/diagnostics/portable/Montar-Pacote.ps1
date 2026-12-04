#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreparacaoLocal)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$stage = 'Runtime'
try {
    if (-not $PreparacaoLocal -or $PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'GATE_RUNTIME' }
    $root = [IO.DirectoryInfo]::new($PSScriptRoot)
    for ($a=$root; $null -ne $a; $a=$a.Parent) {
        if (-not $a.Exists -or ($a.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'CAMINHO_INSEGURO' }
    }
    $stage = 'Fonte'
    $model = Join-Path $PSScriptRoot 'modelo'
    $names = @('Prova-TFI.ps1','Executar-TFI.ps1','LEIA-ME.txt','ROTEIRO-TESTE.txt','SHA256SUMS.txt','LEIA-ME-PORTATIL.txt')
    $modelDir = Get-Item -LiteralPath $model -Force
    if (-not $modelDir.PSIsContainer -or ($modelDir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'MODELO_INVALIDO' }
    foreach ($name in $names) {
        $item=Get-Item -LiteralPath (Join-Path $model $name) -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'MODELO_INVALIDO' }
    }
    if ((Get-FileHash -LiteralPath (Join-Path $model 'Prova-TFI.ps1') -Algorithm SHA256).Hash -ne 'afd5cd6f4eb3e794aac47fddb3b28957789fe08b99aae8100ed43ad7c046d23b') { throw 'PROVA_ALTERADA' }
    $stage = 'Repositorio'
    $repo = Get-PSRepository -Name PSGallery -ErrorAction Stop
    if ([string]$repo.SourceLocation -notmatch '^https://www\.powershellgallery\.com/api/v2/?$') { throw 'REPOSITORIO_NAO_OFICIAL' }
    if (@(Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction Stop).Count -eq 0) { throw 'NUGET_AUSENTE' }
    $stage = 'Montagem'
    $out = Join-Path $PSScriptRoot ('saida-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $out
    $pkg = Join-Path $out 'pacote'
    $null=New-Item -ItemType Directory -Path $pkg
    foreach ($name in $names) { Copy-Item -LiteralPath (Join-Path $model $name) -Destination $pkg }
    $deps=Join-Path $pkg 'dependencies'; $null=New-Item -ItemType Directory -Path $deps
    $stage = 'DownloadSDK'
    Save-Module -Name Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Repository PSGallery -Path $deps -ErrorAction Stop
    $stage = 'Manifesto'
    $sdk=Join-Path $deps 'Microsoft.Graph.Authentication\2.41.2\Microsoft.Graph.Authentication.psd1'
    if (-not (Test-Path -LiteralPath $sdk -PathType Leaf)) { throw 'SDK_AUSENTE' }
    $meta=Import-PowerShellDataFile -LiteralPath $sdk
    if ([string]$meta.ModuleVersion -ne '2.41.2') { throw 'SDK_DIVERGENTE' }
    $entries=@(Get-ChildItem -LiteralPath $pkg -Force -Recurse)
    if (@($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count -ne 0) { throw 'CAMINHO_INSEGURO' }
    $hashes=@(foreach ($f in ($entries | Where-Object { -not $_.PSIsContainer } | Sort-Object FullName)) {
        [ordered]@{Path=$f.FullName.Substring($pkg.Length+1).Replace('\','/');SHA256=(Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
    })
    $manifest=[ordered]@{Schema='TFI-REAL02-PORTATIL-1';SDK='2.41.2';Origem='https://www.powershellgallery.com/packages/Microsoft.Graph.Authentication/2.41.2';Arquivos=$hashes}
    [IO.File]::WriteAllText((Join-Path $pkg 'MANIFESTO-PORTATIL.json'),($manifest | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
    $stage = 'ZIP'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=Join-Path $out 'TFI-REAL-02-TESTE-PORTATIL-Graph-2.41.2.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory($pkg,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
    $archive=[IO.Compression.ZipFile]::OpenRead($zip)
    try { if (@($archive.Entries | Where-Object { $_.Name -ne '' }).Count -ne ($hashes.Count+1)) { throw 'ZIP_DIVERGENTE' } } finally { $archive.Dispose() }
    Write-Output ('TFI_PORTATIL_MONTADO arquivos='+($hashes.Count+1)+' sdk=2.41.2 sha256='+(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash)
    Write-Output ('ZIP LOCAL: '+$zip)
    Write-Output 'Candidato não homologado. Validar SDK na máquina pessoal e obter aprovação TI antes de transferir.'
} catch {
    Write-Output ('TFI_PORTATIL_MONTAGEM_INTERROMPIDA etapa='+$stage+'; não transferir artefatos parciais')
}
