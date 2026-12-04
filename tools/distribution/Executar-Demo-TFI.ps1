#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Validar','Demonstrar')][string]$Modo='Validar',
    [ValidatePattern('\Am8-portatil-[A-Za-z0-9][A-Za-z0-9_-]{0,40}\z')][string]$Name='m8-portatil-demo',
    [ValidateRange(0,1000)][int]$MaxPolls=0,
    [switch]$Autorizado
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if (-not $Autorizado) { throw 'TFI_SINT_GATE_AUTORIZACAO' }
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'TFI_SINT_GATE_RUNTIME' }
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'TFI_SINT_GATE_ELEVACAO' }
if (@(Get-Module -Name 'TFI.*','Microsoft.Graph*').Count -ne 0) { throw 'TFI_SINT_GATE_SESSAO' }
$root=[IO.DirectoryInfo]::new($PSScriptRoot)
if ([IO.DriveInfo]::new($root.Root.FullName).DriveType -ne 'Fixed') { throw 'TFI_SINT_CAMINHO' }
for ($a=$root;$null -ne $a;$a=$a.Parent) {
    if (-not $a.Exists -or ($a.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'TFI_SINT_CAMINHO' }
}
$pending=New-Object 'System.Collections.Generic.Stack[System.IO.DirectoryInfo]'
$pending.Push($root)
$actual=@{}
while ($pending.Count -gt 0) {
    foreach ($item in $pending.Pop().EnumerateFileSystemInfos()) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_SINT_CAMINHO' }
        if ($item -is [IO.DirectoryInfo]) { $pending.Push($item) }
        else {
            $rel=$item.FullName.Substring($root.FullName.Length+1).Replace('\','/')
            $actual.Add($rel,$item.FullName)
        }
    }
}
if ($actual.Count -ne 66 -or -not $actual.ContainsKey('MANIFESTO-SINTETICO.json')) { throw 'TFI_SINT_MANIFESTO' }
$utf8=[Text.UTF8Encoding]::new($false,$true)
$m=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($actual['MANIFESTO-SINTETICO.json'],$utf8))
if ($m.Schema -cne 'TFI-SINT-PORTATIL-1' -or $m.SourceCommit -cne '6a7c6c01a10695094d0a0bd3b4f415b906f10812' -or $m.SourceTree -cne '3db309518c351908c04776a8fe89ea35858f5ae4' -or @($m.Files).Count -ne 65) { throw 'TFI_SINT_MANIFESTO' }
$actual.Remove('MANIFESTO-SINTETICO.json')
$parserCount=0
foreach ($entry in $m.Files) {
    if (-not $actual.ContainsKey([string]$entry.Path) -or [string]$entry.SHA256 -notmatch '\A[0-9A-Fa-f]{64}\z') { throw 'TFI_SINT_MANIFESTO' }
    $path=$actual[[string]$entry.Path]
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $entry.SHA256) { throw 'TFI_SINT_HASH' }
    if ($path -match '\.(ps1|psm1|psd1)$') {
        $bytes=[IO.File]::ReadAllBytes($path)
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_SINT_ENCODING' }
        $null=$utf8.GetString($bytes,3,$bytes.Length-3)
        $tokens=$null; $errors=$null
        $null=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
        if (@($errors).Count -ne 0) { throw 'TFI_SINT_PARSER' }
        $parserCount++
    }
    $actual.Remove([string]$entry.Path)
}
if ($actual.Count -ne 0 -or $parserCount -ne 44) { throw 'TFI_SINT_MANIFESTO' }
$config=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root.FullName 'config/application.example.json'),$utf8))
if ($config.SourceMode -cne 'Synthetic' -or $config.AiEnabled -isnot [bool] -or $config.AiEnabled -or $config.RealCollectionEnabled -isnot [bool] -or $config.RealCollectionEnabled) { throw 'TFI_SINT_GATE_FONTE' }
Write-Host ('TFI_SINT_INTEGRIDADE_OK arquivos=65 parser='+$parserCount+'; fonte=Synthetic; IA=Disabled; real=Disabled')
if ($Modo -ceq 'Validar') { return }
Write-Host 'TFI | DEMONSTRACAO SINTETICA | SEM MENSAGENS REAIS | SEM IA'
# Reconhecer exclusivamente lacunas deliberadas do catálogo fictício.
$result=& (Join-Path $root.FullName 'Start-TFI.ps1') -Name $Name -AcknowledgeSyntheticGap -MaxPolls $MaxPolls
$result
if ($result.Completed -and $result.State -ceq 'Completed' -and $result.Critical -eq 37 -and $result.Analytical -eq 37 -and $result.Backlog -eq 0 -and $result.ReportState -ceq 'Available') {
    Write-Host 'TFI_SINT_DEMO_OK observacoes=37 fila=0 relatorio=Available; sem coleta real'
} else {
    Write-Host 'TFI_SINT_DEMO_PARCIAL; avaliar estado e fronteiras; sem homologacao'
}
