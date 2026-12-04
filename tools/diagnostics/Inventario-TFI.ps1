#requires -Version 5.1
# TFI-REAL-01B — inventário mínimo; candidato de teste, não produção.
[CmdletBinding()]
param(
    [switch]$Autorizado,
    [switch]$IncluirTeams,
    [switch]$IncluirSQLite
)

if (-not $Autorizado) {
    Write-Output 'TFI_REAL01B BLOQUEADO: autorização específica necessária.'
    return
}
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Output 'TFI_REAL01B BLOQUEADO: modo de linguagem diferente de FullLanguage. Consultar TI.'
    return
}

$ErrorActionPreference = 'Stop'
$r = [ordered]@{
    Schema = 'TFI-REAL-01B-INVENTARIO-1'
    Estado = 'PENDENTE'
    Etapa = 'Runtime'
    WindowsVersao = 'DESCONHECIDO'
    WindowsBuild = 'DESCONHECIDO'
    SO64Bits = 'DESCONHECIDO'
    PS64Bits = 'DESCONHECIDO'
    PSArquitetura = 'DESCONHECIDO'
    PSVersao = 'DESCONHECIDO'
    PSEdicao = 'DESCONHECIDO'
    DotNetRelease = 'DESCONHECIDO'
    PoliticaEfetiva = 'DESCONHECIDO'
    ModoLinguagem = 'FullLanguage'
    TeamsMSIXVersoes = 'NAO_CONSULTADO'
    SQLiteDLLPresente = 'NAO_CONSULTADO'
    PoliticasEPermissoesGraph = 'CONSULTAR_TI'
    CompatibilidadeOperacional = 'NAO_VALIDADA'
}
try {
    $r.PSVersao = $PSVersionTable.PSVersion.ToString()
    $r.PSEdicao = [string]$PSVersionTable.PSEdition
    $r.SO64Bits = [Environment]::Is64BitOperatingSystem
    $r.PS64Bits = [Environment]::Is64BitProcess
    if ($env:PROCESSOR_ARCHITECTURE -in @('AMD64','ARM64','x86','ARM')) {
        $r.PSArquitetura = $env:PROCESSOR_ARCHITECTURE
    }
    if ($r.PSEdicao -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not $r.PS64Bits) {
        throw 'RUNTIME_FORA_DO_ESCOPO'
    }
    $r.Etapa = 'Politica'
    $r.PoliticaEfetiva = [string](Get-ExecutionPolicy -ErrorAction Stop)
    $r.Etapa = 'Windows'
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -Property Version,BuildNumber -ErrorAction Stop
    if ([string]$os.Version -notmatch '^\d+\.\d+\.\d+(\.\d+)?$' -or
        [string]$os.BuildNumber -notmatch '^\d+$') { throw 'VERSAO_INVALIDA' }
    $r.WindowsVersao = [string]$os.Version
    $r.WindowsBuild = [string]$os.BuildNumber
    $r.Etapa = 'DotNet'
    $release = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release -ErrorAction Stop).Release
    if ([string]$release -notmatch '^\d+$') { throw 'RELEASE_INVALIDO' }
    $r.DotNetRelease = [int]$release
    if ($IncluirTeams) {
        $r.Etapa = 'TeamsMSIX'
        $versions = @(Get-AppxPackage -Name MSTeams -ErrorAction Stop | ForEach-Object { [string]$_.Version } | Sort-Object -Unique)
        foreach ($v in $versions) {
            if ($v -notmatch '^\d+\.\d+\.\d+\.\d+$') { throw 'VERSAO_INVALIDA' }
        }
        if ($versions.Count -gt 0) { $r.TeamsMSIXVersoes = $versions -join ';' }
        else { $r.TeamsMSIXVersoes = 'NAO_LOCALIZADO_NO_USUARIO_ATUAL' }
    }
    if ($IncluirSQLite) {
        $r.Etapa = 'SQLitePresenca'
        $dll = Join-Path -Path ([Environment]::SystemDirectory) -ChildPath 'winsqlite3.dll'
        $r.SQLiteDLLPresente = Test-Path -LiteralPath $dll -PathType Leaf -ErrorAction Stop
    }
    $r.Etapa = 'Fim'
    $r.Estado = 'INVENTARIO_EXECUTADO'
}
catch {
    # Não publicar exceção, caminhos, identidade ou detalhes de políticas.
    $r.Estado = 'INTERROMPIDO_CONSULTAR_TI'
}
Write-Output 'TFI_REAL01B_INICIO'
$r | ConvertTo-Json -Depth 3
Write-Output 'TFI_REAL01B_FIM'
