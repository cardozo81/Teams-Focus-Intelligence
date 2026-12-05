#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    $base='1593c1898703a3616a656cc82b43ace954b69b44'
    git merge-base --is-ancestor $base HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $base HEAD)
    $allowed=@('Start-TFI.ps1','AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/project/ROADMAP.md','docs/engineering/TFI-WAVE-04A.md','contracts/outlook/v1/README.md',
        'config/multichannel.synthetic.example.json','synthetic-data/outlook/corpus.v1.json','src/OutlookSynthetic.ps1','src/MultichannelSynthetic.ps1','src/MultichannelReporting.ps1','src/Start-TfiMultichannelMonitor.ps1',
        'src/modules/TFI.Persistence/Storage.ps1','src/modules/TFI.Persistence/Lifecycle.ps1','src/modules/TFI.Persistence/migrations/003.sql','tests/engineering/Test-TfiWave04A.ps1')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    foreach ($path in @($delta | Where-Object { $_ -like '*.ps1' })) {
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $path))
        if ($bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_GATE_ENCODING' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha"
    Write-Host 'PRESERVADO: motores Teams, contratos v1 e migrations 001/002; contrastes focais de entrada/persistência.'
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    $script:checks=0
    function Assert-W4($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE04_FAILED '+$Label) }
        $script:checks++; Write-Host ('APROVADO: '+$Label)
    }
    function Assert-W4Fault([scriptblock]$Action,[string]$Expected) {
        $caught=$null
        try { $null=& $Action } catch { $caught=$_.Exception.GetBaseException().Message }
        Assert-W4 ($caught -ceq $Expected) ('recusa '+$Expected)
    }
    function Assert-W4Integrity($Store) {
        & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $Store
        Assert-W4 $true 'integridade SQLite e chaves estrangeiras'
    }
    $fixture=Read-TfiSyntheticFixture 'synthetic-data/outlook/corpus.v1.json'
    $corpus=Get-TfiOutlookCorpus
    Assert-W4 ($corpus.Events.Count -eq 19) 'corpus fechado de 19 observações'
    $matrix=@{}
    for ($i=0;$i -lt $corpus.Events.Count;$i++) {
        $expected=$fixture.Events[$i]
        $event=$corpus.Events[$i]
        $actual=Get-TfiOutlookDecision $event
        Assert-W4 ($actual.Category -ceq $expected.ExpectedCategory -and $actual.Priority -ceq $expected.ExpectedPriority -and $actual.Attention -ceq $expected.ExpectedAttention) ('semântica '+$i+' '+$event.DeliveryId)
        $key=$expected.ExpectedCategory+'|'+$actual.Category
        if (-not $matrix.ContainsKey($key)) { $matrix[$key]=0 }
        $matrix[$key]++
    }
    Write-Host ('WAVE04_CONFUSION '+(ConvertTo-Json -InputObject $matrix -Compress))
    $cfg=Read-TfiSyntheticFixture 'config/multichannel.synthetic.example.json'
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    Assert-W4 (-not $settings.Outlook.Enabled) 'Outlook desabilitado no exemplo padrão'
    $cfg.Outlook.Enabled=$true
    $bad=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $cfg -Depth 8 -Compress)
    $bad.Outlook.InstanceId=$bad.Teams.InstanceId.ToUpperInvariant()
    Assert-W4Fault { ConvertTo-TfiMultichannelSettings $bad } 'TFI_MC_CONFIG'
    $settings=ConvertTo-TfiMultichannelSettings $cfg

    # Um laboratório schema 2 permanece schema 2; recusar migração implícita.
    $oldName='wave04-'+[guid]::NewGuid().ToString('N')
    $old=Open-TfiPersistence -Name $oldName -Create
    try { Assert-W4 ((Get-TfiPersistenceDiagnostics $old).Schema -eq 2) 'schema 2 permanece padrão' }
    finally { Close-TfiPersistence $old }
    Assert-W4Fault { Open-TfiPersistence -Name $oldName -Create -Multichannel } 'TFI_DB_MULTI_NEW_LAB_REQUIRED'
    $old=Open-TfiPersistence -Name $oldName -ReadOnly
    try { Assert-W4 ((Get-TfiPersistenceDiagnostics $old).Schema -eq 2) 'schema 2 intacto após recusa' }
    finally { Close-TfiPersistence $old }

    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch $settings.BatchSize -MaxBacklog $settings.MaxBacklog
    try {
        Assert-W4 ((Get-TfiPersistenceDiagnostics $store).Schema -eq 3) 'schema 3 opt-in em novo laboratório'
        $out=New-TfiOutlookSession $store $settings.Outlook
        $initial=Get-TfiOutlookState $out
        $unavailable=Invoke-TfiOutlookBatch $out 1 -Unavailable
        $state=Get-TfiOutlookState $out
        Assert-W4 ($unavailable.State -ceq 'Unavailable' -and $state.position -eq 0 -and $state.confirmed -eq 0 -and $state.availability -ceq 'Unavailable') 'indisponibilidade não avança cursor'
        Assert-W4Fault { Invoke-TfiOutlookBatch $out 1 -Fault BeforeCommit } 'TFI_OUT_BEFORE_COMMIT'
        $state=Get-TfiOutlookState $out
        Assert-W4 ($state.position -eq 0 -and $state.confirmed -eq 0) 'rollback preserva fronteira Outlook'
        Assert-W4Fault { Invoke-TfiOutlookBatch $out 1 -Fault AfterCommit } 'TFI_OUT_AFTER_COMMIT'
        $state=Get-TfiOutlookState $out
        Assert-W4 ($state.position -eq 1 -and $state.confirmed -eq 1 -and $state.availability -ceq 'Available') 'commit confirmado recuperável'
        $run=Invoke-TfiMultichannel $store $settings 100
        Assert-W4 ($run.TeamsComplete -and $run.OutlookComplete -and $run.Teams.Frontier.Critical -eq 8 -and $run.Teams.Frontier.Analytical -eq 8 -and $run.Teams.Frontier.Backlog -eq 0) 'aplicação única: Teams concluído sem perda'
        $s=$run.Outlook.Summary
        Assert-W4 ($s.Observations -eq 19 -and $s.Deliveries -eq 18 -and $s.Identities -eq 13 -and $s.Revisions -eq 17 -and $s.CurrentMessages -eq 12) 'reconciliação Outlook: observações/entregas/identidades/revisões/estoque'
        $d=@{};foreach ($row in $run.Outlook.Dispositions) { $d[$row.disposition]=$row.value }
        Assert-W4 ($d.Accepted -eq 12 -and $d.Correction -eq 3 -and $d.Duplicate -eq 1 -and $d.Replay -eq 1 -and $d.OrphanRevision -eq 1 -and $d.LateRevision -eq 1) 'disposições reconciliadas'
        $history=($run.Outlook.Rows | Where-Object basis -CEQ 'History' | Measure-Object value -Sum).Sum
        $current=($run.Outlook.Rows | Where-Object basis -CEQ 'Current' | Measure-Object value -Sum).Sum
        Assert-W4 ($history -eq 17 -and $current -eq 12) 'histórico e estoque têm denominadores distintos'
        $counts=& (Get-Module TFI.Persistence) {
            param($db,$id)
            $p=@{instance=$id}
            [pscustomobject]@{
                Move=Invoke-TfiSql $db.Connection "SELECT count(*) FROM outlook_revision WHERE instance=@instance AND message='m01' AND revision=2 AND folder='Archive' AND attention='Defer'" $p Scalar
                Late=Invoke-TfiSql $db.Connection "SELECT max(revision) FROM outlook_revision WHERE instance=@instance AND message='m13'" $p Scalar
                Alerts=Invoke-TfiSql $db.Connection "SELECT count(*) FROM outlook_revision WHERE instance=@instance AND attention='Alert'" $p Scalar
                TextColumns=Invoke-TfiSql $db.Connection "SELECT count(*) FROM pragma_table_info('outlook_revision') WHERE lower(name) IN ('text','subject','newtext','body')" @{} Scalar
            }
        } $store $settings.Outlook.InstanceId
        Assert-W4 ($counts.Move -eq 1 -and $counts.Late -eq 2 -and $counts.Alerts -eq 2 -and $counts.TextColumns -eq 0) 'movimentação, revisão tardia, intenção simulada e minimização'
        $report=Write-TfiMultichannelReport $store $lab $run.Teams $run.Outlook $run.TeamsState $run.OutlookState
        $html=[IO.File]::ReadAllText($report)
        Assert-W4 ($html.Contains('Microsoft Teams') -and $html.Contains('Microsoft Outlook') -and $html.Contains('sandbox="allow-scripts"') -and $html.Contains('connect-src &#39;none&#39;') -and $html.Contains('dd/mm/aaaa') -and -not $html.Contains('Por favor, envie o relatório hoje.')) 'HTML único, CSP e ausência de texto original'
        Assert-W4Integrity $store
        $before=ConvertTo-Json -InputObject $run.Outlook -Depth 8 -Compress
        $backup='wave04-backup-'+[guid]::NewGuid().ToString('N')
        $null=Backup-TfiPersistence $store $backup
    } finally { Close-TfiPersistence $store }
    $store=Open-TfiPersistence -Name $lab -Multichannel -MaxBatch $settings.BatchSize
    try {
        $again=Invoke-TfiMultichannel $store $settings 100
        Assert-W4 ($again.Outlook.Summary.Observations -eq 19 -and $again.Teams.Frontier.Critical -eq 8) 'reinício sem duplicação entre canais'
        $changed=$settings.Outlook.PSObject.Copy()
        $changed.FromUtc='2026-12-02T12:00:01Z'
        Assert-W4Fault { New-TfiOutlookSession $store $changed } 'TFI_OUT_CONFIGURATION_CHANGED'
    } finally { Close-TfiPersistence $store }
    $restored='wave04-'+[guid]::NewGuid().ToString('N')
    $null=Restore-TfiPersistence $backup $restored -Multichannel
    $store=Open-TfiPersistence -Name $restored -Multichannel -MaxBatch $settings.BatchSize
    try {
        $out=New-TfiOutlookSession $store $settings.Outlook
        $snapshot=Get-TfiOutlookInsights $out
        Assert-W4 ((ConvertTo-Json -InputObject $snapshot -Depth 8 -Compress) -ceq $before) 'backup/restauração schema 3 preserva domínio Outlook'
        Assert-W4 ((Get-TfiPersistenceState $store $settings.TeamsSettings.Sources[0].InstanceId).confirmed -eq 8) 'backup/restauração preserva Teams'
        Assert-W4Integrity $store
    } finally { Close-TfiPersistence $store }

    # Contraste independente: Teams indisponível; Outlook deve concluir via entrada única.
    $cfg.Teams.ScenarioIds=@('SIM-022')
    $cfg.BatchSize=7
    $other='wave04-'+[guid]::NewGuid().ToString('N')
    $smoke=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $other -MultichannelConfiguration $cfg -MaxPolls 100
    Assert-W4 ($smoke.TeamsState -ceq 'RetryExhausted' -and $smoke.OutlookComplete -and $smoke.Outlook.Summary.Observations -eq 19) 'falha parcial Teams não bloqueia Outlook'
    Assert-W4 ($smoke.ReportFailures -eq 0 -and [IO.File]::Exists($smoke.ReportPath)) 'entrada única e publicação durante execução'
    Assert-W4 (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "RELATORIO_ACEITE $report"
    Write-Host ('WAVE04_RESULT '+(ConvertTo-Json -InputObject ([pscustomobject]@{Teams=$run.Teams.Summary;Outlook=$run.Outlook.Summary;Dispositions=$run.Outlook.Dispositions;ElapsedMs=$run.ElapsedMs;Rounds=$run.Rounds}) -Depth 6 -Compress))
    Write-Host "WAVE04A_OK checks=$script:checks SHA=$ExpectedSha"
} finally { Pop-Location }
