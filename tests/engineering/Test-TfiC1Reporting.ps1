#requires -Version 5.1
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run,
    [Parameter(Mandatory)][ValidateSet('M7A','M7B')][string]$Stage)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'src/ReportingSynthetic.ps1')
$module=Get-Module TFI.Persistence
$directory=& $module {
    param($lab)
    $base=Get-TfiDbRoot $lab $true
    $reports=Join-Path $base 'reports'
    if (-not (Test-Path -LiteralPath $reports)) { New-TfiPrivateDirectory $reports }
    Assert-TfiPrivateAcl $reports $true
    $evidence=Join-Path $reports ('evidence-'+[guid]::NewGuid().ToString('N'))
    New-TfiPrivateDirectory $evidence
    $evidence
} "$Run-c1"
$node=Get-Command node.exe -ErrorAction SilentlyContinue
$browser=@(
    'C:\Program Files\Google\Chrome\Application\chrome.exe',
    'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $node -or -not $browser) { throw 'TFI_C1_NAVEGADOR_INDISPONIVEL' }
$baseline=Join-Path $root 'docs/design/baselines/TFI-UX-BASELINE-001/TFI_Prototipo_Interativo.html'
$browserTest=Join-Path $PSScriptRoot 'Test-TfiC1Browser.js'
if ($Stage -ceq 'M7A') {
    & $node.Source $browserTest $browser $directory $baseline
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host ("EVIDÊNCIA {0} {1}" -f $Stage,$directory)
    return
}
$entry=Join-Path $root 'src/New-TfiSyntheticReport.ps1'
$source=& $module { param($lab) Join-Path (Get-TfiDbRoot $lab $false) 'tfi.db' } "$Run-c1"
$before=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
$report=& $entry -Name "$Run-c1"
if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -cne $before) { throw 'TFI_C1_DB_ALTERADO' }
if ($report.State -cne 'Available') { throw 'TFI_C1_REPORT_DISPONIBILIDADE' }
. (Join-Path $root 'src/PersistentSynthetic.ps1')

$config=Read-TfiSyntheticFixture 'config/synthetic.example.json'
$config.ScenarioIds=@('SIM-003','SIM-001')
$terms=(Read-TfiSyntheticFixture 'tests/fixtures/attention/profile.v1.json').Terms
$example=(Read-TfiSyntheticFixture 'tests/fixtures/attention/scenarios.v1.json').Cases | Where-Object Id -CEQ 'M3-A02'
$command=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
$read={
    param($cursor,$size)
    $batch=& $command -Configuration $config -Cursor $cursor -BatchSize $size
    foreach ($event in $batch.Events) {
        if ($event.ConversationKind -ceq 'Group') {
            foreach ($field in @('Text','FormalMention','TextStatus','Direction')) { $event.$field=$example.$field }
        }
    }
    $batch
}.GetNewClosure()
$lab="$Run-c1-refresh-"+[guid]::NewGuid().ToString('N').Substring(0,8)
$store=Open-TfiPersistence -Name $lab -Create
try {
    $session=New-TfiSyntheticPersistenceSession $store -SourceConfiguration $config -AdditionalTerms $terms -SourceReader $read
} finally { Close-TfiPersistence $store }
$empty=& $entry -Name $lab
if ($empty.State -cne 'Empty') { throw 'TFI_C1_REPORT_VAZIO' }
$emptyFile=Join-Path $directory 'vazio.html'
[IO.File]::Copy($empty.Path,$emptyFile)

$store=Open-TfiPersistence -Name $lab
try {
    $session=New-TfiSyntheticPersistenceSession $store -SourceConfiguration $config -AdditionalTerms $terms -SourceReader $read
    $null=Invoke-TfiPersistentBatch $session -ProcessedAtUtc '2026-12-02T13:00:00Z' -BatchSize 1
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    $null=Invoke-TfiPersistentBatch $session -ProcessedAtUtc '2026-12-02T13:00:00Z' -BatchSize 1
} finally { Close-TfiPersistence $store }
$partial=& $entry -Name $lab
if ($partial.State -cne 'Partial') { throw 'TFI_C1_REPORT_PARCIAL' }
$partialFile=Join-Path $directory 'parcial.html'
[IO.File]::Copy($partial.Path,$partialFile)
$store=Open-TfiPersistence -Name $lab
try { $null=Invoke-TfiPersistenceProjection $store 'demo-01' } finally { Close-TfiPersistence $store }
$updated=& $entry -Name $lab
if ($updated.Path -cne $empty.Path -or $updated.State -cne 'Available') { throw 'TFI_C1_ATUALIZACAO' }

Import-Module (Join-Path $root 'src/modules/TFI.Reporting/TFI.Reporting.psd1')
$store=Open-TfiPersistence -Name "$Run-c1"
try { $snapshot=Get-TfiSyntheticInsights $store 'demo-01' } finally { Close-TfiPersistence $store }
$payload='</script><img src=https://example.invalid/test onerror=alert(1)> Informação & coração'
$snapshot.Catalog[0].Label=$payload
$snapshot.Rows[0] | Add-Member -NotePropertyName 'RawText' -NotePropertyValue 'TFI_EXCLUIR_CONTEUDO_TESTE'
$html=ConvertTo-TfiReportHtml $snapshot
if ($html.Contains($payload) -or $html.Contains('TFI_EXCLUIR_CONTEUDO_TESTE') -or -not $html.Contains('\u003c/script\u003e')) {
    throw 'TFI_C1_ESCAPE'
}
$poison=Join-Path $directory 'escape.html'
$encoding=[Text.UTF8Encoding]::new($false,$true)
[IO.File]::WriteAllText($poison,$html,$encoding)
$offline=Join-Path $directory 'indisponivel.html'
[IO.File]::WriteAllText($offline,(ConvertTo-TfiReportHtml ([pscustomobject]@{Schema='TFI.Insights/1.0';State='Unavailable'})),$encoding)
& $node.Source $browserTest $browser $directory $baseline $report.Path $updated.Path $emptyFile $partialFile $offline $poison
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host ("EVIDÊNCIA {0} {1}" -f $Stage,$directory)
