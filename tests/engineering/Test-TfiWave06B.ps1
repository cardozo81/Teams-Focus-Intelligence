#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$ExistingLab,
    [string]$ExpectedSha,[string]$ExpectedTree,
    [string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'),
    [string]$PreviewScreenshot
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Resolve-Path (Join-Path $PSScriptRoot '../..')
Push-Location $root
try {
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) { throw 'TFI_6B_POWERSHELL_DESKTOP' }
    if ((git branch --show-current) -cne 'main') { throw 'TFI_6B_BRANCH' }
    $base='db220bcdb65d2c75a090c56287c780860e86ce99'
    $sha=git rev-parse HEAD;$tree=git rev-parse 'HEAD^{tree}'
    if ($ExpectedSha -or $ExpectedTree) {
        if ($sha -cne $ExpectedSha -or $tree -cne $ExpectedTree -or
            (git rev-parse 'HEAD^') -cne $base -or @(git status --porcelain -uall).Count) { throw 'TFI_6B_IDENTIDADE' }
    } elseif ($sha -cne $base -or $tree -cne '115adfdcb3929e1b3cc42f753c7a3927b8a6ac13') { throw 'TFI_6B_BASE' }
    $delta=@(git diff $base --name-only)+@(git ls-files --others --exclude-standard)
    $scripts=@($delta | Where-Object {$_ -match '\.ps(m)?1$'})
    foreach ($file in $scripts) {
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file),[ref]$tokens,[ref]$errors)
        if ($errors.Count) { throw ($errors | Out-String) }
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $file))
        if ($bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw "TFI_6B_BOM $file" }
    }
    $baseline='docs/design/baselines/TFI-UX-BASELINE-001'
    $protected=@(git diff $base --name-only -- $baseline src/modules/TFI.Persistence contracts/calendar/v1 contracts/ai src/AiLedger.ps1 src/AiSynthetic.ps1 src/AiQuality.ps1 src/CalendarSynthetic.ps1 src/HeterogeneousSynthetic.ps1 synthetic-data/calendar/corpus.v1.json tests/engineering/Test-TfiWave04B.ps1 tests/engineering/Test-TfiWave05.ps1 tests/engineering/Test-TfiMultichannelReporting.js)
    if ($protected.Count -or (Get-FileHash -LiteralPath "$baseline/TFI_Prototipo_Interativo.html").Hash -cne
        'AF8344135B80AC3E64ECB7E954E64B0343C28BD2585BFB1ADD3C22901F421938') { throw 'TFI_6B_BASELINE' }
    Write-Host "TFI_6B_ENV PS=$($PSVersionTable.PSVersion) Windows=$([Environment]::OSVersion.Version) Node=$(node --version) Chrome=$((Get-Item -LiteralPath $Chrome).VersionInfo.ProductVersion) SHA=$sha TREE=$tree PARSER=$($scripts.Count)"
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    $script:tfiAgendaChecks=0
    function Assert-Agenda($Condition,[string]$Criterion) {
        if (-not $Condition) { throw "TFI_6B_FAIL $Criterion" }
        $script:tfiAgendaChecks++
    }
    function New-AgendaTestRule {
        [pscustomobject]@{Series='test';Version=1;Start='2026-12-07';Time='09:00';Duration=30;Frequency='Daily'
            Interval=1;Weekdays=@();MonthDay=$null;Ordinal=$null;Count=$null;Until=$null;Category='Routine';Exceptions=@()}
    }
    function Test-AgendaExpand($Rules,[string]$From,[string]$To,[string[]]$Observed=@()) {
        Expand-TfiCalendarPlans ([pscustomobject]@{Schema='TFI.Calendar.Plans/1.0';Rules=@($Rules)}) (Get-TfiCalDay $From) (Get-TfiCalDay $To) $zone $Observed
    }
    function Format-AgendaLocal($Seconds) {
        [TimeZoneInfo]::ConvertTime([DateTimeOffset]::FromUnixTimeSeconds($Seconds),$zone).ToString('yyyy-MM-dd HH:mm')
    }
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $tests=Read-TfiSyntheticFixture 'synthetic-data/calendar/contrasts.6b.json'
    $point=[datetime]::SpecifyKind([datetime]'2026-12-07', [DateTimeKind]::Utc)
    foreach ($case in $tests.Cases) {
        $intervals=@(foreach ($v in $case.Spans) { [pscustomobject]@{Start=$point.AddSeconds($v[0]);End=$point.AddSeconds($v[1])} })
        $right=if ($case.Name -ceq 'corte no segundo') {$point.AddSeconds(92)} else {$point.AddDays(1)}
        $measured=Measure-TfiCalIntervals $intervals $point $right
        Assert-Agenda ((@($measured.Gross,$measured.Unique,$measured.Conflict)-join ',') -ceq ($case.Expected[0..2]-join ',')) $case.Name
    }
    $r=New-AgendaTestRule;$r.Interval=2;$r.Count=3
    $plans=Test-AgendaExpand $r '2026-12-07' '2026-12-16'
    Assert-Agenda ((@($plans.Events | ForEach-Object {Format-AgendaLocal $_.Start}) -join ',') -ceq
        '2026-12-07 09:00,2026-12-09 09:00,2026-12-11 09:00') 'diário, intervalo e fim por contagem'
    $r=New-AgendaTestRule;$r.Frequency='Weekly';$r.Weekdays=@(1,3,5);$r.Until='2026-12-09'
    $plans=Test-AgendaExpand $r '2026-12-07' '2026-12-14'
    Assert-Agenda ((@($plans.Events | ForEach-Object {Format-AgendaLocal $_.Start}) -join ',') -ceq
        '2026-12-07 09:00,2026-12-09 09:00') 'semanal com múltiplos dias e fim por data inclusiva'
    $r=New-AgendaTestRule;$r.Frequency='MonthDay';$r.Start='2024-01-31';$r.MonthDay=31;$r.Count=2
    Assert-Agenda ((Test-AgendaExpand $r '2024-02-01' '2024-03-01').Events.Count -eq 0) 'dia inexistente não gera ocorrência'
    $plans=Test-AgendaExpand $r '2024-03-01' '2024-04-01'
    Assert-Agenda ($plans.Events.Count -eq 1 -and (Format-AgendaLocal $plans.Events[0].Start) -ceq '2024-03-31 09:00') 'dia inexistente não consome contagem'
    $r.MonthDay=-1;$r.Count=$null
    $plans=Test-AgendaExpand $r '2024-02-01' '2024-03-01'
    Assert-Agenda ($plans.Events.Count -eq 1 -and (Format-AgendaLocal $plans.Events[0].Start) -ceq '2024-02-29 09:00') 'último dia no bissexto'
    $plans=Test-AgendaExpand $r '2025-02-01' '2025-03-01'
    Assert-Agenda ($plans.Events.Count -eq 1 -and (Format-AgendaLocal $plans.Events[0].Start) -ceq '2025-02-28 09:00') 'último dia no ano comum'
    $r.Frequency='MonthOrdinal';$r.Weekdays=@(2);$r.Ordinal=-1;$r.MonthDay=$null
    $plans=Test-AgendaExpand $r '2024-02-01' '2024-03-01'
    Assert-Agenda ($plans.Events.Count -eq 1 -and (Format-AgendaLocal $plans.Events[0].Start) -ceq '2024-02-27 09:00') 'última terça-feira'
    $r.Ordinal=2
    $plans=Test-AgendaExpand $r '2024-02-01' '2024-03-01'
    Assert-Agenda ($plans.Events.Count -eq 1 -and (Format-AgendaLocal $plans.Events[0].Start) -ceq '2024-02-13 09:00') 'segunda terça-feira'
    $r=New-AgendaTestRule;$r.Count=8
    $r2=New-AgendaTestRule;$r2.Version=2;$r2.Time='10:15';$r2.Count=8
    $r2.Exceptions=@(
        [pscustomobject]@{Anchor='2026-12-07';Action='Cancel';Date=$null;Time=$null;ObservedKey=$null},
        [pscustomobject]@{Anchor='2026-12-08';Action='Move';Date='2026-12-15';Time='11:00';ObservedKey=$null},
        [pscustomobject]@{Anchor='2026-12-09';Action='Observed';Date=$null;Time=$null;ObservedKey='fixture|2026-12-09'},
        [pscustomobject]@{Anchor='2026-12-14';Action='Move';Date='2026-12-07';Time='11:00';ObservedKey=$null}
    )
    $plans=Test-AgendaExpand @($r,$r2) '2026-12-07' '2026-12-10' @('fixture|2026-12-09')
    Assert-Agenda ($plans.Events.Count -eq 1 -and $plans.Events[0].Version -eq 2 -and $plans.Events[0].Exception -and
        (Format-AgendaLocal $plans.Events[0].Start) -ceq '2026-12-07 11:00') 'regra vigente, precedência observada e movimentos dentro e fora'
    $caught=$false
    try { $null=Test-AgendaExpand @($r,$r2) '2026-12-07' '2026-12-10' } catch { $caught=$_.Exception.Message -ceq 'TFI_CAL_PLAN_EXCEPTION' }
    Assert-Agenda $caught 'observado sem identidade verificada recusado'
    $r=New-AgendaTestRule;$r.Frequency='Hourly'
    $caught=$false
    try { $null=Test-AgendaExpand $r '2026-12-07' '2026-12-10' } catch { $caught=$_.Exception.Message -ceq 'TFI_CAL_PLAN_RULE' }
    Assert-Agenda $caught 'formato de recorrência não suportado'
    $r=New-AgendaTestRule;$r.Start='2000-01-01'
    $caught=$false
    try { $null=Test-AgendaExpand $r '2026-12-07' '2026-12-10' } catch { $caught=$_.Exception.Message -ceq 'TFI_CAL_PLAN_LIMIT' }
    Assert-Agenda $caught 'limite de busca recusa expansão excessiva'
    $r=New-AgendaTestRule;$r.Start='2018-11-04';$r.Time='00:30';$r.Count=1
    $plans=Test-AgendaExpand $r '2018-11-03' '2018-11-06'
    Assert-Agenda ($plans.Events.Count -eq 0 -and $plans.Unresolved -eq 1) 'limite inexistente no horário de verão'
    $r=New-AgendaTestRule;$r.Start='2019-02-16';$r.Time='23:30';$r.Count=1
    $plans=Test-AgendaExpand $r '2019-02-16' '2019-02-18'
    Assert-Agenda ($plans.Events.Count -eq 0 -and $plans.Unresolved -eq 1) 'limite ambíguo no retorno do horário de verão'

    $capRules=@(foreach ($index in 1..16) {
        $r=New-AgendaTestRule
        $r.Series="cap-$index";$r.Start='2026-12-01'
        $r.Exceptions=@([pscustomobject]@{Anchor='2027-01-01';Action='Move';Date='2026-12-14';Time='11:00';ObservedKey=$null})
        $r
    })
    Assert-Agenda ((Test-AgendaExpand $capRules '2026-12-01' '2027-01-01').Events.Count -eq 512) 'teto de 512 projeções inclusivo'
    $capRules[0].Exceptions+=@([pscustomobject]@{Anchor='2027-01-02';Action='Move';Date='2026-12-15';Time='11:00';ObservedKey=$null})
    $caught=$false
    try { $null=Test-AgendaExpand $capRules '2026-12-01' '2027-01-01' } catch { $caught=$_.Exception.Message -ceq 'TFI_CAL_PLAN_LIMIT' }
    Assert-Agenda $caught '513 projeções recusadas'

    $cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
    $cfg.Ai.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.Outlook.Enabled=$true
    $s=ConvertTo-TfiMultichannelSettings $cfg
    $store=Open-TfiPersistence -Name $ExistingLab -Multichannel -OutlookSemantic -Calendar -Ai -ReadOnly
    try {
        $reports=Join-Path $store.Directory 'reports'
        $approved=Join-Path $reports 'multichannel.html'
        $ux=Join-Path $reports 'multichannel-ux.html'
        $approvedHash=if ([IO.File]::Exists($approved)) {(Get-FileHash -LiteralPath $approved -Algorithm SHA256).Hash} else {$null}
        $uxHash=if ([IO.File]::Exists($ux)) {(Get-FileHash -LiteralPath $ux -Algorithm SHA256).Hash} else {$null}
        $cal=Get-TfiCalendarInsights $store $s.Calendar
        $sum=$cal.Summary
        Assert-Agenda ((@($sum.Observations,$sum.Deliveries,$sum.Revisions,$sum.Notices) -join ',') -ceq '34,33,22,9') 'histórico de aquisição'
        Assert-Agenda ((@($sum.GrossMinutes,$sum.OccupiedMinutes,$sum.ConflictMinutes,$sum.WithinWorkMinutes,$sum.OutsideWorkMinutes,$sum.WorkMinutes) -join ',') -ceq
            '840,810,30,390,420,2400') 'métricas históricas'
        Assert-Agenda ($cal.Coverage -ceq 'Partial' -and $null -eq $sum.OccupancyPercent -and $null -eq $cal.Days[0].FreeMinutes) 'cobertura parcial conservadora'
        $team=Get-TfiSyntheticInsights $store $s.TeamsSettings.Sources[0].InstanceId
        $out=Get-TfiOutlookInsights ([pscustomobject]@{Store=$store;Instance=$s.Outlook.InstanceId;Variant='2.0'})
        $ai=Get-TfiAiInsights $store $s.Ai 'Simulated';$ai.Quality=@(Measure-TfiAiQuality $s.Ai)
        $calls=($ai.Rows|Measure-Object calls -Sum).Sum
        $success=($ai.Rows|Where-Object state -CEQ 'Succeeded'|Measure-Object total -Sum).Sum
        $abstain=($ai.Rows|Where-Object state -CEQ 'Abstained'|Measure-Object total -Sum).Sum
        Assert-Agenda ((@($calls,$success,$abstain,$ai.Quality.Count) -join ',') -ceq '38,16,22,24') 'saldos e avaliação preservados'
        Assert-Agenda ($team.Summary.Observations -eq 8 -and $out.Summary.CurrentMessages -eq 43) 'indicadores de comunicação preservados'
        $report=Write-TfiMultichannelReport $store $ExistingLab $team $out 'Completed' 'Completed' 'Concurrent' $cal $ai -ReportFile 'multichannel-6b.html'

        $policy=ConvertFrom-Json (ConvertTo-Json $s.Calendar -Depth 12)
        $policy.Sources[0].Enabled=$false;$policy.WindowStart='2026-12-10';$policy.WindowEnd='2026-12-11'
        $known=Get-TfiCalendarInsights $store $policy
        Assert-Agenda ($known.Coverage -ceq 'ControlledComplete' -and $known.Summary.OccupancyPercent -eq 12.5 -and $known.Days[0].FreeMinutes -eq 420) '12,5% com cobertura completa'
        $knownReport=Write-TfiMultichannelReport $store $ExistingLab $team $null 'Completed' 'Disabled' 'Sequential' $known $null -ReportFile 'multichannel-6b-complete.html'
        $holiday=ConvertFrom-Json (ConvertTo-Json $policy -Depth 12);$holiday.Holidays=@('2026-12-10')
        Assert-Agenda ($null -eq (Get-TfiCalendarInsights $store $holiday).Summary.OccupancyPercent) 'feriado e denominador ausente'
        $cal.Analysis=$null
        $fallback=Write-TfiMultichannelReport $store $ExistingLab $team $out 'Completed' 'Completed' 'Concurrent' $cal $ai -ReportFile 'multichannel-6b-fallback.html'
        $empty=Write-TfiMultichannelReport $store $ExistingLab $null $null 'Disabled' 'Disabled' -ReportFile 'multichannel-6b-empty.html'
        $standalone=Join-Path $reports 'multichannel-6b-teams.html'
        & (Get-Module TFI.Persistence) {param($p) Assert-TfiDbFiles $p} $standalone
        [IO.File]::WriteAllText($standalone,(ConvertTo-TfiReportHtml $team),[Text.UTF8Encoding]::new($false,$true))
        if ($approvedHash) { Assert-Agenda ((Get-FileHash -LiteralPath $approved -Algorithm SHA256).Hash -ceq $approvedHash) 'HTML aceito preservado' }
        if ($uxHash) { Assert-Agenda ((Get-FileHash -LiteralPath $ux -Algorithm SHA256).Hash -ceq $uxHash) 'HTML UX aceito preservado' }
    } finally { Close-TfiPersistence $store }
    & node (Join-Path $PSScriptRoot 'Test-TfiAgendaAnalysis.js') $report $knownReport $fallback --bench
    if ($LASTEXITCODE -ne 0) { throw 'TFI_6B_JS' }
    $assets=@($report,$Chrome,$empty,$standalone,$fallback)
    if ($PreviewScreenshot) { $assets+=$PreviewScreenshot }
    & node (Join-Path $PSScriptRoot 'Test-TfiWave06BChrome.js') @assets
    if ($LASTEXITCODE -ne 0) { throw 'TFI_6B_CHROME' }
    $hash=(Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash
    Write-Host "TFI_6B_OK PS_CHECKS=$script:tfiAgendaChecks SHA=$sha TREE=$tree SHA256=$hash"
    Write-Host "RELATORIO_ACEITE $report"
} finally { Pop-Location }
