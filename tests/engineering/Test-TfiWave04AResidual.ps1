#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='23c6fcd98c207615ac2113cd5491699835bcb9bf'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/engineering/TFI-WAVE-04A.md','src/OutlookSynthetic.ps1','tests/engineering/Test-TfiWave04AResidual.ps1')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    foreach ($path in @($delta | Where-Object { $_ -like '*.ps1' })) {
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $path))
        if ($bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_GATE_ENCODING' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha"
    Write-Host 'PRESERVADO: 33 verificações aprovadas no SHA anterior; reconstrução mínima do estado, sem retestar corpus, migração ou falhas já comprovadas.'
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
    $cfg=Read-TfiSyntheticFixture 'config/multichannel.synthetic.example.json'
    $cfg.Outlook.Enabled=$true
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    Write-Host "WAVE04_RESIDUAL_LAB $lab"
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch $settings.BatchSize -MaxBacklog $settings.MaxBacklog
    try {
        $out=New-TfiOutlookSession $store $settings.Outlook
        $empty=Get-TfiOutlookInsights $out
        Assert-W4 ($empty.Rows -is [array] -and $empty.Rows.Count -eq 0 -and $empty.Dispositions -is [array] -and $empty.Dispositions.Count -eq 0 -and $empty.Summary.CurrentMessages -eq 0) 'Insights vazio preserva coleções vazias'
        $null=Invoke-TfiOutlookBatch $out 1
        $one=Get-TfiOutlookInsights $out
        Assert-W4 ($one.Rows -is [array] -and $one.Rows.Count -eq 2 -and $one.Dispositions -is [array] -and $one.Dispositions.Count -eq 1 -and
            $null -ne $one.Dispositions[0].PSObject.Properties['value'] -and ($one.Rows | Measure-Object value -Sum).Sum -eq 2) 'Insights unitário preserva cardinalidade e propriedades'
        $run=Invoke-TfiMultichannel $store $settings 100
        if (-not $run.TeamsComplete -or -not $run.OutlookComplete -or $run.Teams.Frontier.Critical -ne 8 -or $run.Teams.Frontier.Analytical -ne 8 -or $run.Teams.Frontier.Backlog -ne 0 -or $run.Outlook.Summary.Observations -ne 19 -or $run.Outlook.Summary.Revisions -ne 17 -or $run.Outlook.Summary.CurrentMessages -ne 12) { throw 'TFI_WAVE04_RESIDUAL_SETUP' }
        Write-Host 'SETUP_OK fronteiras Teams 8/8; Outlook 19 observações'

        $history=($run.Outlook.Rows | Where-Object basis -CEQ 'History' | Measure-Object value -Sum).Sum
        $current=($run.Outlook.Rows | Where-Object basis -CEQ 'Current' | Measure-Object value -Sum).Sum
        Assert-W4 ($history -eq 17 -and $current -eq 12) 'histórico e estoque têm denominadores distintos'
        Assert-W4 ($run.Outlook.Rows -is [array] -and $run.Outlook.Dispositions -is [array] -and
            @($run.Outlook.Rows | Where-Object { $_ -is [Collections.IDictionary] -or $null -eq $_.PSObject.Properties['value'] }).Count -eq 0 -and
            @($run.Outlook.Dispositions | Where-Object { $_ -is [Collections.IDictionary] -or $null -eq $_.PSObject.Properties['value'] }).Count -eq 0 -and
            $null -ne $run.Outlook.Summary.PSObject.Properties['CurrentMessages']) 'contrato Insights com propriedades reais, sem Hashtable exposta'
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
        $htmlRows=[regex]::Matches($html,'<tr data-basis="(History|Current)"[^>]*data-value="([0-9]+)"')
        $totals=@{History=0L;Current=0L}
        foreach ($m in $htmlRows) { $totals[$m.Groups[1].Value]+=[long]$m.Groups[2].Value }
        Assert-W4 ($totals.History -eq $history -and $totals.Current -eq $current -and $htmlRows.Count -eq $run.Outlook.Rows.Count) 'reconciliação das linhas HTML com Insights'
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

    # Contraste ainda não executado: Teams indisponível; Outlook deve concluir via entrada única.
    $cfg.Teams.ScenarioIds=@('SIM-022')
    $cfg.BatchSize=7
    $other='wave04-'+[guid]::NewGuid().ToString('N')
    $smoke=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $other -MultichannelConfiguration $cfg -MaxPolls 100
    Assert-W4 ($smoke.TeamsState -ceq 'RetryExhausted' -and $smoke.OutlookComplete -and $smoke.Outlook.Summary.Observations -eq 19) 'falha parcial Teams não bloqueia Outlook'
    Assert-W4 ($smoke.ReportFailures -eq 0 -and [IO.File]::Exists($smoke.ReportPath)) 'entrada única e publicação durante execução'
    Assert-W4 (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "RELATORIO_ACEITE $report"
    Write-Host ('WAVE04_RESULT '+(ConvertTo-Json -InputObject ([pscustomobject]@{Teams=$run.Teams.Summary;Outlook=$run.Outlook.Summary;Dispositions=$run.Outlook.Dispositions;ElapsedMs=$run.ElapsedMs;Rounds=$run.Rounds}) -Depth 6 -Compress))
    Write-Host "WAVE04A_RESIDUAL_OK checks=$script:checks SHA=$ExpectedSha"
} finally { Pop-Location }
