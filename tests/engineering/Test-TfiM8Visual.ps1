#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\Am8-[A-Za-z0-9][A-Za-z0-9_-]{0,59}\z')][string]$Lab)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'src/ReportingSynthetic.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Reporting/TFI.Reporting.psd1') -ErrorAction Stop
$baseline=Join-Path $root 'docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html'
if ((Get-Item -LiteralPath $baseline).Length -ne 268305 -or (Get-FileHash -LiteralPath $baseline -Algorithm SHA256).Hash -ine 'af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938') { throw 'TFI_UX10_BASELINE' }
$node=Get-Command node.exe -CommandType Application -ErrorAction Stop
$browser=@('C:\Program Files\Google\Chrome\Application\chrome.exe',
    'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe') | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $browser) { throw 'TFI_UX10_BROWSER' }
# Reutilizar somente leitura do corpus já aprovado; não regenerar nem substituir seu relatório.
$store=Open-TfiPersistence -Name $Lab -ReadOnly
try {
    $snapshot=Get-TfiSyntheticInsights $store 'demo-01'
    if ($snapshot.State -cne 'Available' -or $snapshot.Frontier.Critical -ne 37 -or
        $snapshot.Frontier.Analytical -ne 37 -or $snapshot.Frontier.Backlog -ne 0) { throw 'TFI_UX10_CORPUS' }
} finally { Close-TfiPersistence $store }
$name='m8-ux10-'+[guid]::NewGuid().ToString('N').Substring(0,16)
$first=& (Join-Path $root 'Start-TFI.ps1') -Name $name -MaxPolls 2
if ($first.Critical -ne 14 -or $first.Analytical -ne 14 -or $first.Backlog -ne 0 -or $first.ReportState -cne 'Available') { throw 'TFI_UX10_NATIVE_SAMPLE' }
$directory=& (Get-Module TFI.Persistence) {
    param($lab)
    $reports=Join-Path (Get-TfiDbRoot $lab $false) 'reports'
    Assert-TfiPrivateAcl $reports $true
    $evidence=Join-Path $reports ('evidence-'+[guid]::NewGuid().ToString('N'))
    New-TfiPrivateDirectory $evidence
    $evidence
} $name
$utf8=[Text.UTF8Encoding]::new($false,$true)
$report=Join-Path $directory 'operacional.html'
[IO.File]::WriteAllText($report,(ConvertTo-TfiReportHtml $snapshot),$utf8)
# Fixture de apresentação, deliberadamente descontínua. Não gravar observações no banco.
$total=$snapshot.Rows | Where-Object Metric -CEQ 'REV_CLASSIFIED_COUNT' | Select-Object -First 1
if ($null -eq $total -or $total.Day -cne '2026-12-02' -or $total.Value -ne 35) { throw 'TFI_UX10_FIXTURE' }
$extra=@(foreach ($day in @(3,6,7)) {
    $row=$total.PSObject.Copy()
    $row.Day=('2026-12-{0:00}' -f $day)
    $row.StartUtc=$row.Day+'T03:00:00.0000000Z'
    $row.EndUtc=('2026-12-{0:00}T03:00:00.0000000Z' -f ($day+1))
    $row
})
$fixture=$snapshot.PSObject.Copy()
$fixture.Rows=$snapshot.Rows+$extra
$gap=Join-Path $directory 'fixture-hiato.html'
[IO.File]::WriteAllText($gap,(ConvertTo-TfiReportHtml $fixture),$utf8)
# O relatório de duas rodadas tem amostra nativa e refresh ativo; sem copiar dados externos.
$refreshFile=Join-Path $directory 'amostra-nativa.html'
[IO.File]::Copy($first.ReportPath,$refreshFile)
& $node.Source (Join-Path $PSScriptRoot 'Test-TfiC1Browser.js') $browser $directory UX10 $report $baseline $gap $refreshFile
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host ('EVIDÊNCIA VISUAL: '+$directory)
Write-Host 'TFI_M8_VISUAL_OK; capturas e verificacoes automatizadas; aceite visual humano pendente'
