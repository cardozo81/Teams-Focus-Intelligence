#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='d04a104c79754306b3004cde5e5f65dbd33551cb'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/project/ROADMAP.md','docs/engineering/TFI-WAVE-04B.md',
        'contracts/calendar/v1/README.md','src/modules/TFI.Persistence/Storage.ps1','src/modules/TFI.Persistence/Lifecycle.ps1',
        'src/modules/TFI.Persistence/migrations/005.sql','src/OutlookSynthetic.ps1','src/MultichannelSynthetic.ps1','src/HeterogeneousSynthetic.ps1',
        'src/Start-TfiMultichannelMonitor.ps1','src/CalendarSynthetic.ps1','src/CalendarInsights.ps1','src/CalendarReporting.ps1','src/MultichannelReporting.ps1',
        'config/multichannel.calendar.synthetic.example.json','synthetic-data/calendar/corpus.v1.json','tests/engineering/Test-TfiWave04B.ps1')
    if (@($delta | Where-Object {$_ -cnotin $allowed}).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    foreach ($file in @($delta | Where-Object {$_ -like '*.ps1'})) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $file))
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_GATE_ENCODING' }
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host;throw 'TFI_GATE_PARSER' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha; árvore $ExpectedTree"
    Write-Host 'PRESERVADO: gates 4A.1, 4A.2 e 4A.3. Gate integrado novo de agenda e fronteiras de composição; sem repetir suites ou benchmark anterior.'
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    [int]$script:Wave04BAssertionCount=0
    function Assert-W4B($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE04B_FAILED '+$Label) }
        $script:Wave04BAssertionCount++;Write-Host ('APROVADO: '+$Label)
    }
    function Assert-W4BFault([scriptblock]$Action,[string]$Expected) {
        $caught=$null
        try {$null=& $Action} catch {$caught=$_.Exception.GetBaseException().Message}
        if ($caught -cne $Expected) { Write-Host "WAVE04B_FAULT_DIAG esperado=$Expected obtido=$caught" }
        Assert-W4B ($caught -ceq $Expected) ('recusa '+$Expected)
    }
    function New-W4BLab {'wave04-cal-'+[guid]::NewGuid().ToString('N')}
    function New-W4BConfig {
        $cfg=Read-TfiSyntheticFixture 'config/multichannel.calendar.synthetic.example.json'
        $cfg.Calendar.Enabled=$true;$cfg.Teams.ScenarioIds=@('SIM-001');$cfg.PollMilliseconds=100
        $cfg
    }
    function Assert-W4BIntegrity($Store) {
        & (Get-Module TFI.Persistence) {param($s) Assert-TfiIntegrity $s.Connection} $Store
    }
    function Copy-W4B($Object) { ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Object -Depth 20 -Compress) }
    function Get-W4BDay($Insights,[string]$Day) {
        $rows=@($Insights.Days | Where-Object Day -CEQ $Day)
        if ($rows.Count -ne 1) {throw 'TFI_CAL_GATE_DAY'}
        $rows[0]
    }

    $cfg=Read-TfiSyntheticFixture 'config/multichannel.calendar.synthetic.example.json'
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    Assert-W4B ($settings.Schema -ceq 'TFI.Multichannel/1.3' -and $settings.Mode -ceq 'Sequential' -and -not $settings.Calendar.Enabled -and -not $settings.Outlook.Enabled) 'agenda opt-in, sequencial padrão'
    $bad=New-W4BConfig;$bad.Calendar.WorkIntervals[1].Start='11:00'
    Assert-W4BFault {ConvertTo-TfiMultichannelSettings $bad} 'TFI_CAL_CONFIG'
    $bad=New-W4BConfig;$bad.Calendar.WindowEnd='2027-02-01'
    Assert-W4BFault {ConvertTo-TfiMultichannelSettings $bad} 'TFI_CAL_WINDOW'
    $bad=New-W4BConfig;$bad.Teams.InstanceId='cal-shared'
    Assert-W4BFault {ConvertTo-TfiMultichannelSettings $bad} 'TFI_MC_CONFIG'
    $profile=New-TfiCalendarClassification $cfg.Calendar.Classification
    Assert-W4B ((Get-TfiCalendarCategory ([pscustomobject]@{PurposeText='Reunião de projeto'}) $profile) -ceq 'Project') 'classificação literal configurada'
    Assert-W4B ((Get-TfiCalendarCategory ([pscustomobject]@{PurposeText='projeto e treinamento'}) $profile) -ceq 'Inconclusive') 'abstenção em múltiplas categorias'
    Assert-W4B ((Get-TfiCalendarCategory ([pscustomobject]@{PurposeText=$null}) $profile) -ceq 'Inconclusive') 'texto desconhecido não inventa finalidade'

    # A união não equivale a bruto menos conflito quando há três compromissos simultâneos.
    $left=[datetime]::SpecifyKind([datetime]'2026-12-07T12:00:00',[DateTimeKind]::Utc)
    $right=$left.AddMinutes(120)
    $intervals=@([pscustomobject]@{Start=$left;End=$left.AddMinutes(60)},
        [pscustomobject]@{Start=$left.AddMinutes(15);End=$left.AddMinutes(45)},
        [pscustomobject]@{Start=$left.AddMinutes(30);End=$left.AddMinutes(90)})
    $measure=Measure-TfiCalIntervals $intervals $left $right
    Assert-W4B ($measure.Gross -eq 9000 -and $measure.Unique -eq 5400 -and $measure.Conflict -eq 2700 -and $measure.FreeBlocks.Count -eq 1 -and $measure.FreeBlocks[0] -eq 1800) 'sobreposição tripla, união e conflito exatos'
    $adjacent=@([pscustomobject]@{Start=$left;End=$left.AddMinutes(60)},[pscustomobject]@{Start=$left.AddMinutes(60);End=$right})
    $measure=Measure-TfiCalIntervals $adjacent $left $right
    Assert-W4B ($measure.Gross -eq 7200 -and $measure.Unique -eq 7200 -and $measure.Conflict -eq 0 -and $measure.FreeBlocks.Count -eq 0) 'fronteiras adjacentes não são conflito'
    $measure=Measure-TfiCalIntervals @() $left $right
    Assert-W4B ($measure.Gross -eq 0 -and $measure.Unique -eq 0 -and $measure.FreeBlocks.Count -eq 1 -and $measure.FreeBlocks[0] -eq 7200) 'janela vazia conhecida'

    # Fronteiras afetadas: não repetir motores legados.
    $legacyLab=New-W4BLab
    $legacy=Open-TfiPersistence -Name $legacyLab -Create -Multichannel
    try { Assert-W4B ((Get-TfiPersistenceDiagnostics $legacy).Schema -eq 3) 'schema 3 ainda suportado' }
    finally {Close-TfiPersistence $legacy}
    Assert-W4BFault {Open-TfiPersistence -Name $legacyLab -Create -Multichannel -OutlookSemantic -Calendar} 'TFI_DB_MULTI_NEW_LAB_REQUIRED'
    $legacy=Open-TfiPersistence -Name $legacyLab -Multichannel -ReadOnly
    try {Assert-W4B ((Get-TfiPersistenceDiagnostics $legacy).Schema -eq 3) 'recusa preserva schema 3'}
    finally {Close-TfiPersistence $legacy}
    $semLab='wave04-sem-'+[guid]::NewGuid().ToString('N')
    $sem=Open-TfiPersistence -Name $semLab -Create -Multichannel -OutlookSemantic
    try {Assert-W4B ((Get-TfiPersistenceDiagnostics $sem).Schema -eq 4) 'schema 4 ainda suportado'}
    finally {Close-TfiPersistence $sem}

    $cfg=New-W4BConfig;$cfg.Mode='Concurrent';$cfg.Outlook.Enabled=$true;$cfg.Outlook.FromUtc='2026-12-03T12:00:16Z'
    $cfg.Calendar.Sources[1].Unavailable=$true
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab=New-W4BLab
    Write-Host "WAVE04B_LAB $lab"
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -OutlookSemantic -Calendar -MaxBatch $settings.BatchSize
    try {
        Assert-W4B ((Get-TfiPersistenceDiagnostics $store).Schema -eq 5) 'schema 5 exclusivo de laboratório agenda'
        $session=New-TfiCalendarSession $store $settings.Calendar.Sources[0] $settings.Calendar
        $state=Get-TfiCalendarState $session
        $batch=Get-TfiCalendarBatch $session $state 1
        $tampered=Copy-W4B $batch;$tampered.Events[0].Event.EndUtc='2026-12-07T14:00:00Z'
        Assert-W4BFault {Invoke-TfiCalendarBatch $session 1 -AcquiredBatch $tampered} 'TFI_CAL_STALE'
        Assert-W4BFault {Invoke-TfiCalendarBatch $session 1 -Fault BeforeCommit} 'TFI_CAL_BEFORE_COMMIT'
        Assert-W4B ((Get-TfiCalendarState $session).position -eq 0) 'rollback de revisão e cursor'
        Assert-W4BFault {Invoke-TfiCalendarBatch $session 1 -Fault AfterCommit} 'TFI_CAL_AFTER_COMMIT'
        Assert-W4B ((Get-TfiCalendarState $session).position -eq 1) 'retomada após commit sem retorno'
        Assert-W4BFault {Invoke-TfiCalendarBatch $session 1 -AcquiredBatch $batch} 'TFI_CAL_STALE'
        $null=Invoke-TfiCalendarBatch $session 1
        $snapshot=Get-TfiCalendarInsights $store $settings.Calendar
        Assert-W4B ($snapshot.Summary.Observations -eq 2 -and $snapshot.Summary.Revisions -eq 1 -and $snapshot.Detail.Count -eq 1 -and
            $snapshot.Detail[0].Representations -eq 2) 'Outlook Agenda + Teams Agenda compartilham uma única ocorrência'
        $bad=Copy-W4B $settings.Calendar;$bad.Classification.Rules[0].Phrases=@('alteração')
        Assert-W4BFault {New-TfiCalendarSession $store $settings.Calendar.Sources[0] $bad} 'TFI_CAL_CONFIGURATION_CHANGED'
        $bad=Copy-W4B $settings.Calendar;$bad.FromUtc='2026-12-05T12:00:02Z'
        Assert-W4BFault {New-TfiCalendarSession $store $settings.Calendar.Sources[0] $bad} 'TFI_CAL_CONFIGURATION_CHANGED'
        Assert-W4BIntegrity $store
    } finally {Close-TfiPersistence $store}

    # O mesmo gate avança os domínios restantes e retoma somente a fonte indisponível.
    $partial=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $lab -MultichannelConfiguration $cfg -MaxPolls 900
    Assert-W4B ($partial.TeamsComplete -and $partial.Teams.Frontier.Critical -eq 1 -and $partial.OutlookComplete -and
        $partial.Outlook.Summary.Observations -eq 24 -and -not $partial.CalendarComplete -and $partial.ReportFailures -eq 0) 'agenda indisponível não bloqueia comunicação'
    $shared=@($partial.Calendar.Sources | Where-Object Source -CEQ 'cal-shared')[0]
    $independent=@($partial.Calendar.Sources | Where-Object Source -CEQ 'cal-independent')[0]
    Assert-W4B ($shared.Complete -and $shared.Position -eq 28 -and $independent.State -ceq 'Unavailable' -and $independent.Position -eq 0 -and
        $null -eq $partial.Calendar.Summary.OccupancyPercent) 'fonte compartilhada avança; indisponibilidade sem avanço ou percentual fictício'
    $cfg.Calendar.Sources[1].Unavailable=$false
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $run=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $lab -MultichannelConfiguration $cfg -MaxPolls 900
    $calendar=$run.Calendar;$s=$calendar.Summary
    Assert-W4B ($run.TeamsComplete -and $run.OutlookComplete -and $run.CalendarComplete -and $run.PeakSlots -le 2 -and
        $run.PeakCredits -le 2*$settings.BatchSize -and $run.ReportFailures -eq 0) 'conclusão de quatro fontes sob escritor único e slots limitados'
    Assert-W4B (@($run.Sources | Where-Object {$_.Instance -cne 'cal-independent' -and $_.Observations -ne 0}).Count -eq 0 -and
        @($run.Sources | Where-Object Instance -CEQ 'cal-independent')[0].Observations -eq 6) 'retomada sem nova ingestão das fontes já concluídas'
    Assert-W4B ($s.Observations -eq 34 -and $s.Deliveries -eq 33 -and $s.Revisions -eq 22 -and $s.Identities -eq 18 -and
        $s.CurrentOccurrences -eq 15 -and $s.EligibleOccurrences -eq 9 -and $s.UnknownOccurrences -eq 2 -and $s.Notices -eq 9) 'cardinalidades e denominadores separados'
    $dis=@{};foreach ($row in $calendar.Dispositions) {$dis[$row.Disposition]=$row.Value}
    Assert-W4B ($dis.Accepted -eq 17 -and $dis.Correction -eq 3 -and $dis.Duplicate -eq 1 -and $dis.Replay -eq 1 -and
        $dis.Conflict -eq 1 -and $dis.LateRevision -eq 1 -and $dis.OrphanRevision -eq 1 -and $dis.Notice -eq 9) 'reconciliação das disposições'
    $relation=@{};foreach ($row in $calendar.Relations) {$relation[$row.Evidence]=$row.Value}
    Assert-W4B ($relation.Stable -eq 4 -and $relation.Contextual -eq 3 -and $relation.Contradictory -eq 1 -and $relation.Unknown -eq 1) 'relações estáveis, concorrentes e inconclusivas sem criar eventos'
    Assert-W4B ($s.RecurringOccurrences -eq 2 -and $s.DistinctSeries -eq 1 -and $s.Exceptions -eq 1 -and $s.Cancelled -eq 1 -and $s.Deleted -eq 1) 'recorrência expandida, exceção, cancelamento e exclusão'
    $monday=Get-W4BDay $calendar '2026-12-07'
    Assert-W4B ($monday.GrossMinutes -eq 120 -and $monday.OccupiedMinutes -eq 90 -and $monday.ConflictMinutes -eq 30 -and
        $monday.MeetingGrossMinutes -eq 120 -and $monday.MeetingOccupiedMinutes -eq 90 -and $monday.MeetingConflictMinutes -eq 30) 'contraste 120/90/30 sem duplicar representação'
    Assert-W4B ($s.GrossMinutes -eq 840 -and $s.OccupiedMinutes -eq 810 -and $s.ConflictMinutes -eq 30 -and $s.WorkMinutes -eq 2400 -and
        $s.WithinWorkMinutes -eq 390 -and $s.OutsideWorkMinutes -eq 420 -and $s.FocusProtectedMinutes -eq 120 -and $s.RecurringMinutes -eq 120) 'ocupação da janela e da jornada reconciliadas'
    Assert-W4B ($calendar.Coverage -ceq 'Partial' -and $null -eq $s.OccupancyPercent -and $null -eq $monday.FreeMinutes) 'divergência de representação impede certeza sobre percentuais e espaços livres'
    $wed=Get-W4BDay $calendar '2026-12-09';$thu=Get-W4BDay $calendar '2026-12-10';$sun=Get-W4BDay $calendar '2026-12-13'
    Assert-W4B ($wed.OccupiedMinutes -eq 90 -and $thu.OccupiedMinutes -eq 150 -and $sun.OccupiedMinutes -eq 240 -and
        ($wed.HourMinutes | Measure-Object -Sum).Sum -eq $wed.OccupiedMinutes -and ($sun.HourMinutes | Measure-Object -Sum).Sum -eq $sun.OccupiedMinutes) 'meia-noite, UTC, horizonte exclusivo e mapa horário reconciliado'

    $store=Open-TfiPersistence -Name $lab -Multichannel -OutlookSemantic -Calendar
    $backup='wave04-cal-backup-'+[guid]::NewGuid().ToString('N')
    $saved=$null
    try {
        $facts=& (Get-Module TFI.Persistence) {
            param($db)
            $s=$db.Connection
            [pscustomobject]@{SameId=(Invoke-TfiSql $s "SELECT count(*) FROM cal_revision WHERE occurrence='a' AND revision=1" @{} Scalar);
                NoticeKinds=(Invoke-TfiSql $s 'SELECT count(DISTINCT nature) FROM cal_notice' @{} Scalar);
                Columns=(Invoke-TfiSql $s "PRAGMA table_info('cal_revision')" @{} Rows);
                Configs=(Invoke-TfiSql $s 'SELECT count(DISTINCT config_fingerprint) FROM cal_revision' @{} Scalar)}
        } $store
        Assert-W4B ($facts.SameId -eq 2 -and $facts.NoticeKinds -eq 7 -and $facts.Configs -eq 1 -and
            @($facts.Columns | Where-Object {$_.name -match '(?i)body|text|title|subject|address|sender|attendee_name'}).Count -eq 0) 'calendários independentes, sete naturezas e persistência minimizada'
        $policy=Copy-W4B $settings.Calendar;$policy.IncludeTentative=$true
        $other=Get-TfiCalendarInsights $store $policy
        Assert-W4B ($other.Summary.GrossMinutes -eq 900 -and $other.Summary.OccupiedMinutes -eq 870 -and $other.Summary.WithinWorkMinutes -eq 450) 'política provisória altera recorte, não revisões'
        $policy=Copy-W4B $settings.Calendar;$policy.Sources[0].Enabled=$false;$policy.WindowStart='2026-12-10';$policy.WindowEnd='2026-12-11'
        $other=Get-TfiCalendarInsights $store $policy
        Assert-W4B ($other.Coverage -ceq 'ControlledComplete' -and $other.Summary.OccupiedMinutes -eq 60 -and $other.Summary.WorkMinutes -eq 480 -and
            $other.Summary.OccupancyPercent -eq 12.5 -and $other.Days[0].FreeMinutes -eq 420) 'percentual e espaços livres somente no recorte controlado completo'
        $policy.Holidays=@('2026-12-10');$other=Get-TfiCalendarInsights $store $policy
        Assert-W4B ($other.Summary.WorkMinutes -eq 0 -and $other.Summary.OutsideWorkMinutes -eq 60 -and $null -eq $other.Summary.OccupancyPercent) 'feriado e denominador nulo'
        Assert-W4BIntegrity $store
        $saved=ConvertTo-Json -InputObject (Get-TfiCalendarInsights $store $settings.Calendar) -Depth 20 -Compress
        $null=Backup-TfiPersistence $store $backup
    } finally {Close-TfiPersistence $store}
    Assert-W4BFault {Open-TfiPersistence -Name $lab -Multichannel} 'TFI_DB_SCHEMA_INCOMPATIBLE'
    $restoredLab=New-W4BLab
    $null=Restore-TfiPersistence -BackupName $backup -Name $restoredLab -Multichannel -OutlookSemantic -Calendar
    $restored=Open-TfiPersistence -Name $restoredLab -Multichannel -OutlookSemantic -Calendar -ReadOnly
    try {
        Assert-W4B ((ConvertTo-Json -InputObject (Get-TfiCalendarInsights $restored $settings.Calendar) -Depth 20 -Compress) -ceq $saved) 'backup e restauração preservam agenda e indicadores'
        Assert-W4B ((Get-TfiPersistenceState $restored $settings.TeamsSettings.Sources[0].InstanceId).confirmed -eq 1) 'backup preserva comunicação Teams'
        Assert-W4BIntegrity $restored
    } finally {Close-TfiPersistence $restored}

    $html=[IO.File]::ReadAllText($run.ReportPath)
    $csp=[Net.WebUtility]::HtmlDecode([regex]::Match($html,'http-equiv="Content-Security-Policy" content="([^"]+)"').Groups[1].Value)
    $scriptMatch=[regex]::Match($html,'(?s)<script>(.*?)</script>');$styleMatch=[regex]::Match($html,'(?s)<style>(.*?)</style>')
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $jsHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($scriptMatch.Groups[1].Value)))
        $cssHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($styleMatch.Groups[1].Value)))
    } finally {$sha.Dispose()}
    Assert-W4B ($scriptMatch.Success -and $styleMatch.Success -and $csp.Contains("'sha256-$jsHash'") -and $csp.Contains("'sha256-$cssHash'") -and
        $csp.Contains("connect-src 'none'") -and -not $csp.Contains("'unsafe-inline'")) 'CSP do painel integrado'
    Assert-W4B ($html.Contains('id="calendar"') -and $html.Contains('id="cal-heat"') -and $html.Contains('id="cal-period"') -and
        $html.Contains('value="w:2026-12-07"') -and $html.Contains('value="m:2026-12"') -and $html.Contains('data-channel="calendar"') -and
        $html.Contains('sandbox="allow-scripts"') -and -not $html.Contains('shared-calendar') -and -not $html.Contains('independent-calendar') -and
        -not $html.Contains('Agenda sintética:')) 'HTML segregado, filtros e dados minimizados'
    $rows=[regex]::Matches($html,'<tr data-day="([^"]+)" data-gross="([^"]+)" data-occupied="([^"]+)" data-conflict="([^"]+)"')
    $htmlGross=0.0;$htmlUnique=0.0;$htmlConflict=0.0
    foreach ($row in $rows) {
        $htmlGross+=[double]::Parse($row.Groups[2].Value,[Globalization.CultureInfo]::InvariantCulture)
        $htmlUnique+=[double]::Parse($row.Groups[3].Value,[Globalization.CultureInfo]::InvariantCulture)
        $htmlConflict+=[double]::Parse($row.Groups[4].Value,[Globalization.CultureInfo]::InvariantCulture)
    }
    Assert-W4B ($rows.Count -eq 7 -and $htmlGross -eq $s.GrossMinutes -and $htmlUnique -eq $s.OccupiedMinutes -and $htmlConflict -eq $s.ConflictMinutes) 'HTML reconciliado com a união persistida'
    Write-Host "RELATORIO_ACEITE $($run.ReportPath)"
    Write-Host ('WAVE04B_RESULT '+(ConvertTo-Json -InputObject ([pscustomobject]@{Calendar=$s;Coverage=$calendar.Coverage;Sources=$calendar.Sources;Dispositions=$calendar.Dispositions;Relations=$calendar.Relations;Example=$monday;PeakSlots=$run.PeakSlots;PeakCredits=$run.PeakCredits}) -Depth 8 -Compress))

    # Contraste inverso: Teams indisponível, agenda com corte inicial inclusivo, sem Outlook.
    $cfg=New-W4BConfig;$cfg.Mode='Concurrent';$cfg.Teams.ScenarioIds=@('SIM-022')
    $cfg.Calendar.Sources[1].Enabled=$false;$cfg.Calendar.FromUtc='2026-12-05T12:01:22Z'
    $cutLab=New-W4BLab
    Write-Host "WAVE04B_CUT_LAB $cutLab"
    $cut=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $cutLab -MultichannelConfiguration $cfg -MaxPolls 900
    Assert-W4B ($cut.TeamsState -ceq 'RetryExhausted' -and $cut.CalendarComplete -and $cut.Calendar.Summary.Observations -eq 7 -and
        $cut.Calendar.Summary.Notices -eq 7 -and $cut.Calendar.Summary.Revisions -eq 0 -and
        $cut.Calendar.Coverage -ceq 'Partial' -and $null -eq $cut.Calendar.Summary.OccupancyPercent) 'Teams falha isoladamente; notificações sem pai não criam calendário'
    Assert-W4B (@($cut.Calendar.Relations | Where-Object Evidence -CEQ 'Stable').Count -eq 0) 'corte sem pai não inventa relação estável'
    Assert-W4B (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "WAVE04B_OK checks=$script:Wave04BAssertionCount SHA=$ExpectedSha"
} finally {Pop-Location}
