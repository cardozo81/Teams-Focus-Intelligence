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
    $paths=@('Start-TFI.ps1','src/MultisourceSynthetic.ps1','src/MultisourceReporting.ps1','src/Start-TfiMultisourceMonitor.ps1','tests/engineering/Test-TfiWave03A.ps1')
    foreach ($path in $paths) {
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
    }
    . (Join-Path $root 'src/MultisourceSynthetic.ps1')
    . (Join-Path $root 'src/MultisourceReporting.ps1')
    function Assert-Wave03($Condition,[string]$Label) { if (-not $Condition) { throw ('WAVE03_FAILED '+$Label) }; Write-Host ('APROVADO: '+$Label) }
    $cfg=Read-TfiSyntheticFixture 'config/supervisor.synthetic.example.json'
    $cfg.Sources[1].Enabled=$true
    $cfg.Sources[0].ScenarioIds=@('SIM-001','SIM-003','SIM-016','SIM-017','SIM-018')
    $cfg.Sources[1].ScenarioIds=@('SIM-001','SIM-003','SIM-016','SIM-017','SIM-018')
    $cfg.Sources[1].ProductProfile=$cfg.Sources[0].ProductProfile
    $cfg.BatchSize=3
    $bad=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $cfg -Depth 8)
    $bad.Sources[1].InstanceId=$bad.Sources[0].InstanceId.ToUpperInvariant()
    $rejected=$false
    try { $null=ConvertTo-TfiSupervisorSettings $bad } catch { $rejected=$true }
    Assert-Wave03 $rejected 'MC01-02 cadastro com colisão de caixa'
    # Fixture de colisão literal: o adaptador normal inclui a instância no fingerprint.
    # Substituir apenas o fingerprint nos três IDs, preservando identidade de fonte e cursor.
    $collisionLab='wave03-'+[guid]::NewGuid().ToString('N')
    $collisionStore=Open-TfiPersistence -Name $collisionLab -Create
    try {
        foreach ($entry in $cfg.Sources) {
            $sourceCfg=New-TfiSupervisorSourceConfiguration $entry
            $sourceCfg.ScenarioIds=@('SIM-003','SIM-016','SIM-017','SIM-018')
            $command=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
            $reader={
                param($Cursor,$Size)
                $batch=& $command -Configuration $sourceCfg -Cursor $Cursor -BatchSize $Size
                foreach ($event in $batch.Events) {
                    foreach ($field in @('EventId','DeliveryId','ConversationId')) {
                        $event.$field=$event.$field -creplace '[a-f0-9]{64}',('a'*64)
                    }
                }
                $batch
            }.GetNewClosure()
            $session=New-TfiSyntheticPersistenceSession -Store $collisionStore -SourceConfiguration $sourceCfg -SourceReader $reader
            $batchResult=Invoke-TfiPersistentBatch -Session $session -ProcessedAtUtc '2026-12-02T13:00:00Z' -BatchSize 7
            $null=Invoke-TfiPersistenceProjection $collisionStore $entry.InstanceId
            Assert-Wave03 ($batchResult.Confirmed -eq 7) 'MC01-03 sete observações na partição de colisão'
        }
        $counts=& (Get-Module TFI.Persistence) {
            param($s)
            $sql='SELECT count(*) FROM logical_event a JOIN logical_event b ON a.event=b.event AND a.instance<b.instance'
            $events=Invoke-TfiSql $s.Connection $sql @{} Scalar
            $sql='SELECT count(*) FROM delivery a JOIN delivery b ON a.delivery=b.delivery AND a.instance<b.instance'
            $deliveries=Invoke-TfiSql $s.Connection $sql @{} Scalar
            $sql='SELECT count(*) FROM revision a JOIN revision b ON a.conversation=b.conversation AND a.event=b.event AND a.revision=b.revision AND a.instance<b.instance'
            $conversations=Invoke-TfiSql $s.Connection $sql @{} Scalar
            [pscustomobject]@{Events=$events;Deliveries=$deliveries;Conversations=$conversations}
        } $collisionStore
        Assert-Wave03 ($counts.Events -eq 4 -and $counts.Deliveries -eq 6 -and $counts.Conversations -eq 6) 'MC01-03 IDs literais iguais persistem em partições distintas'
    } finally { Close-TfiPersistence $collisionStore }
    $cfg.Sources[0].DelayMilliseconds=250
    $cfg.Sources[1].DelayMilliseconds=250
    $cfg.TimeoutMilliseconds=30000
    $results=@(foreach ($mode in @('Sequential','Concurrent')) {
        $cfg.Mode=$mode
        $settings=ConvertTo-TfiSupervisorSettings $cfg
        $lab='wave03-'+[guid]::NewGuid().ToString('N')
        $store=Open-TfiPersistence -Name $lab -Create -MaxBacklog $settings.MaxBacklog -MaxBatch $settings.BatchSize
        try {
            $run=Invoke-TfiSupervisor $store $settings 200
            Assert-Wave03 (@($run.Sources | Where-Object { -not $_.Complete -or $_.Backlog -ne 0 -or $_.Critical -ne 8 }).Count -eq 0) "$mode conclusão e fronteiras 8 por origem"
            Assert-Wave03 ($run.PeakSlots -le $settings.Workers -and $run.PeakCredits -le $settings.Workers*$settings.BatchSize) "$mode limites de slots e créditos"
            if ($mode -ceq 'Concurrent') {
                Assert-Wave03 ($run.PeakSlots -eq 2) 'MC02-01 dois slots admitidos'
                $a=$run.Sources[0]; $b=$run.Sources[1]
                Assert-Wave03 ([Math]::Max($a.FirstStartTick,$b.FirstStartTick) -lt [Math]::Min($a.FirstEndTick,$b.FirstEndTick)) 'MC02-01 sobreposição temporal da primeira aquisição'
            }
            $report=Write-TfiMultisourceReport $store $lab $run
            Assert-Wave03 ([IO.File]::Exists($report)) "$mode publicação HTML"
            $state=@(foreach ($source in $run.Sources) {
                $s=Get-TfiSyntheticInsights $store $source.Instance
                [pscustomobject]@{Instance=$source.Instance;Summary=$s.Summary;Rows=$s.Rows;Detail=$s.Detail}
            })
            $integrity=& (Get-Module TFI.Persistence) { param($db) Invoke-TfiSql $db.Connection 'PRAGMA integrity_check' @{} Scalar } $store
            Assert-Wave03 ($integrity -ceq 'ok') "$mode integridade SQLite"
            $before=@($run.Sources | ForEach-Object { $_.Critical })
            $resume=Invoke-TfiSupervisor $store $settings 200
            Assert-Wave03 ((@($resume.Sources | ForEach-Object { $_.Critical }) -join ',') -ceq ($before -join ',')) "$mode retomada sem novas observações"
            Write-Host ('WAVE03_RUN '+(ConvertTo-Json -InputObject $run -Depth 5 -Compress))
            [pscustomobject]@{Mode=$mode;Domain=(ConvertTo-Json -InputObject $state -Depth 12 -Compress);Report=$report}
        } finally { Close-TfiPersistence $store }
    })
    Assert-Wave03 ($results[0].Domain -ceq $results[1].Domain) 'MC01/02 equivalência canônica por origem entre modos'
    Assert-Wave03 (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host ('WAVE03_CHECKPOINT_OK '+$ExpectedSha)
    Write-Host ('Relatório concorrente: '+$results[1].Report)
} finally { Pop-Location }
