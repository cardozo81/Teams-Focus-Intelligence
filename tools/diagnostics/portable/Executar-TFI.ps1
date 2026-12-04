#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Preflight','ValidarSDK','Leitura')][string]$Modo = 'Preflight',
    [ValidateSet('Chat','Canal','Respostas')][string]$Fonte = 'Chat',
    [ValidateRange(2,12)][int]$Ciclos = 8,
    [ValidateRange(15,60)][int]$Intervalo = 30,
    [switch]$Autorizado,
    [switch]$RecursoExclusivoTeste
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$stage = 'Runtime'; $oldPath = $env:PSModulePath; $loaded = $false
function Get-SafeFiles([string]$root) {
    $d = [IO.DirectoryInfo]::new($root)
    for ($a=$d; $null -ne $a; $a=$a.Parent) {
        if (-not $a.Exists -or ($a.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'CAMINHO_INSEGURO' }
    }
    $pending = New-Object 'System.Collections.Generic.Stack[System.IO.DirectoryInfo]'
    $pending.Push($d)
    while ($pending.Count -gt 0) {
        foreach ($item in $pending.Pop().EnumerateFileSystemInfos()) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'CAMINHO_INSEGURO' }
            if ($item -is [IO.DirectoryInfo]) { $pending.Push($item) } else { $item }
        }
    }
}
try {
    if (-not $Autorizado -or $PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'GATE_RUNTIME' }
    if ($Modo -eq 'Leitura' -and -not $RecursoExclusivoTeste) { throw 'GATE_RECURSO' }
    $stage = 'Integridade'
    $root = [IO.Path]::GetFullPath($PSScriptRoot)
    $files = @(Get-SafeFiles $root)
    $manifestPath = Join-Path $root 'MANIFESTO-PORTATIL.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($manifest.SDK -cne '2.41.2' -or $manifest.Schema -cne 'TFI-REAL02-PORTATIL-1') { throw 'MANIFESTO_INVALIDO' }
    $expected = @{}
    foreach ($entry in $manifest.Arquivos) {
        if ($expected.ContainsKey([string]$entry.Path) -or [string]$entry.SHA256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'MANIFESTO_INVALIDO' }
        $expected.Add([string]$entry.Path,[string]$entry.SHA256)
    }
    $actual = @($files | Where-Object { $_.FullName -ne $manifestPath })
    if ($actual.Count -ne $expected.Count) { throw 'MANIFESTO_DIVERGENTE' }
    foreach ($f in $actual) {
        $rel = $f.FullName.Substring($root.Length+1).Replace('\','/')
        if (-not $expected.ContainsKey($rel) -or (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash -ne $expected[$rel]) { throw 'HASH_DIVERGENTE' }
    }
    $probe = Join-Path $root 'Prova-TFI.ps1'
    if ((Get-FileHash -LiteralPath $probe -Algorithm SHA256).Hash -ne 'afd5cd6f4eb3e794aac47fddb3b28957789fe08b99aae8100ed43ad7c046d23b') { throw 'PROVA_ALTERADA' }
    $stage = 'SDK'
    if (@(Get-Module -Name 'Microsoft.Graph*').Count -ne 0) { throw 'SESSAO_NAO_LIMPA' }
    $deps = Join-Path $root 'dependencies'
    $sdk = Join-Path $deps 'Microsoft.Graph.Authentication\2.41.2\Microsoft.Graph.Authentication.psd1'
    $env:PSModulePath = $deps + ';' + $oldPath
    $mods = @(Get-Module -ListAvailable -Name Microsoft.Graph.Authentication)
    if ($mods.Count -ne 1 -or $mods[0].Version.ToString() -ne '2.41.2' -or $mods[0].Path -ne $sdk) { throw 'SDK_AUSENTE_OU_AMBIGUO' }
    Write-Output ('TFI_PORTATIL_INTEGRIDADE_OK arquivos='+$actual.Count+' sdk=2.41.2')
    if ($Modo -eq 'ValidarSDK') {
        $stage = 'ImportacaoSDK'
        Import-Module -Name $sdk -ErrorAction Stop
        $loaded = $true
        $required = @{'Connect-MgGraph'=@('ClientId','TenantId','Scopes','ContextScope','Environment','ClientTimeout','NoWelcome');'Set-MgRequestContext'=@('ClientTimeout','MaxRetry');'Invoke-MgGraphRequest'=@('Method','Uri','OutputType');'Get-MgContext'=@();'Get-MgRequestContext'=@();'Disconnect-MgGraph'=@()}
        foreach ($name in $required.Keys) {
            $cmd = Get-Command ('Microsoft.Graph.Authentication\'+$name) -ErrorAction Stop
            foreach ($p in $required[$name]) { if (-not $cmd.Parameters.ContainsKey($p)) { throw 'API_SDK_DIVERGENTE' } }
        }
        if ($null -ne (Microsoft.Graph.Authentication\Get-MgContext)) { throw 'CONTEXTO_PREEXISTENTE' }
        Write-Output 'TFI_PORTATIL_SDK_OK versao=2.41.2; sem autenticacao'
    } else {
        $stage = 'Prova'
        & $probe -Modo $Modo -Fonte $Fonte -Ciclos $Ciclos -Intervalo $Intervalo -Autorizado:$Autorizado -RecursoExclusivoTeste:$RecursoExclusivoTeste
    }
} catch {
    Write-Output ('TFI_PORTATIL_INTERROMPIDO etapa='+$stage+'; consultar responsavel; sem aceite')
} finally {
    $env:PSModulePath = $oldPath
    if ($loaded) { Remove-Module -Name Microsoft.Graph.Authentication -ErrorAction SilentlyContinue }
}
