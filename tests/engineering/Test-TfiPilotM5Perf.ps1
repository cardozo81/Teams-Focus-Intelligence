#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit,[ValidateSet('All','Contracts','Consolidation','Integration')][string]$Stage='All')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
    throw 'M5 exige Windows PowerShell 5.1 Desktop.'
}
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Não executar M5 com elevação.' }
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
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Caminho redirecionado: M5 bloqueado.' }
    $parent = if ($item.PSIsContainer) { $item.Parent } else { $item.Directory }
    while ($null -ne $parent) {
        if (($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Ancestral redirecionado: M5 bloqueado.' }
        $parent = $parent.Parent
    }
}
Assert-PhysicalPath $root
Assert-PhysicalPath (Join-Path $root '.git')
if (-not (Test-Path -LiteralPath (Join-Path $root '.git') -PathType Container)) { throw 'M5 requer checkout dedicado, sem gitdir externo.' }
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
$functionalBase = '7747f6a9771673df44656dc1e2f3962e35d0a31b'
Invoke-TfiGit @('merge-base','--is-ancestor',$functionalBase,$ExpectedCommit) | Out-Null
$diff = @(Invoke-TfiGit @('diff','--no-ext-diff','--name-only',$functionalBase,$ExpectedCommit) | Where-Object { $_ -cnotmatch '\.md$' })
$allowed=@(
    'src/modules/TFI.Contracts/TFI.Contracts.psd1',
    'src/modules/TFI.Contracts/TFI.Contracts.psm1',
    'tests/contracts/Test-TfiContracts.ps1',
    'tests/unit/Test-TfiConsolidation.ps1',
    'tests/engineering/Test-TfiPilotM5Perf.ps1'
)
if ($diff.Count -ne $allowed.Count -or @($diff | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta não documental fora do escopo M5.' }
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
# Execução por impacto; etapas independentes permitem retomada.
Write-Output 'BASE: 48 casos M5 em duas execuções no SHA anterior; 520 evidências históricas em SHAs distintos, não somar como regressão atual.'
Write-Output ('ESCOPO PERF-01: '+$Stage)
function Invoke-PerfSuite([string]$Relative,[string]$Marker,[string[]]$Extra=@()) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    Write-Output ('INICIO: {0}; {1}' -f $Relative,(Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
    $console=@()
    & $ps51 -NoLogo -NoProfile -NonInteractive -File (Join-Path $root $Relative) @Extra | Tee-Object -Variable console | Write-Output
    $exitCode=$LASTEXITCODE
    Write-Output ('TEMPO: {0}; ms={1}; exit={2}' -f $Relative,$clock.ElapsedMilliseconds,$exitCode)
    if ($exitCode -ne 0 -or @($console -match $Marker).Count -ne 1) { throw ('Suíte reprovada ou marcador ausente: '+$Relative) }
}
try {
    if ($Stage -cin @('All','Contracts')) {
        Invoke-PerfSuite 'tests/contracts/Test-TfiContracts.ps1' '^STATUS: CONTRATOS APROVADOS.*\b58 casos\b'
    }
    if ($Stage -cin @('All','Consolidation')) {
        Invoke-PerfSuite 'tests/unit/Test-TfiConsolidation.ps1' '^STATUS: CONSOLIDATION APROVADA.*\b48 casos\b'
    }
    if ($Stage -ceq 'Integration') {
        Invoke-PerfSuite 'tests/unit/Test-TfiConsolidation.ps1' '^STATUS: CONSOLIDATION APROVADA.*\b11 casos\b' @('-Phase','Integration')
    }
} finally { Assert-Workspace }
Write-Output ('STATUS: M5-PERF ETAPA APROVADA — '+$Stage+'; workspace preservado. Aprovação parcial não substitui etapas não executadas.')
