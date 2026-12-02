#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidateSet('Preflight','Consolidation','Incremental','Benchmark','ExtendedBenchmark')][string]$Stage
)
$elapsed=[Diagnostics.Stopwatch]::StartNew()
trap {
    Write-Host ('FALHA M5-PERF-02 etapa={0} ms={1} linha={2} motivo={3}' -f $Stage,$elapsed.ElapsedMilliseconds,$_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
    exit 1
}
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
if (-not [Environment]::Is64BitProcess) { throw 'O gate requer processo de 64 bits.' }
$base='e09a7e4598251176b646e1bc637263943368dcad'
$perf01='083153dc969f9af30bcbf7d815dfc38cb9e18664'
Invoke-TfiGit @('merge-base','--is-ancestor',$perf01,$base) | Out-Null
Invoke-TfiGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-TfiGit @('rev-parse',($perf01+'^{tree}'))) -cne '8dd8e9714426c0e6447c2544ac531edf124252d7') { throw 'Árvore PERF-01 divergente.' }
$historical=@(Invoke-TfiGit @('diff','--name-only',$perf01,$base,'--','src','config','contracts','synthetic-data','tests','.gitattributes','.gitignore'))
if ($historical.Count) { throw 'Dependências históricas divergentes.' }
$required=@(
    'src/modules/TFI.Consolidation/TFI.Consolidation.psm1',
    'src/modules/TFI.Consolidation/TFI.Consolidation.Perf01.psm1',
    'tests/engineering/Perf02.Corpus.ps1',
    'tests/engineering/Measure-TfiM5Perf02.ps1',
    'tests/engineering/Test-TfiPilotM5Perf02.ps1',
    'tests/unit/Test-TfiConsolidationIncremental.ps1'
)
$reviewedDocs=@(
    'CHANGELOG.md',
    'docs/architecture/CONSOLIDATION.md',
    'docs/engineering/M5-PERF-02.md',
    'docs/engineering/TEST-PLAN.md',
    'docs/project/PROJECT-STATUS.md',
    'docs/project/ROADMAP.md'
)
$diff=@(Invoke-TfiGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
foreach ($relative in $diff) {
    if ($relative -cnotin $required -and $relative -cnotin $reviewedDocs) { throw ('Delta fora do escopo: '+$relative) }
}
foreach ($relative in $required) { if ($relative -cnotin $diff) { throw ('Delta incompleto: '+$relative) } }
$oracle='src/modules/TFI.Consolidation/TFI.Consolidation.Perf01.psm1'
if ([string](Invoke-TfiGit @('rev-parse',($ExpectedCommit+':'+$oracle))) -cne [string](Invoke-TfiGit @('rev-parse',($perf01+':src/modules/TFI.Consolidation/TFI.Consolidation.psm1')))) { throw 'Blob do oráculo divergente.' }
$html='docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html'
Assert-PhysicalPath (Join-Path $root $html)
if ((Get-FileHash -LiteralPath (Join-Path $root $html) -Algorithm SHA256).Hash -ine 'af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938') { throw 'Integridade da baseline UX reprovada.' }
Write-Output ('INÍCIO M5-PERF-02 etapa={0} base={1} candidato={2}' -f $Stage,$base,$ExpectedCommit)
$files=@(Invoke-TfiGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','src','config','contracts','synthetic-data','tests'))+@($reviewedDocs)
if ($files.Count -lt 54) { throw 'Inventário incompleto.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$parsed=0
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
$ps51=Join-Path $PSHOME 'powershell.exe'
function Invoke-PerfSuite([string]$Relative,[string]$Marker,[string[]]$Extra=@()) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $matchesFound=0
    Write-Output ('INÍCIO '+$Relative)
    & $ps51 -NoLogo -NoProfile -NonInteractive -File (Join-Path $root $Relative) @Extra | ForEach-Object {
        if ($_ -match $Marker) { $matchesFound++ }
        Write-Output $_
    }
    $code=$LASTEXITCODE
    Write-Output ('TEMPO etapa={0} ms={1} exit={2}' -f $Stage,$clock.ElapsedMilliseconds,$code)
    if ($code -ne 0 -or $matchesFound -ne 1) { throw 'Processo filho falhou ou marcador final divergente.' }
}
try {
    switch ($Stage) {
        'Consolidation' { Invoke-PerfSuite 'tests/unit/Test-TfiConsolidation.ps1' '^STATUS: CONSOLIDATION APROVADA.*\b48 casos\.' }
        'Incremental' { Invoke-PerfSuite 'tests/unit/Test-TfiConsolidationIncremental.ps1' '^STATUS: INCREMENTAL APROVADO.*\b28 casos\.' }
        'Benchmark' { Invoke-PerfSuite 'tests/engineering/Measure-TfiM5Perf02.ps1' '^STATUS: PERF02_BENCH_OK Benchmark$' }
        'ExtendedBenchmark' { Invoke-PerfSuite 'tests/engineering/Measure-TfiM5Perf02.ps1' '^STATUS: PERF02_BENCH_OK ExtendedBenchmark$' @('-Extended') }
    }
} finally { Assert-Workspace }
Write-Output ('STATUS: PERF-02 ETAPA CONCLUÍDA {0} ms={1} exit=0 workspace preservado.' -f $Stage,$elapsed.ElapsedMilliseconds)
exit 0
