#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess) { throw 'TFI_GATE_ENVIRONMENT' }
    if ((git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    $prior='e66d42c049c94d96c2293b0ee1b5b6a02b16d33f'
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('src/MultisourceSynthetic.ps1','src/MultisourceReporting.ps1','src/Start-TfiMultisourceMonitor.ps1','tests/engineering/Test-TfiWave03AResidual.ps1','tests/engineering/Measure-TfiWave03A.ps1','docs/engineering/TFI-WAVE-03A-ACEITE-PARCIAL.md','docs/project/PROJECT-STATUS.md','AGENTS.md','CHANGELOG.md')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    foreach ($path in @($delta | Where-Object { $_ -like '*.ps1' })) {
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha"
    Write-Host 'PRESERVADO: checkpoint anterior 18 verificações; não repetido integralmente.'
    . (Join-Path $root 'src/MultisourceSynthetic.ps1')
    . (Join-Path $root 'src/MultisourceReporting.ps1')
    $script:checks=0
    function Assert-R($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE03_RESIDUAL_FAILED '+$Label) }
        $script:checks++; Write-Host ('APROVADO: '+$Label)
    }
    function Assert-RFault([scriptblock]$Action,[string]$Expected) {
        $caught=$null
        try { $null=& $Action } catch { $caught=$_.Exception.GetBaseException().Message }
        Assert-R ($caught -ceq $Expected) ('falha controlada '+$Expected)
    }
    function New-RConfig {
        $c=Read-TfiSyntheticFixture 'config/supervisor.synthetic.example.json'
        $c.Sources[1].Enabled=$true
        $c.Sources[0].ScenarioIds=@('SIM-001')
        $c.Sources[1].ScenarioIds=@('SIM-003')
        $c.BatchSize=1; $c.PollMilliseconds=100; $c.TimeoutMilliseconds=30000
        $c
    }
    function Get-RDomain($Store,[string]$Instance) {
        $s=Get-TfiSyntheticInsights $Store $Instance
        ConvertTo-Json -InputObject ([pscustomobject]@{Summary=$s.Summary;Rows=$s.Rows;Detail=$s.Detail}) -Depth 12 -Compress
    }
    function Assert-RIntegrity($Store) {
        $ok=& (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection; $true } $Store
        Assert-R ($ok -eq $true) 'integridade e chaves estrangeiras SQLite'
    }

    # Contrastes transacionais e de identidade com apenas uma observação por origem.
    $cfg=New-RConfig
    $cfg.Sources[1].Enabled=$false
    $settings=ConvertTo-TfiSupervisorSettings $cfg
    $lab='wave03-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -MaxBacklog 7 -MaxBatch 1
    try {
        $sources=@(New-TfiSupervisorSessions $store $settings)
        Assert-R ($sources.Count -eq 1 -and $null -eq (Get-TfiPersistenceState $store 'wave03-b')) 'MC01-02 fonte desabilitada não inicializada'
        $cfg.Sources[1].Enabled=$true
        $settings=ConvertTo-TfiSupervisorSettings $cfg
        $sources=@(New-TfiSupervisorSessions $store $settings)
        $a=$sources[0]; $b=$sources[1]
        $time='2026-12-02T13:00:00Z'
        $null=Invoke-TfiPersistentBatch -Session $b.Session -ProcessedAtUtc $time -BatchSize 1
        $null=Invoke-TfiPersistenceProjection $store $b.Entry.InstanceId -Limit 1
        $baselineB=Get-RDomain $store $b.Entry.InstanceId
        $start=Get-TfiPersistenceState $store $a.Entry.InstanceId
        $req=New-TfiSupervisorRequest $a $start 1
        $adapter=Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1'
        $reply=& $script:TfiAcquisitionWorker $adapter (ConvertTo-Json -InputObject $req -Depth 8 -Compress)
        $a.Sequence++
        Assert-RFault { Complete-TfiSupervisorAcquisition $store $a $settings $req $reply } 'TFI_MULTI_STALE'
        Assert-R ((Get-TfiPersistenceState $store $a.Entry.InstanceId).confirmed -eq 0) 'MC02-04 lote obsoleto não escrito'
        Assert-RFault { Invoke-TfiPersistentBatch -Session $a.Session -ProcessedAtUtc $time -BatchSize 1 -Fault BeforeCommit } 'TFI_DB_CRITICAL_BEFORE_COMMIT'
        $after=Get-TfiPersistenceState $store $a.Entry.InstanceId
        Assert-R ($after.cursor -ceq $start.cursor -and $after.confirmed -eq 0) 'MC02-06 rollback crítico mantém cursor'
        Assert-RFault { Invoke-TfiPersistentBatch -Session $a.Session -ProcessedAtUtc $time -BatchSize 1 -Fault AfterCommit } 'TFI_DB_CRITICAL_AFTER_COMMIT'
        $after=Get-TfiPersistenceState $store $a.Entry.InstanceId
        Assert-R ($after.cursor -cne $start.cursor -and $after.confirmed -eq 1 -and $after.projected -eq 0) 'MC02-06 commit durável após falha'
        Assert-R (-not (Test-TfiSupervisorCredit $store 6 1)) 'MC02-05 fila confirmada mais reservas excede crédito global'
        Assert-R (Test-TfiSupervisorCredit $store 5 1) 'MC02-05 crédito no limite aceito'
        Assert-RFault { Invoke-TfiPersistenceProjection $store $a.Entry.InstanceId -Limit 1 -Fault BeforeCommit } 'TFI_DB_PROJECTION_BEFORE_COMMIT'
        Assert-R ((Get-TfiPersistenceState $store $a.Entry.InstanceId).projected -eq 0) 'MC02-07 rollback de projeção'
        Assert-RFault { Invoke-TfiPersistenceProjection $store $a.Entry.InstanceId -Limit 1 -Fault AfterCommit } 'TFI_DB_PROJECTION_AFTER_COMMIT'
        $drain=Invoke-TfiPersistenceProjection $store $a.Entry.InstanceId -Limit 1
        Assert-R ($drain.Processed -eq 0 -and $drain.Projected -eq 1) 'MC02-07 retomada de projeção idempotente'
        $again=Invoke-TfiPersistentBatch -Session $a.Session -ProcessedAtUtc $time -BatchSize 1
        Assert-R ($again.Complete -and $again.Observations -eq 0 -and $again.Confirmed -eq 1) 'MC02-06 retomada sem reaplicar lote confirmado'
        Assert-R ((Get-RDomain $store $b.Entry.InstanceId) -ceq $baselineB) 'MC01-04/MC02-07 partição B preservada durante falhas em A'
        $cfg.Sources[0].FromUtc='2026-12-02T12:00:01Z'
        $changed=ConvertTo-TfiSupervisorSettings $cfg
        Assert-RFault { @(New-TfiSupervisorSessions $store $changed) } 'TFI_MULTI_INITIAL_BOUNDARY'
        Assert-RIntegrity $store
    } finally { Close-TfiPersistence $store }

    # Indisponibilidade real do catálogo sintético; B deve concluir, A não avança.
    $cfg=New-RConfig
    $cfg.Mode='Concurrent'; $cfg.MaxFailures=2
    $cfg.Sources[0].ScenarioIds=@('SIM-022')
    $settings=ConvertTo-TfiSupervisorSettings $cfg
    $lab='wave03-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -MaxBatch 1
    try {
        $run=Invoke-TfiSupervisor $store $settings 150
        $a=$run.Sources[0];$b=$run.Sources[1]
        Assert-R ($a.Critical -eq 0 -and $a.Availability -ceq 'Unavailable' -and $a.Coverage -ceq 'Unavailable' -and $a.Failures -eq 2 -and $a.LastFailure -ceq 'Unavailable') 'MC02-03 indisponibilidade e retry limitado'
        Assert-R ((Get-TfiPersistenceState $store $a.Instance).cursor -ceq '' -and $b.Complete -and $b.Critical -eq 1 -and $b.Backlog -eq 0) 'MC02-03 cursor A preservado e progresso B'
        Assert-R ($b.Latency.Acquisition.Count -eq 1 -and $b.Latency.Commit.Count -eq 1 -and $b.Latency.Projection.Count -eq 1 -and $run.Throughput -gt 0) 'MC03-05 contadores e amostras por etapa'
        $report=Write-TfiMultisourceReport $store $lab $run
        $html=[IO.File]::ReadAllText($report)
        Assert-R ($html.Contains('Todas as fontes') -and $html.Contains('Unavailable') -and $html.Contains('wave03-a') -and $html.Contains('wave03-b') -and $html.Contains('sandbox="allow-scripts"')) 'MC03-01/02 estrutura de HTML e estados explícitos (não é ensaio browser)'
        Assert-RIntegrity $store
    } finally { Close-TfiPersistence $store }

    # Timeout sintético: testar a saída tardia sem substituir o slot reservado.
    $cfg=New-RConfig
    $cfg.Mode='Concurrent';$cfg.MaxFailures=1;$cfg.TimeoutMilliseconds=3000
    $cfg.Sources[0].DelayMilliseconds=7000
    $settings=ConvertTo-TfiSupervisorSettings $cfg
    $lab='wave03-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -MaxBatch 1
    try {
        $run=Invoke-TfiSupervisor $store $settings 200
        $a=$run.Sources[0];$b=$run.Sources[1]
        Assert-R ($a.Timeouts -eq 1 -and $a.Quarantines -eq 1 -and $a.LateReturns -eq 1 -and $a.Critical -eq 0) 'MC02-08 quarentena e retorno tardio sem escrita'
        Assert-R ($b.Complete -and $b.Critical -eq 1 -and $run.PeakSlots -eq 2 -and $run.PeakCredits -eq 2) 'MC02-08 fonte B conclui dentro dos limites'
        $cfg.Sources[0].DelayMilliseconds=0
        $cfg.TimeoutMilliseconds=30000
        $settings=ConvertTo-TfiSupervisorSettings $cfg
        $run=Invoke-TfiSupervisor $store $settings 200
        Assert-R (@($run.Sources | Where-Object { -not $_.Complete -or $_.Critical -ne 1 -or $_.Backlog -ne 0 }).Count -eq 0) 'MC02-08 retomada de A sem duplicação de B'
        Assert-RIntegrity $store
    } finally { Close-TfiPersistence $store }

    # Publicação acessória: erro do callback não interrompe a aquisição.
    $cfg=New-RConfig
    $cfg.Mode='Concurrent';$cfg.Sources[0].DelayMilliseconds=300
    $settings=ConvertTo-TfiSupervisorSettings $cfg
    $lab='wave03-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -MaxBatch 1
    try {
        $run=Invoke-TfiSupervisor $store $settings 1 -Publish { param($snapshot) throw 'TFI_TEST_REPORT_FAILURE' }
        Assert-R ($run.Resources.ReportFailures -eq 1 -and @($run.Sources | Where-Object { $_.Critical -ne 0 }).Count -eq 0) 'MC02-09/MC03-06 parada com publicação falha e sem confirmar lote pendente'
        $run=Invoke-TfiSupervisor $store $settings 200
        Assert-R (@($run.Sources | Where-Object { -not $_.Complete -or $_.Critical -ne 1 -or $_.Backlog -ne 0 }).Count -eq 0) 'MC02-09 reinício após parada'
        $reportCommand=Get-Command Write-TfiMultisourceReport
        $publisher={ param($snapshot) & $reportCommand $store $lab $snapshot }.GetNewClosure()
        $run=Invoke-TfiSupervisor $store $settings 200 -Publish $publisher
        Assert-R ($run.Resources.ReportPublications -ge 1 -and $run.Resources.ReportFailures -eq 0) 'MC03-06 publicação durante supervisor'
        Assert-RIntegrity $store
    } finally { Close-TfiPersistence $store }
    Assert-R (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "WAVE03_RESIDUAL_OK checks=$script:checks SHA=$ExpectedSha"
} finally { Pop-Location }
