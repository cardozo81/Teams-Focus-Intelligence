#requires -Version 5.1
[CmdletBinding()]
param([ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run=[guid]::NewGuid().ToString('N').Substring(0,16))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$name='m8-'+$Run
$start=Join-Path $root 'Start-TFI.ps1'
$entry=Join-Path $root 'src/New-TfiSyntheticReport.ps1'
$node=Get-Command node.exe -ErrorAction SilentlyContinue
$browser=@('C:\Program Files\Google\Chrome\Application\chrome.exe',
    'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe') | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $node -or -not $browser) { throw 'TFI_M8_BROWSER_UNAVAILABLE' }
# Manter a mesma instância do módulo no processo entre as aberturas C1/M8.
Import-Module (Join-Path $root 'src/modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
$first=& $start -Name $name -MaxPolls 1
if ($first.Critical -ne 7 -or $first.Analytical -ne 7 -or $first.ReportState -cne 'Available') { throw 'TFI_M8_REFRESH_FIRST' }
# Arquivos próprios de laboratório exclusivo; preservar parâmetros de outros usuários.
$bytes=[IO.File]::ReadAllBytes($first.SettingsPath)
$utf8=[Text.UTF8Encoding]::new($false,$true)
$settings=ConvertFrom-Json -InputObject ($utf8.GetString($bytes))
$settings.ReportSeconds=5
[IO.File]::WriteAllText($first.SettingsPath,(ConvertTo-Json -InputObject $settings -Depth 3),$utf8)
# Guardar variante manual na raiz de relatórios própria, sem sobrescrever report.html durante teste.
$manual=& $entry -Name $name
$directory=Join-Path (Split-Path $manual.Path -Parent) ('evidence-'+[guid]::NewGuid().ToString('N'))
$directory=& (Get-Module TFI.Persistence) {
    param($lab,$target)
    $reports=Join-Path (Get-TfiDbRoot $lab $false) 'reports'
    Assert-TfiPrivateAcl $reports $true
    if ((Split-Path $target -Parent) -ine $reports) { throw 'TFI_M8_REFRESH_ROOT' }
    New-TfiPrivateDirectory $target
    $target
} $name $directory
$manualFile=Join-Path $directory 'manual.html'
[IO.File]::Copy($manual.Path,$manualFile)
$report=& $entry -Name $name -RefreshSeconds 5
$exe=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
& $node.Source (Join-Path $PSScriptRoot 'Test-TfiC1Browser.js') $browser $directory M8D $report.Path $exe $start $name $manualFile
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "TFI_M8_REFRESH_OK laboratório=$name"
