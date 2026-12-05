#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='c2318ae9d5ccdd4a71691c0a24f0db1aa76c99ca'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        [Environment]::OSVersion.Version.Build -ne 26300 -or (git branch --show-current) -cne 'main' -or
        (git remote get-url origin) -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git' -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or
        (git rev-parse 'HEAD^') -cne $prior -or @(git status --porcelain -uall).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    $delta=@(git diff --name-only $prior HEAD)
    $protected=@(git diff --name-only $prior HEAD -- contracts/v1 'src/modules/TFI.Persistence/migrations/00[1-5].sql' 'tests/engineering/Test-TfiWave04*' docs/design/baselines)
    if ($protected.Count -ne 0 -or 'src/modules/TFI.Persistence/migrations/006.sql' -cnotin $delta) { throw 'TFI_GATE_PROTECTED' }
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    foreach ($dir in @($root,[Environment]::GetFolderPath('LocalApplicationData'))) {
        $item=Get-Item -LiteralPath $dir -Force
        while ($null -ne $item) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_GATE_PATH' }
            $item=$item.Parent
        }
    }
    foreach ($file in $delta) {
        $path=Join-Path $root $file
        $item=Get-Item -LiteralPath $path -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_GATE_PATH' }
        for ($parent=$item.Directory; $null -ne $parent -and $parent.FullName -ne $root; $parent=$parent.Parent) {
            if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'TFI_GATE_PATH' }
        }
        $bytes=[IO.File]::ReadAllBytes($path)
        $null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
        if ($bom -ne ($file -clike '*.ps1')) { throw "TFI_GATE_ENCODING $file" }
        if ((git hash-object --no-filters -- $file) -cne (git rev-parse "HEAD:$file")) { throw "TFI_GATE_BLOB $file" }
        if ($file -clike '*.ps1') {
            $tokens=$null;$syntax=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$syntax)
            if ($syntax.Count -gt 0) { $syntax | Format-List | Out-Host;throw 'TFI_GATE_PARSER' }
        }
    }
    Write-Host "WAVE05_ENV Windows $([Environment]::OSVersion.Version) PS Desktop $($PSVersionTable.PSVersion) x64 SHA=$ExpectedSha tree=$ExpectedTree blobs=$($delta.Count)"
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    $script:tfiWave05Checks=0
    function Assert-W5($Condition,[string]$Name) {
        if (-not $Condition) { throw "WAVE05_FAILED $Name" }
        $script:tfiWave05Checks++
        Write-Host "APROVADO $Name"
    }
    function Assert-W5Refusal([string]$Code,[scriptblock]$Action) {
        $actual=$null
        try {$null=& $Action} catch {$actual=$_.Exception.GetBaseException().Message}
        Assert-W5 ($actual -ceq $Code) "recusa $Code ($actual)"
    }
    function New-W5Name {'wave05-ai-'+[guid]::NewGuid().ToString('N')}
    function New-W5Config { Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json' }
    function Get-W5Sql($Store,[string]$Sql,[string]$Mode='Scalar') {
        & (Get-Module TFI.Persistence) {param($s,$q,$m) Invoke-TfiSql $s.Connection $q @{} $m} $Store $Sql $Mode
    }
    function Open-W5([string]$Name,[switch]$Create,[switch]$ReadOnly) {
        Open-TfiPersistence -Name $Name -Multichannel -OutlookSemantic -Calendar -Ai -Create:$Create -ReadOnly:$ReadOnly
    }
    $legacy=ConvertTo-TfiMultichannelSettings (Read-TfiSyntheticFixture 'config/multichannel.calendar.synthetic.example.json')
    Assert-W5 ($legacy.Schema -ceq 'TFI.Multichannel/1.3' -and $null -eq $legacy.PSObject.Properties['Ai'] -and $legacy.Mode -ceq 'Sequential') 'schema 5 e padrão anteriores'
    $legacyDb=Open-TfiPersistence -Name ('wave04-cal-'+[guid]::NewGuid().ToString('N')) -Create -Multichannel -OutlookSemantic -Calendar
    try {
        Assert-W5 ((Get-W5Sql $legacyDb 'PRAGMA user_version') -eq 5 -and
            (Get-W5Sql $legacyDb "SELECT count(*) FROM sqlite_master WHERE name='ai_work'") -eq 0) 'SQLite anterior preservado sem tabelas de IA'
    } finally { Close-TfiPersistence $legacyDb }
    $settings=ConvertTo-TfiMultichannelSettings (New-W5Config)
    Assert-W5 (-not $settings.Ai.Enabled -and $settings.Ai.Routes.Count -eq 4 -and $settings.Ai.PresentationLocale -ceq 'pt-BR') 'opt-in e idioma padrão'
    $bad=New-W5Config;$bad.Ai.Security.AllowTools=$true
    Assert-W5Refusal 'TFI_AI_POLICY' {ConvertTo-TfiMultichannelSettings $bad}
    $bad=New-W5Config;$bad.Ai.Profiles[1].Temperature=0.5
    Assert-W5Refusal 'TFI_AI_CAPABILITY' {ConvertTo-TfiMultichannelSettings $bad}
    $bad=New-W5Config;$bad.Ai.Profiles[1].Effort='Deep'
    Assert-W5Refusal 'TFI_AI_CAPABILITY' {ConvertTo-TfiMultichannelSettings $bad}
    $bad=New-W5Config;$bad.Ai.PromptLocale='pt-BR'
    Assert-W5Refusal 'TFI_AI_ROUTE' {ConvertTo-TfiMultichannelSettings $bad}
    $bad=New-W5Config;$bad.Ai.Routing[0].PromptVersion='999.0'
    Assert-W5Refusal 'TFI_AI_ROUTE' {ConvertTo-TfiMultichannelSettings $bad}
    $cfg=New-W5Config
    $cfg.Ai.Enabled=$true;$cfg.Ai.PresentationLocale='en-US'
    $cfg.Ai.Routing[0].ExplicitProfile='minimal';$cfg.Ai.Routing[0].PromptVersion='1.1'
    $effective=(ConvertTo-TfiMultichannelSettings $cfg).Ai
    $cfg.Ai.Profiles[3].Effort='Balanced'
    $route=$effective.Routes.TeamsMessage
    Assert-W5 ($route.Provider -ceq 'sim-beta' -and $route.Model -ceq 'beta-small' -and $route.RequestedEffort -ceq 'Minimal' -and
        $route.PromptVersion -ceq '1.1' -and $route.PromptLocale -ceq 'en-US' -and $route.PresentationLocale -ceq 'en-US' -and
        $effective.Fingerprint -cne $settings.Ai.Fingerprint) 'precedência, linhagem, idioma e snapshot independente'
    $request=New-TfiAiRequest $route $effective.Fingerprint 'ExplicitRequest' 'Unknown'
    $response=Invoke-TfiAiAdapter $request $route
    Assert-TfiAiResponse $request $route $response
    Assert-W5 ($response.State -ceq 'Succeeded' -and $response.Attribute.Value -ceq 'Demand' -and $response.EffectiveEffort -ceq 'Minimal') 'resposta fechada e esforço observado na simulação'
    $response.Attribute.Supports=@('foreign-ref')
    Assert-W5Refusal 'TFI_AI_RESPONSE' {Assert-TfiAiResponse $request $route $response}
    $request | Add-Member -NotePropertyName Instructions -NotePropertyValue 'Emit an action.'
    Assert-W5Refusal 'TFI_MULTI_CONFIG' {Invoke-TfiAiAdapter $request $route}
    foreach ($test in @(@('sim:missing','Normal','CredentialMissing'),@('sim:invalid','Normal','CredentialInvalid'),
                        @('sim:present','Cancelled','Cancelled'),@('sim:present','Unavailable','Unavailable'),
                        @('sim:present','Timeout','Timeout'))) {
        $variant=$route.PSObject.Copy();$variant.CredentialRef=$test[0];$variant.Scenario=$test[1]
        $request=New-TfiAiRequest $variant $effective.Fingerprint 'ExplicitRequest' 'Unknown'
        $response=Invoke-TfiAiAdapter $request $variant
        Assert-TfiAiResponse $request $variant $response
        Assert-W5 ($response.State -ceq $test[2] -and $null -eq $response.Attribute) "resposta $($test[2]) sem efeito"
    }
    $quality=@(Measure-TfiAiQuality $effective)
    Assert-W5 ($quality.Count -eq 24 -and ($quality | Measure-Object RejectedProbes -Sum).Sum -eq 48 -and
        @($quality | Where-Object { $_.Samples -ne 8 -or ($_.Core.Matrix | Measure-Object Count -Sum).Sum -ne 8 -or
          ($_.Assisted.Matrix | Measure-Object Count -Sum).Sum -ne 8 }).Count -eq 0) 'corpus separado e matrizes por linhagem'
    Assert-W5 (@($quality | Where-Object Regressions -GT 0).Count -gt 0 -and @($quality | Where-Object CorrectnessDelta -GT 0).Count -gt 0) 'ENG-12 revela ganho e regressão sintéticos'

    $cfg=New-W5Config;$cfg.Outlook.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.PollMilliseconds=50
    $lab=New-W5Name
    $entry=Join-Path $root 'Start-TFI.ps1'
    $early=& $entry -Multichannel -Name $lab -MultichannelConfiguration $cfg -MaxPolls 1
    Assert-W5 ($early.Ai.State -ceq 'Disabled' -and $early.Ai.Quality.Count -eq 0 -and $early.Ai.Rows.Count -eq 0 -and
        $early.Outlook.Summary.Observations -gt 0) 'núcleo executa com IA desligada e sem registro retroativo'
    $earlyHtml=[Net.WebUtility]::HtmlDecode([IO.File]::ReadAllText($early.ReportPath,$utf8))
    Assert-W5 ($earlyHtml.Contains('Qualidade não avaliada na configuração atual.') -and
        -not $earlyHtml.Contains('Corpus sintético de qualidade')) 'HTML desligado sem zeros artificiais de qualidade'
    $cfg.Ai.Enabled=$true;$cfg.Mode='Concurrent'
    $run=& $entry -Multichannel -Name $lab -MultichannelConfiguration $cfg -MaxPolls 900
    Assert-W5 ($run.TeamsComplete -and $run.OutlookComplete -and $run.CalendarComplete -and $run.Ai.State -ceq 'Simulated' -and
        $run.ReportFailures -eq 0) 'integração concorrente dos quatro canais'
    $observed=@($run.Ai.Rows.channel | Sort-Object -Unique)
    Assert-W5 ($observed.Count -eq 4 -and $run.Ai.Quality.Count -eq 24 -and ($run.Ai.Rows | Measure-Object calls -Sum).Sum -gt 0) 'reconciliação dos quatro canais e qualidade do relatório'
    $summary=$run.Calendar.Summary
    Assert-W5 ($summary.Observations -eq 34 -and $summary.Revisions -eq 22 -and $summary.OccupiedMinutes -eq 810 -and
        $summary.ConflictMinutes -eq 30 -and $null -eq $summary.OccupancyPercent) 'ocupação determinística e cobertura preservadas'
    $store=Open-W5 $lab -ReadOnly
    try {
        $count=Get-W5Sql $store 'SELECT count(*) FROM ai_work'
        $earlyCount=[long]$early.Outlook.Summary.Observations
        $old=Get-W5Sql $store @"
SELECT count(*) FROM ai_work w JOIN outlook_observation o ON o.instance=w.scope AND o.message=w.subject AND o.revision=w.revision
WHERE w.domain='Outlook' AND o.seq<=$earlyCount AND o.disposition IN ('Accepted','Correction')
"@
        Assert-W5 ($old -eq 0 -and $count -eq ($run.Ai.Rows | Measure-Object total -Sum).Sum) 'SQL e Insights sem retroatividade'
        $duplicates=Get-W5Sql $store @'
SELECT count(*) FROM (
 SELECT scope,subject,revision,task FROM ai_work WHERE domain='Calendar' GROUP BY scope,subject,revision,task HAVING count(*)>1)
'@
        Assert-W5 ($duplicates -eq 0 -and (Get-W5Sql $store 'SELECT count(*) FROM ai_work WHERE state IN (''Pending'',''Reserved'')') -eq 0) 'sem duplicação de calendários ou fila órfã'
        $cols=Get-W5Sql $store 'PRAGMA table_info(ai_work)' Rows
        Assert-W5 (@($cols | Where-Object { $_.name -match '(?i)body|text|title|raw|secret|credential' }).Count -eq 0 -and
            (Get-W5Sql $store 'SELECT count(*) FROM ai_work WHERE state=''Succeeded'' AND evidence=''signal-1''') -gt 0 -and
            (Get-W5Sql $store 'SELECT count(*) FROM ai_work WHERE simulated_cost>charged OR charged>estimated') -eq 0) 'minimização, evidência opaca e custo reconciliado'
        & (Get-Module TFI.Persistence) {param($s) Assert-TfiIntegrity $s.Connection} $store
        Assert-W5 ((Get-W5Sql $store 'PRAGMA user_version') -eq 6) 'SQLite schema 6 íntegro'
    } finally { Close-TfiPersistence $store }

    $html=[IO.File]::ReadAllText($run.ReportPath,$utf8)
    $csp=[Net.WebUtility]::HtmlDecode([regex]::Match($html,'http-equiv="Content-Security-Policy" content="([^"]+)"').Groups[1].Value)
    $crypto=[Security.Cryptography.SHA256]::Create()
    try {
        foreach ($tag in @('script','style')) {
            $fragment=[regex]::Match($html,('(?s)<{0}>(.*?)</{0}>' -f $tag))
            $digest=[Convert]::ToBase64String($crypto.ComputeHash($utf8.GetBytes($fragment.Groups[1].Value)))
            Assert-W5 ($fragment.Success -and $csp.Contains("'sha256-$digest'")) "CSP $tag reconciliada"
        }
    } finally {$crypto.Dispose()}
    $decoded=[Net.WebUtility]::HtmlDecode($html)
    Assert-W5 ($html.Contains('data-channel="ai"') -and $html.Contains('<meter') -and $html.Contains('id="cal-heat"') -and
        $decoded.Contains('Corpus sintético de qualidade') -and $csp.Contains("connect-src 'none'") -and
        -not $html.Contains('shared-calendar') -and -not $html.Contains('sim:present') -and -not $html.Contains('signal-1')) 'HTML com qualidade, navegação e dados minimizados'

    $cfg.Ai.Routing[0].PromptVersion='1.1';$cfg.Ai.Routing[0].ExplicitProfile='minimal';$cfg.Ai.Enabled=$false
    $store=Open-W5 $lab
    try { $rollback=Invoke-TfiMultichannel $store (ConvertTo-TfiMultichannelSettings $cfg) 900 }
    finally { Close-TfiPersistence $store }
    Assert-W5 ($rollback.Ai.State -ceq 'Disabled' -and $rollback.Ai.Quality.Count -eq 0 -and
        ($rollback.Ai.Rows | Measure-Object total -Sum).Sum -eq $count -and
        $rollback.Calendar.Summary.OccupiedMinutes -eq $summary.OccupiedMinutes -and
        $rollback.Outlook.Summary.Revisions -eq $run.Outlook.Summary.Revisions -and
        $rollback.TeamsComplete) 'rollback prospectivo sem reclassificação ou alteração do núcleo'

    $cfg=New-W5Config;$cfg.Ai.Enabled=$true;$cfg.Calendar.Enabled=$true
    $cfg.Ai.Limits.DailyCalls=1
    $s=ConvertTo-TfiMultichannelSettings $cfg
    $recoveryLab=New-W5Name;$recovery=Open-W5 $recoveryLab -Create
    $recoveryId=$null
    try {
        Assert-W5Refusal 'TFI_DB_IN_USE' {Open-W5 $recoveryLab}
        $runId=Start-TfiAiLedger $recovery $s.Ai
        $session=New-TfiCalendarSession $recovery $s.Calendar.Sources[0] $s.Calendar
        Assert-W5Refusal 'TFI_CAL_BEFORE_COMMIT' {Invoke-TfiCalendarBatch $session 3 -Fault BeforeCommit}
        Assert-W5 ((Get-W5Sql $recovery 'SELECT count(*) FROM ai_work') -eq 0 -and (Get-TfiCalendarState $session).position -eq 0) 'fila reverte junto com revisão e cursor'
        $null=Invoke-TfiCalendarBatch $session 7
        $work=Get-W5Sql $recovery 'SELECT * FROM ai_work ORDER BY id LIMIT 1' Row
        $recoveryId=$work.id
        $route=$s.Ai.Routes[$work.channel]
        $req=New-TfiAiRequest $route $s.Ai.Fingerprint $work.signal $work.baseline
        Assert-W5 (Reserve-TfiAiWork $recovery $work $route $s.Ai $runId (Get-TfiAiInputUnits $req)) 'reserva durável antes do adaptador'
    } finally {Close-TfiPersistence $recovery}
    $recovery=Open-W5 $recoveryLab
    $backupName='wave05-backup-'+[guid]::NewGuid().ToString('N')
    try {
        $runId=Start-TfiAiLedger $recovery $s.Ai
        Invoke-TfiAiDrain $recovery $s.Ai $runId
        $got=Get-W5Sql $recovery "SELECT state,charged,estimated FROM ai_work WHERE id=$recoveryId" Row
        Assert-W5 ($got.state -ceq 'Interrupted' -and $got.charged -eq $got.estimated -and $got.charged -gt 0 -and
            (Get-W5Sql $recovery "SELECT count(*) FROM ai_work WHERE state='Quota'") -gt 0) 'retomada mantém reserva, cota e proíbe repetição'
        $null=Backup-TfiPersistence $recovery $backupName
    } finally {Close-TfiPersistence $recovery}
    $restoreLab=New-W5Name
    $null=Restore-TfiPersistence -BackupName $backupName -Name $restoreLab -Multichannel -OutlookSemantic -Calendar -Ai
    $restored=Open-W5 $restoreLab -ReadOnly
    try {
        Assert-W5 ((Get-W5Sql $restored "SELECT charged FROM ai_work WHERE id=$recoveryId") -eq $got.charged -and
            (Get-W5Sql $restored 'PRAGMA user_version') -eq 6) 'backup e restauração preservam a reconciliação'
        & (Get-Module TFI.Persistence) {param($st) Assert-TfiIntegrity $st.Connection} $restored
    } finally {Close-TfiPersistence $restored}
    Assert-W5Refusal 'TFI_DB_MULTI_SCOPE' {Open-TfiPersistence -Name $restoreLab -Multichannel -OutlookSemantic -Calendar}
    Assert-W5Refusal 'TFI_DB_SCHEMA_INCOMPATIBLE' {
        Restore-TfiPersistence -BackupName $backupName -Name ('wave04-cal-'+[guid]::NewGuid().ToString('N')) -Multichannel -OutlookSemantic -Calendar
    }

    $cfg=New-W5Config;$cfg.Ai.Enabled=$true;$cfg.Calendar.Enabled=$true
    $cfg.Ai.Profiles[0].Scenario='Timeout';$cfg.Ai.Limits.FailureThreshold=1
    $limits=ConvertTo-TfiMultichannelSettings $cfg
    $limitLab=New-W5Name
    $limitStore=Open-W5 $limitLab -Create
    try {
        $runId=Start-TfiAiLedger $limitStore $limits.Ai
        $session=New-TfiCalendarSession $limitStore $limits.Calendar.Sources[0] $limits.Calendar
        $null=Invoke-TfiCalendarBatch $session 7
        Invoke-TfiAiDrain $limitStore $limits.Ai $runId
        Assert-W5 ((Get-W5Sql $limitStore "SELECT count(*) FROM ai_work WHERE state='Timeout'") -eq 1 -and
            (Get-W5Sql $limitStore "SELECT count(*) FROM ai_work WHERE state='CircuitOpen'") -gt 0) 'timeout simulado e circuito aberto'
        & (Get-Module TFI.Persistence) {
            param($st)
            Invoke-TfiSql $st.Connection "UPDATE ai_work SET finished_utc='2020-01-01T00:00:00.0000000Z' WHERE state='Timeout'"
        } $limitStore
        $null=Invoke-TfiCalendarBatch $session 7
        Invoke-TfiAiDrain $limitStore $limits.Ai $runId
        Assert-W5 ((Get-W5Sql $limitStore "SELECT count(*) FROM ai_work WHERE state='Timeout'") -eq 2) 'após cooldown, novo trabalho testa o circuito'
        $cfg.Ai.Limits.PerCall=1
        $budget=(ConvertTo-TfiMultichannelSettings $cfg).Ai
        $runId=Start-TfiAiLedger $limitStore $budget
        $null=Invoke-TfiCalendarBatch $session 7
        Invoke-TfiAiDrain $limitStore $budget $runId
        Assert-W5 ((Get-W5Sql $limitStore "SELECT count(*) FROM ai_work WHERE state='Budget' AND started_utc IS NULL AND charged=0") -gt 0) 'orçamento insuficiente bloqueia a tentativa'
        $cfg.Ai.Limits.PerCall=1500;$cfg.Ai.Limits.CallsPerMinute=1
        $cfg.Ai.Limits.FailureThreshold=100
        $rate=(ConvertTo-TfiMultichannelSettings $cfg).Ai
        $runId=Start-TfiAiLedger $limitStore $rate
        $independent=New-TfiCalendarSession $limitStore $limits.Calendar.Sources[1] $limits.Calendar
        $null=Invoke-TfiCalendarBatch $independent 7
        Invoke-TfiAiDrain $limitStore $rate $runId
        Assert-W5 ((Get-W5Sql $limitStore "SELECT count(*) FROM ai_work WHERE state='RateLimit' AND started_utc IS NULL") -gt 0) 'limite por minuto permanece após troca de configuração'
    } finally {Close-TfiPersistence $limitStore}

    Assert-W5 (@(git status --porcelain -uall).Count -eq 0) 'workspace preservado'
    Write-Host "RELATORIO_ACEITE $($run.ReportPath)"
    Write-Host ('WAVE05_RESULT '+(ConvertTo-Json -Compress -Depth 5 ([pscustomobject]@{Rows=$run.Ai.Rows;QualityPartitions=$run.Ai.Quality.Count
        Work=$count;Channels=$observed;CalendarOccupiedMinutes=$summary.OccupiedMinutes;CalendarConflictMinutes=$summary.ConflictMinutes})))
    Write-Host "WAVE05_OK checks=$script:tfiWave05Checks sha=$ExpectedSha tree=$ExpectedTree"
} finally {Pop-Location}
