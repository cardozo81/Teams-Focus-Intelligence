#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree,
    [Parameter(Mandatory)][ValidatePattern('\Awave04-[a-f0-9]{32}\z')][string]$ResumeLab)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='24757aaae449fe68b63c72943387f563f24421f5'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/engineering/TFI-WAVE-04A2.md','tests/engineering/Test-TfiWave04A2Residual.ps1')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    $tokens=$null;$errors=$null
    foreach ($file in @($delta | Where-Object { $_ -like '*.ps1' })) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $file))
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_GATE_ENCODING' }
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha"
    Write-Host 'PRESERVADO: 49 verificações da 4A.1, 11 da 4A.2 e diagnóstico HTML 9/9 no SHA 24757aa. Retomar laboratório existente sem reconstrução.'
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    [int]$script:Wave04A2ResidualAssertionCount=0
    function Assert-W42($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE04A2_FAILED '+$Label) }
        $script:Wave04A2ResidualAssertionCount++; Write-Host ('APROVADO: '+$Label)
    }
    function Assert-W42Fault([scriptblock]$Action,[string]$Expected) {
        $caught=$null
        try { $null=& $Action } catch { $caught=$_.Exception.GetBaseException().Message }
        Assert-W42 ($caught -ceq $Expected) ('recusa '+$Expected)
    }
    function New-W42Config([string]$Mode='Concurrent') {
        $cfg=Read-TfiSyntheticFixture 'config/multichannel.concurrent.synthetic.example.json'
        $cfg.Mode=$Mode;$cfg.Outlook.Enabled=$true;$cfg.PollMilliseconds=100
        $cfg
    }
    function Get-W42Domain($Run) {
        ConvertTo-Json -InputObject ([pscustomobject]@{
            Teams=[pscustomobject]@{Summary=$Run.Teams.Summary;Rows=$Run.Teams.Rows;Detail=$Run.Teams.Detail;ClassificationVersions=$Run.Teams.ClassificationVersions}
            Outlook=[pscustomobject]@{Summary=$Run.Outlook.Summary;Rows=$Run.Outlook.Rows;Dispositions=$Run.Outlook.Dispositions}
        }) -Depth 12 -Compress
    }
    function Assert-W42Integrity($Store) {
        & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $Store
    }
    # Reutilizar exclusivamente o laboratório sintético informado pelo operador.
    # Não criar banco novo nem repetir aquisição inicial; validar fronteiras antes de retomar.
    $cfg=New-W42Config
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab=$ResumeLab
    Write-Host "WAVE04A2_RESUME_LAB $lab"
    $store=Open-TfiPersistence -Name $lab -Multichannel -MaxBatch $settings.BatchSize
    try {
        $teamsId=$settings.TeamsSettings.Sources[0].InstanceId
        $outlookId=$settings.Outlook.InstanceId
        $state=Get-TfiPersistenceState $store $teamsId
        $mailState=& (Get-Module TFI.Persistence) {
            param($db,$id)
            Invoke-TfiSql $db.Connection 'SELECT * FROM outlook_instance WHERE instance=@instance' @{instance=$id} Row
        } $store $outlookId
        if ($null -eq $state -or $null -eq $mailState -or $state.confirmed -ne 8 -or $state.projected -ne 8 -or
            $mailState.confirmed -ne 19 -or $mailState.position -ne 19) { throw 'TFI_WAVE04A2_RESUME_STATE' }
        $out=New-TfiOutlookSession $store $settings.Outlook
        $run=[pscustomobject]@{Teams=(Get-TfiSyntheticInsights $store $teamsId);Outlook=(Get-TfiOutlookInsights $out)}
        if ($run.Teams.Frontier.Critical -ne 8 -or $run.Teams.Frontier.Analytical -ne 8 -or
            $run.Outlook.Summary.Observations -ne 19 -or $run.Outlook.Summary.Revisions -ne 17 -or $run.Outlook.Summary.CurrentMessages -ne 12) { throw 'TFI_WAVE04A2_RESUME_STATE' }
        $expected=Get-W42Domain $run
        Write-Host 'SETUP_OK estado durável reutilizado Teams 8/8; Outlook 19 observações'
        $path=& (Get-Module TFI.Persistence) {
            param($db)
            $directory=Join-Path $db.Directory 'reports'
            Assert-TfiPrivateAcl $directory $true
            $target=Join-Path $directory 'multichannel.html'
            Assert-TfiDbFiles $target
            if (-not [IO.File]::Exists($target)) { throw 'TFI_WAVE04A2_REPORT_MISSING' }
            $target
        } $store
        $html=[IO.File]::ReadAllText($path)

        # O renderer codifica os caracteres do rótulo com HtmlEncode.
        # Decodificar somente o texto do cabeçalho, sem transformar srcdoc em markup pai.
        $header=[regex]::Match($html,'(?s)<header><small>([^<]*)</small>')
        $label=[Net.WebUtility]::HtmlDecode($header.Groups[1].Value)
        $js=[regex]::Match($html,'(?s)<script>(.*?)</script>')
        $htmlDiagnostics=[ordered]@{
            Mode=($header.Success -and $label -ceq 'TFI · LABORATÓRIO SINTÉTICO · AQUISIÇÃO CONCORRENTE')
            Involvement=$html.Contains('id="involvement"')
            PartyChart=$html.Contains('id="party-chart"')
            NoticeChart=$html.Contains('id="notice-chart"')
            AttentionData=$html.Contains('data-attention=')
            Fragment=($js.Success -and $js.Groups[1].Value.Contains('tfi-v1?'))
            Sandbox=$html.Contains('sandbox="allow-scripts"')
            TeamsNavigation=$html.Contains('href="#teams" data-channel="teams"')
            OutlookNavigation=$html.Contains('href="#outlook" data-channel="outlook"')
        }
        Write-Host ('WAVE04A2_HTML_DIAG '+(ConvertTo-Json -InputObject ([pscustomobject]$htmlDiagnostics) -Compress))
        Assert-W42 (@($htmlDiagnostics.Values | Where-Object { -not $_ }).Count -eq 0) 'HTML: dimensões, navegação e fragmento de filtros; rótulo decodificado'
        # Reconciliar todas as linhas reais com o modelo e verificar os quatro novos atributos.
        $rows=[regex]::Matches($html,'<tr data-basis="(History|Current)" data-direction="([^"]*)" data-folder="([^"]*)" data-value="([0-9]+)" data-day="([^"]*)" data-category="([^"]*)" data-priority="([^"]*)" data-involvement="([^"]*)" data-party="([^"]*)" data-attention="([^"]*)" data-notice="([^"]*)">')
        $totals=@{History=0L;Current=0L}
        foreach ($m in $rows) { $totals[$m.Groups[1].Value]+=[long]$m.Groups[4].Value }
        Assert-W42 ($rows.Count -eq $run.Outlook.Rows.Count -and $totals.History -eq 17 -and $totals.Current -eq 12) 'dimensões HTML reconciliadas com 17 revisões e 12 mensagens vigentes'
        $fields=@('basis','direction','folder','value','business_day','category','priority','involvement','party_scope','attention','meeting_notice')
        for ($i=0;$i -lt $rows.Count;$i++) {
            $modelRow=$run.Outlook.Rows[$i]
            for ($k=0;$k -lt $fields.Count;$k++) {
                $field=$fields[$k]
                if ([Net.WebUtility]::HtmlDecode($rows[$i].Groups[$k+1].Value) -cne [string]$modelRow.$field) { throw 'TFI_WAVE04A2_HTML_ROW' }
            }
        }
        Assert-W42 $true 'valores das dimensões por linha equivalentes ao Insights'
        Write-Host "RELATORIO_ACEITE $path"
        $again=Invoke-TfiMultichannel $store $settings 600
        Assert-W42 ($again.TeamsComplete -and $again.OutlookComplete -and (Get-W42Domain $again) -ceq $expected -and
            @($again.Sources | Where-Object { $_.Observations -ne 0 }).Count -eq 0) 'retomada concorrente sem duplicação'
        Assert-W42Integrity $store
        Write-Host ('WAVE04A2_RESUME '+(ConvertTo-Json -InputObject ([pscustomobject]@{Teams=$again.Teams.Summary;Outlook=$again.Outlook.Summary;NewObservations=@($again.Sources.Observations)}) -Depth 6 -Compress))
    } finally { Close-TfiPersistence $store }

    # Tokens e payload de Outlook: testar antes de qualquer avanço durável.
    $cfg=New-W42Config;$cfg.Teams.Enabled=$false;$cfg.BatchSize=1
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch 1
    try {
        $out=New-TfiOutlookSession $store $settings.Outlook
        $state=Get-TfiOutlookState $out
        $batch=Get-TfiOutlookBatch $out $state 1
        $bad=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $batch -Depth 8 -Compress)
        $bad.Events[0].MessageId='tampered'
        Assert-W42Fault { Invoke-TfiOutlookBatch $out 1 -AcquiredBatch $bad } 'TFI_OUT_STALE'
        $null=Invoke-TfiOutlookBatch $out 1 -AcquiredBatch $batch
        Assert-W42Fault { Invoke-TfiOutlookBatch $out 1 -AcquiredBatch $batch } 'TFI_OUT_STALE'
        Assert-W42 ((Get-TfiOutlookState $out).confirmed -eq 1) 'payload divergente e retorno obsoleto não avançam cursor'
    } finally { Close-TfiPersistence $store }

    # Prova de avanço independente: prender somente a primeira aquisição Outlook.
    $cfg=New-W42Config;$cfg.BatchSize=1;$cfg.Teams.ScenarioIds=@('SIM-001');$cfg.TimeoutMilliseconds=60000
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch 1
    $original=$script:TfiHeterogeneousWorker;$ready=$null;$release=$null
    try {
        $key='Local\TFI-Wave04-'+[guid]::NewGuid().ToString('N')
        $ready=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$key+'-ready')
        $release=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$key+'-release')
        $insert=@'
    if ($req.Channel -ceq 'Outlook' -and $req.Sequence -eq 1) {
        $readyGate=[Threading.EventWaitHandle]::OpenExisting('__KEY__-ready')
        $releaseGate=[Threading.EventWaitHandle]::OpenExisting('__KEY__-release')
        try {
            $null=$readyGate.Set()
            if (-not $releaseGate.WaitOne(45000)) { throw 'TFI_TEST_BARRIER_TIMEOUT' }
        } finally { $releaseGate.Dispose();$readyGate.Dispose() }
    }
'@
        $needle='$req=ConvertFrom-Json -InputObject $RequestJson'
        $body=$original.ToString()
        if (-not $body.Contains($needle)) { throw 'TFI_TEST_BARRIER_SEAM' }
        $script:TfiHeterogeneousWorker=[scriptblock]::Create($body.Replace($needle,$needle+[char]10+$insert.Replace('__KEY__',$key)))
        $proof=@{Released=$false};$teamRead=Get-Command Get-TfiPersistenceState;$outRead=Get-Command Get-TfiOutlookState
        $publisher={
            param($team,$out,$ts,$os)
            if (-not $proof.Released -and $ready.WaitOne(0) -and (& $teamRead $store $team.Entry.InstanceId).confirmed -eq 1 -and (& $outRead $out).confirmed -eq 0) {
                $proof.Released=$true;$null=$release.Set()
            }
        }.GetNewClosure()
        $run=Invoke-TfiHeterogeneousSupervisor $store $settings 700 -Publish $publisher -ReportSeconds 1
        Assert-W42 ($proof.Released -and $run.TeamsComplete -and $run.OutlookComplete -and $run.PeakSlots -eq 2 -and $run.ReportFailures -eq 0) 'Teams confirma enquanto Outlook aguarda barreira controlada'
        Assert-W42Integrity $store
    } finally {
        $script:TfiHeterogeneousWorker=$original
        if ($null -ne $release) { $null=$release.Set();$release.Dispose() }
        if ($null -ne $ready) { $ready.Dispose() }
        Close-TfiPersistence $store
    }

    # Falha parcial inversa e retomada; Teams não deve ser interrompido pelo Outlook.
    $cfg=New-W42Config;$cfg.Teams.ScenarioIds=@('SIM-001','SIM-003');$cfg.OutlookUnavailable=$true
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch $settings.BatchSize
    try {
        $failed=Invoke-TfiMultichannel $store $settings 600
        Assert-W42 ($failed.TeamsComplete -and $failed.Teams.Summary.Observations -eq 2 -and -not $failed.OutlookComplete -and
            $failed.OutlookState -ceq 'RetryExhausted' -and $failed.Outlook.Position -eq 0 -and $failed.Outlook.Availability -ceq 'Unavailable') 'Outlook indisponível não bloqueia Teams'
        $cfg.OutlookUnavailable=$false;$settings=ConvertTo-TfiMultichannelSettings $cfg
        $run=Invoke-TfiMultichannel $store $settings 600
        Assert-W42 ($run.TeamsComplete -and $run.Teams.Summary.Observations -eq 2 -and $run.OutlookComplete -and $run.Outlook.Summary.Observations -eq 19) 'Outlook recupera sem reprocessar Teams'
        $saved=$store.MaxBytes
        try {
            $store.MaxBytes=1L
            $blocked=Invoke-TfiMultichannel $store $settings 1
            Assert-W42 (@($blocked.Sources | Where-Object { $_.State -cne 'Backpressure' -or $_.Acquisitions -ne 0 }).Count -eq 0) 'bloqueio global por orçamento reduzido'
        } finally { $store.MaxBytes=$saved }
        Assert-W42Integrity $store
    } finally { Close-TfiPersistence $store }

    # Falha Teams no novo orquestrador (a prova 1.0 não substitui este contraste).
    $cfg=New-W42Config;$cfg.Teams.ScenarioIds=@('SIM-022')
    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    $smoke=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $lab -MultichannelConfiguration $cfg -MaxPolls 600
    Assert-W42 ($smoke.Mode -ceq 'Concurrent' -and $smoke.TeamsState -ceq 'RetryExhausted' -and $smoke.OutlookComplete -and
        $smoke.Outlook.Summary.Observations -eq 19 -and $smoke.ReportFailures -eq 0 -and [IO.File]::Exists($smoke.ReportPath)) 'entrada única concorrente e falha Teams isolada'
    # Quarentena e parada: apenas Outlook, sem alterar o corpus ou esquema.
    $cfg=New-W42Config;$cfg.Teams.Enabled=$false;$cfg.OutlookDelayMilliseconds=900;$cfg.TimeoutMilliseconds=100
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab='wave04-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch $settings.BatchSize
    try {
        $timed=Invoke-TfiMultichannel $store $settings 200
        Assert-W42 (-not $timed.OutlookComplete -and $timed.Outlook.Position -eq 0 -and $timed.Outlook.Summary.Observations -eq 0 -and
            $timed.Sources[0].Timeouts -eq 3 -and $timed.PeakSlots -eq 1) 'timeout Outlook não confirma dados nem repõe slot ativo'
        $cfg.TimeoutMilliseconds=30000;$settings=ConvertTo-TfiMultichannelSettings $cfg
        $stopped=Invoke-TfiMultichannel $store $settings 1
        Assert-W42 ($stopped.OutlookState -ceq 'StoppedPending' -and $stopped.Outlook.Position -eq 0 -and $stopped.Outlook.Summary.Observations -eq 0) 'parada descarta aquisição pendente'
        $cfg.OutlookDelayMilliseconds=0;$settings=ConvertTo-TfiMultichannelSettings $cfg
        $recovered=Invoke-TfiMultichannel $store $settings 600
        Assert-W42 ($recovered.OutlookComplete -and $recovered.Outlook.Summary.Observations -eq 19) 'recuperação do cursor após timeout e parada'
        Assert-W42Integrity $store
    } finally { Close-TfiPersistence $store }

    # Qualificar o próximo método em corpus independente, sem promover para o runtime persistente.
    . (Join-Path $root 'src/OutlookSemanticCandidate.ps1')
    $profile=New-TfiSemanticCandidateProfile (Read-TfiSyntheticFixture 'config/outlook/semantic.candidate.json')
    $fixture=Read-TfiSyntheticFixture 'synthetic-data/outlook/semantic.candidate.json'
    Assert-TfiOutlookFields $fixture @('Schema','Cases')
    Assert-W42 ($fixture.Schema -ceq 'TFI.Outlook.SemanticCorpus/2.0-candidate' -and $fixture.Cases.Count -eq 26) 'corpus candidato independente e rotulado'
    $previous=[Collections.Generic.List[object]]::new();$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $matrix=@{}
    foreach ($case in $fixture.Cases) {
        Assert-TfiOutlookFields $case @('Event','Expected')
        Assert-TfiOutlookFields $case.Expected @('Category','Priority','Attention','Reason','Involvement','DeadlineLocal','ResponseLink','PartyScope')
        if (-not $seen.Add($case.Event.MessageId)) { throw 'TFI_SEM_CANDIDATE_DUPLICATE' }
        $result=Get-TfiSemanticCandidateDecision $case.Event $profile ($previous.ToArray())
        foreach ($field in @('Category','Priority','Attention','Reason','Involvement','DeadlineLocal','ResponseLink','PartyScope')) {
            if ($result.$field -cne $case.Expected.$field) {
                Write-Host ('WAVE04A2_SEM_DIAG '+(ConvertTo-Json -InputObject ([pscustomobject]@{Id=$case.Event.MessageId;Field=$field;Expected=$case.Expected.$field;Actual=$result.$field}) -Compress))
                throw 'TFI_SEM_CANDIDATE_LABEL'
            }
        }
        Assert-W42 ($result.Method -ceq 'outlook-rules-2.0-candidate' -and $result.Completion -ceq 'Unknown' -and
            $result.ConfigurationFingerprint -ceq $profile.Fingerprint) ('semântica candidata '+$case.Event.MessageId)
        $k=$case.Expected.Category+'|'+$result.Category
        if (-not $matrix.ContainsKey($k)) { $matrix[$k]=0 }
        $matrix[$k]++;$previous.Add($case.Event)
    }
    Write-Host ('WAVE04A2_SEM_MATRIX '+(ConvertTo-Json -InputObject $matrix -Compress))
    $changed=Read-TfiSyntheticFixture 'config/outlook/semantic.candidate.json'
    $changed.DemandPhrases=@($changed.DemandPhrases)+@('gentileza avaliar')
    $personal=New-TfiSemanticCandidateProfile $changed
    $example=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $fixture.Cases[0].Event -Depth 8 -Compress)
    $example.Body='Gentileza avaliar o documento.'
    $baseDecision=Get-TfiSemanticCandidateDecision $example $profile
    $newDecision=Get-TfiSemanticCandidateDecision $example $personal
    Assert-W42 ($baseDecision.Category -ceq 'Informational' -and $newDecision.Category -ceq 'OperationalDemand' -and
        $personal.Fingerprint -cne $profile.Fingerprint) 'personalização literal versionada sem alteração retroativa'
    $unsafe=Read-TfiSyntheticFixture 'config/outlook/semantic.candidate.json'
    $unsafe.Aliases=@('usuario@real.example.com')
    Assert-W42Fault { New-TfiSemanticCandidateProfile $unsafe } 'TFI_SEM_CANDIDATE_ADDRESS'

    Assert-W42 (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "WAVE04A2_RESIDUAL_OK checks=$script:Wave04A2ResidualAssertionCount SHA=$ExpectedSha"
} finally { Pop-Location }
