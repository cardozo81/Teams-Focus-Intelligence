#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='bd203aedfbf374c3087437a6c9130e9083af2fd8'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/project/ROADMAP.md','docs/engineering/TFI-WAVE-04A2.md',
        'src/OutlookSynthetic.ps1','src/MultichannelSynthetic.ps1','src/HeterogeneousSynthetic.ps1','src/MultichannelReporting.ps1','src/Start-TfiMultichannelMonitor.ps1',
        'config/multichannel.concurrent.synthetic.example.json','tests/engineering/Test-TfiWave04A2.ps1','tests/engineering/Measure-TfiWave04A2.ps1',
        'src/OutlookSemanticCandidate.ps1','config/outlook/semantic.candidate.json','synthetic-data/outlook/semantic.candidate.json')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    $tokens=$null;$errors=$null
    foreach ($file in @($delta | Where-Object { $_ -like '*.ps1' })) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $file))
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_GATE_ENCODING' }
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha"
    Write-Host 'PRESERVADO: 49 verificações nos SHAs 23c6fcd/b6183fb. Novos contrastes de aquisição e relatório; não repetir suites dos motores.'
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    $script:checks=0
    function Assert-W42($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE04A2_FAILED '+$Label) }
        $script:checks++; Write-Host ('APROVADO: '+$Label)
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
    $default=Read-TfiSyntheticFixture 'config/multichannel.concurrent.synthetic.example.json'
    $settings=ConvertTo-TfiMultichannelSettings $default
    Assert-W42 ($settings.Mode -ceq 'Sequential' -and -not $settings.Outlook.Enabled) '1.1 conserva opt-in e sequencial padrão'
    $bad=New-W42Config;$bad.Workers=3
    Assert-W42Fault { ConvertTo-TfiMultichannelSettings $bad } 'TFI_MULTI_CONFIG'
    $bad=New-W42Config;$bad.BatchSize=7;$bad.MaxBacklog=7
    Assert-W42Fault { ConvertTo-TfiMultichannelSettings $bad } 'TFI_MULTI_CREDIT'
    $expected=$null
    foreach ($mode in @('Sequential','Concurrent')) {
        $cfg=New-W42Config $mode
        $settings=ConvertTo-TfiMultichannelSettings $cfg
        $lab='wave04-'+[guid]::NewGuid().ToString('N')
        $store=Open-TfiPersistence -Name $lab -Create -Multichannel -MaxBatch $settings.BatchSize
        try {
            $run=Invoke-TfiMultichannel $store $settings 600
            Assert-W42 ($run.TeamsComplete -and $run.OutlookComplete -and $run.Teams.Frontier.Critical -eq 8 -and $run.Teams.Frontier.Analytical -eq 8 -and
                $run.Outlook.Summary.Observations -eq 19 -and $run.Outlook.Summary.CurrentMessages -eq 12) ('conclusão '+$mode)
            Assert-W42 (@($run.Sources | Where-Object { $_.Failures -ne 0 -or $_.Timeouts -ne 0 -or $_.Latency.Acquisition.Count -eq 0 }).Count -eq 0) ('telemetria por domínio '+$mode)
            if ($mode -ceq 'Sequential') {
                Assert-W42 ($run.PeakSlots -eq 1 -and $run.PeakCredits -eq $settings.BatchSize) 'limites sequenciais'
                $expected=Get-W42Domain $run
            } else {
                Assert-W42 ($run.PeakSlots -eq 2 -and $run.PeakCredits -le 2*$settings.BatchSize -and $run.PeakCredits -le $settings.MaxBacklog) 'slots e reservas concorrentes'
                Assert-W42 ((Get-W42Domain $run) -ceq $expected) 'equivalência canônica entre domínios e modos'
                $path=Write-TfiMultichannelReport $store $lab $run.Teams $run.Outlook $run.TeamsState $run.OutlookState $run.Mode
                $html=[IO.File]::ReadAllText($path)
                $csp=[Net.WebUtility]::HtmlDecode([regex]::Match($html,'http-equiv="Content-Security-Policy" content="([^"]+)"').Groups[1].Value)
                $sha=[Security.Cryptography.SHA256]::Create()
                try {
                    $scriptMatch=[regex]::Match($html,'(?s)<script>(.*?)</script>')
                    $styleMatch=[regex]::Match($html,'(?s)<style>(.*?)</style>')
                    $scriptHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($scriptMatch.Groups[1].Value)))
                    $styleHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($styleMatch.Groups[1].Value)))
                } finally { $sha.Dispose() }
                Assert-W42 ($scriptMatch.Success -and $styleMatch.Success -and $csp.Contains("'sha256-$scriptHash'") -and $csp.Contains("'sha256-$styleHash'") -and
                    $csp.Contains("connect-src 'none'") -and -not $csp.Contains("'unsafe-inline'")) 'CSP e hashes do painel pai'
                Assert-W42 ($html.Contains('AQUISIÇÃO CONCORRENTE') -and $html.Contains('id="involvement"') -and $html.Contains('id="party-chart"') -and
                    $html.Contains('id="notice-chart"') -and $html.Contains('data-attention=') -and $html.Contains('tfi-v1?') -and $html.Contains('sandbox="allow-scripts"')) 'HTML: dimensões, navegação e fragmento de filtros'
                Write-Host "RELATORIO_ACEITE $path"
                $again=Invoke-TfiMultichannel $store $settings 600
                Assert-W42 ($again.TeamsComplete -and $again.OutlookComplete -and (Get-W42Domain $again) -ceq $expected -and
                    @($again.Sources | Where-Object { $_.Observations -ne 0 }).Count -eq 0) 'retomada concorrente sem duplicação'
            }
            Assert-W42Integrity $store
            Write-Host ('WAVE04A2_RUN '+(ConvertTo-Json -InputObject ([pscustomobject]@{Mode=$run.Mode;ElapsedMs=$run.ElapsedMs;PeakSlots=$run.PeakSlots;PeakCredits=$run.PeakCredits;Resources=$run.Resources;Sources=$run.Sources}) -Depth 8 -Compress))
        } finally { Close-TfiPersistence $store }
    }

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
    Write-Host "WAVE04A2_OK checks=$script:checks SHA=$ExpectedSha"
} finally { Pop-Location }
