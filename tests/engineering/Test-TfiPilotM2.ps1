#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
    throw 'M2 exige Windows PowerShell 5.1 Desktop.'
}
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Não executar M2 com elevação.' }
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if ([IO.Path]::GetFullPath((Get-Location).Path) -ine $root) { throw 'Execute na raiz do workspace TFI revisado.' }
$git = (Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
function Invoke-TfiGit([string[]]$Arguments) {
    $result = @(& $git --no-optional-locks -c core.fsmonitor=false @Arguments)
    if ($LASTEXITCODE -ne 0) { throw 'Operação Git de conferência reprovada.' }
    $result
}
function Assert-PhysicalPath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Caminho redirecionado: M2 bloqueado.' }
    $parent = if ($item.PSIsContainer) { $item.Parent } else { $item.Directory }
    while ($null -ne $parent) {
        if (($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Ancestral redirecionado: M2 bloqueado.' }
        $parent = $parent.Parent
    }
}
Assert-PhysicalPath $root
Assert-PhysicalPath (Join-Path $root '.git')
if (-not (Test-Path -LiteralPath (Join-Path $root '.git') -PathType Container)) { throw 'M2 requer checkout dedicado, sem gitdir externo.' }
$gitRoot = [IO.Path]::GetFullPath([string](Invoke-TfiGit @('rev-parse','--show-toplevel')))
if ($gitRoot -ine $root) { throw 'Raiz Git inesperada.' }
if ([string](Invoke-TfiGit @('symbolic-ref','--short','HEAD')) -cne 'main') { throw 'Branch diferente de main.' }
$origins = @(Invoke-TfiGit @('remote','get-url','--all','origin'))
if ($origins.Count -ne 1 -or $origins[0] -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git') { throw 'Origem inesperada.' }
function Assert-Workspace {
    if ([string](Invoke-TfiGit @('rev-parse','HEAD')) -cne $ExpectedCommit) { throw 'SHA divergente do candidato revisado.' }
    if (@(Invoke-TfiGit @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0) { throw 'Workspace com alterações; preservar e revisar.' }
}
Assert-Workspace
$functionalBase = '4069378313a2b3328d8e3e7789d11dd833380c0d'
Invoke-TfiGit @('merge-base','--is-ancestor',$functionalBase,$ExpectedCommit) | Out-Null
$diff = @(Invoke-TfiGit @('diff','--no-ext-diff','--name-only',$functionalBase,$ExpectedCommit) | Where-Object { $_ -cnotmatch '\.md$' })
$allowed=@(
    'src/modules/TFI.Classification/TFI.Classification.psd1',
    'src/modules/TFI.Classification/TFI.Classification.psm1',
    'tests/unit/Test-TfiClassification.ps1',
    'tests/engineering/Test-TfiPilotM2.ps1'
)
if ($diff.Count -ne $allowed.Count -or @($diff | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta não documental fora do escopo M2.' }
# O reteste é restrito: o SHA anterior já executou e aprovou as oito suítes da base.
$previousTested='39d22038422f5a511e9f0a5f7f74b513666cfed5'
Invoke-TfiGit @('merge-base','--is-ancestor',$previousTested,$ExpectedCommit) | Out-Null
$changed=@(Invoke-TfiGit @('diff','--no-ext-diff','--name-only',$previousTested,$ExpectedCommit) | Where-Object { $_ -cnotmatch '\.md$' })
$retestAllowed=@('tests/unit/Test-TfiClassification.ps1','tests/engineering/Test-TfiPilotM2.ps1')
if ($changed.Count -ne $retestAllowed.Count -or @($changed | Where-Object { $_ -cnotin $retestAllowed }).Count -ne 0) {
    throw 'Delta de reteste divergente; revisar impacto e seleção de suítes.'
}
$files = @(Invoke-TfiGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','src','config','contracts','synthetic-data','tests'))
if ($files.Count -eq 0) { throw 'Inventário vazio.' }
$strictUtf8 = [Text.UTF8Encoding]::new($false,$true)
$parsed = 0
foreach ($relative in $files) {
    $full = Join-Path $root $relative
    Assert-PhysicalPath $full
    $blob = [string](Invoke-TfiGit @('rev-parse',('{0}:{1}' -f $ExpectedCommit,$relative)))
    $actual = [string](Invoke-TfiGit @('hash-object','--no-filters','--',$relative))
    if ($blob -cne $actual) { throw ('Bytes divergentes: '+$relative) }
    $bytes = [IO.File]::ReadAllBytes($full)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
    $isPowerShell = $relative -match '\.ps(1|m1|d1)$'
    if ($bom -ne $isPowerShell) { throw ('BOM divergente: '+$relative) }
    $offset = if ($bom) { 3 } else { 0 }
    $text = $strictUtf8.GetString($bytes,$offset,($bytes.Length-$offset))
    if ($text.Contains([string][char]13) -or $text.Contains([string][char]0xFFFD) -or $text -match '\u00C3[\u0080-\u00BF]|\u00C2[\u0080-\u00BF]|\u00E2\u20AC') {
        throw ('Codificação ou sequência suspeita: '+$relative)
    }
    if ($isPowerShell) {
        $tokens=$null; $errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($full,[ref]$tokens,[ref]$errors)
        if (@($errors).Count -ne 0) { throw ('Sintaxe reprovada: '+$relative) }
        $parsed++
    }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit)
Write-Output ('APROVADO: identidade e codificação de {0} arquivos; parser nativo {1} arquivos.' -f $files.Count,$parsed)
$ps51 = Join-Path $PSHOME 'powershell.exe'
# O inventário e o parser permanecem integrais; somente a execução dinâmica é seletiva.
Write-Output ('PRESERVADO: 385/385 casos em oito suítes no SHA '+$previousTested+'; não reexecutados neste reteste.')
Write-Output 'ESCOPO: Classification — 51 casos, incluindo integração dos seis motores.'
$relative='tests/unit/Test-TfiClassification.ps1'
try {
    $console=@(& $ps51 -NoLogo -NoProfile -NonInteractive -File (Join-Path $root $relative))
    $exitCode=$LASTEXITCODE
    $console | Where-Object { [string]$_ -match '^APROVADO:|^REPROVADO:|^FALHA:|^STATUS:|^RESUMO:' } | Write-Output
    if ($exitCode -ne 0 -or @($console -match '^STATUS: CLASSIFICATION APROVADA.*\b51 casos\b').Count -ne 1) {
        throw ('Suíte focalizada reprovada ou marcador ausente: '+$relative+'; código '+$exitCode)
    }
    Write-Output ('APROVADO: {0} — 51/51; exit {1}' -f $relative,$exitCode)
} finally {
    Assert-Workspace
}
Write-Output 'STATUS: M2 APROVADO — 51/51 casos no reteste focalizado; 385 casos anteriores preservados; workspace preservado.'
