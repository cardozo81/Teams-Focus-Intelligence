#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
      [string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'),
      [string]$ResidualFrom,[ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$ResumeLab,
      [ValidatePattern('\A[a-f0-9]{32}\z')][string]$DatabaseId,
      [ValidatePattern('\A[A-Fa-f0-9]{64}\z')][string]$QualitySha256)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
Push-Location $root
try {
    $base='f22cd56fee769233eb80cb0b3b88683d42a27815'
    $candidate='c5b34ffa5bf12d1feebd34f53470a15ba88b776d'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess -or
        (git branch --show-current) -cne 'main' -or (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or
        @(git status --porcelain -uall).Count) {throw 'TFI_7B_IDENTITY'}
    git merge-base --is-ancestor $candidate HEAD
    if ($LASTEXITCODE -ne 0 -or (git rev-parse "$candidate^") -cne $base) {throw 'TFI_7B_IDENTITY'}
    $fixes=@(git diff --name-only $candidate HEAD)
    $allowedFixes=@('src/IndependentSemanticQuality.ps1','tests/engineering/Test-TfiWave07B.ps1',
        'tests/engineering/Test-TfiWave07BAnalysis.js','src/modules/TFI.Reporting/assets/workstream-analysis.js',
        'src/modules/TFI.Reporting/assets/workstream-ui.js','AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md',
        'docs/project/ROADMAP.md','docs/engineering/TFI-WAVE-07B.md','contracts/communication/workstream-v1/README.md')
    if ($LASTEXITCODE -ne 0 -or @($fixes | Where-Object {$_ -cnotin $allowedFixes}).Count) {throw 'TFI_7B_FIX_DELTA'}
    $delta=@(git diff --name-only $base HEAD)
    if ($LASTEXITCODE -ne 0 -or $delta.Count -eq 0) {throw 'TFI_7B_DELTA'}
    if (@($delta | Where-Object {$_ -match '^src/modules/TFI.Persistence/|^src/operational/|^contracts/v1/|^tests/engineering/Test-TfiWave07A'}).Count) {throw 'TFI_7B_PROTECTED'}
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    foreach ($file in $delta) {
        $path=Join-Path $root $file
        $item=Get-Item -LiteralPath $path -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'TFI_7B_PATH'}
        $bytes=[IO.File]::ReadAllBytes($path);$null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
        if ($bom -ne ($file -match '\.ps(m)?1$')) {throw "TFI_7B_ENCODING $file"}
        if ($file -match '\.ps(m)?1$') {
            $tokens=$null;$syntax=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$syntax)
            if (@($syntax).Count) {$syntax|Format-List|Out-Host;throw "TFI_7B_PARSER $file"}
        } elseif ($file -clike '*.js') {
            & node --check $path
            if ($LASTEXITCODE -ne 0) {throw "TFI_7B_JS_PARSER $file"}
        }
    }
    Write-Host "TFI_7B_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion) OS=$([Environment]::OSVersion.Version) x64"
    $dir=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07b-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($dir)
    Write-Host "TFI_7B_EVIDENCE $dir"
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    . (Join-Path $root 'src/IndependentSemanticQuality.ps1')
    $script:checks7b=0
    function Assert-7B($Pass,[string]$Check) {
        if (-not $Pass) {throw "TFI_7B_FAIL $Check"}
        $script:checks7b++
        Write-Host "TFI_7B_CHECK $Check"
    }
    function Write-7BJson($Value,[string]$File) {
        $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $Value -Depth 14 -Compress))
        $stream=[IO.File]::Open($File,'CreateNew','Write','None')
        try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
    }
    function Get-7BMailCanonical($Store) {
        & (Get-Module TFI.Persistence) {
            param($s)
            $db=$s.Connection;$tx=Begin-TfiDbTransaction $db $false
            try {
                $rows=[ordered]@{
                    Instance=(Invoke-TfiSql $db 'SELECT * FROM outlook_instance ORDER BY instance' @{} Rows $tx)
                    Revisions=(Invoke-TfiSql $db 'SELECT * FROM outlook_revision ORDER BY instance,message,revision' @{} Rows $tx)
                    Deliveries=(Invoke-TfiSql $db 'SELECT * FROM outlook_delivery ORDER BY instance,delivery' @{} Rows $tx)
                    Observations=(Invoke-TfiSql $db 'SELECT * FROM outlook_observation ORDER BY instance,seq' @{} Rows $tx)}
                $tx.Commit()
                ConvertTo-Json -InputObject $rows -Depth 8 -Compress
            } finally {$tx.Dispose()}
        } $Store
    }
    function Get-7BTopicInput($Store,[string]$Instance) {
        & (Get-Module TFI.Persistence) {
            param($s,$id)
            $db=$s.Connection;$p=@{instance=$id};$tx=Begin-TfiDbTransaction $db $false
            try {
                $frontier=Invoke-TfiSql $db 'SELECT * FROM outlook_instance WHERE instance=@instance' $p Row $tx
                $rows=Invoke-TfiSql $db @'
SELECT message,revision,fingerprint,kind,business_day,method,config_fingerprint,category
FROM outlook_revision r WHERE instance=@instance AND kind<>'Deleted'
 AND revision=(SELECT max(revision) FROM outlook_revision WHERE instance=r.instance AND message=r.message)
ORDER BY message,revision LIMIT 301
'@ $p Rows $tx
                $tx.Commit()
                [pscustomobject]@{Frontier=$frontier;Rows=$rows}
            } finally {$tx.Dispose()}
        } $Store $Instance
    }
    # Avaliação separada: erros de qualidade não críticos são medidos, não ocultados.
    if ([bool]$ResidualFrom -ne [bool]($ResumeLab -and $DatabaseId -and $QualitySha256) -or
        (-not $ResidualFrom -and ($ResumeLab -or $DatabaseId -or $QualitySha256))) {throw 'TFI_7B_RESIDUAL_OPTIONS'}
    if ($ResidualFrom) {
        $prior=Get-Item -LiteralPath $ResidualFrom
        $temp=(Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
        if (-not $prior.PSIsContainer -or ($prior.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $prior.Parent.FullName.TrimEnd('\') -ine $temp -or $prior.Name -cnotmatch '\Atfi-wave07b-[a-f0-9]{32}\z') {throw 'TFI_7B_RESIDUAL_PATH'}
        $qualityFile=Join-Path $prior.FullName 'quality-7b.json'
        if ((Get-Item -LiteralPath $qualityFile).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'TFI_7B_RESIDUAL_PATH'}
        $qualityBytes=[IO.File]::ReadAllBytes($qualityFile)
        $sha256=[Security.Cryptography.SHA256]::Create()
        try {$actual=[BitConverter]::ToString($sha256.ComputeHash($qualityBytes)).Replace('-','')} finally {$sha256.Dispose()}
        if ($actual -ine $QualitySha256) {throw 'TFI_7B_RESIDUAL_HASH'}
        $quality=ConvertFrom-Json -InputObject ($utf8.GetString($qualityBytes))
        Write-Host "TFI_7B_PRESERVED_QUALITY $qualityFile SHA256=$actual"
    } else {
        $quality=Measure-TfiIndependentSemanticQuality
        Write-7BJson $quality (Join-Path $dir 'quality-7b.json')
    }
    foreach ($section in @($quality.Outlook,$quality.Calendar,$quality.Topics,$quality.AiSimulation.Core,$quality.AiSimulation.Assisted)) {
        Assert-7B ($section.Samples -gt 0 -and $section.CriticalViolations -eq 0 -and
            ($section.Matrix | Measure-Object Count -Sum).Sum -eq $section.Samples) 'referencia, matriz e guardas de qualidade'
    }
    Assert-7B ($quality.Outlook.Samples -eq 24 -and $quality.Calendar.Samples -eq 18 -and $quality.Topics.Samples -eq 24 -and
        $quality.AiSimulation.Eligible+$quality.AiSimulation.NotEligible -eq 24) 'corpus independente e elegibilidade'
    Write-Host ('TFI_7B_QUALITY '+(ConvertTo-Json -Compress ([pscustomobject]@{Outlook=$quality.Outlook.Correct;Agenda=$quality.Calendar.Correct;Topics=$quality.Topics.Correct
        AiEligible=$quality.AiSimulation.Eligible;AiDelta=$quality.AiSimulation.Delta;AiRegressions=$quality.AiSimulation.Regressions;Corpus=$quality.CorpusFingerprint})))
    $cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
    $cfg.Outlook.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.Ai.Enabled=$false
    $cfg.BatchSize=7;$cfg.MaxBacklog=14;$cfg.PollMilliseconds=50;$cfg.Mode='Sequential';$cfg.Workers=1
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab=if ($ResidualFrom) {$ResumeLab} else {'wave05-ai-'+[guid]::NewGuid().ToString('N')}
    $open=@{Name=$lab;Multichannel=$true;OutlookSemantic=$true;Calendar=$true;Ai=$true;MaxBatch=7;MaxBacklog=14}
    if ($ResidualFrom) {$open.ReadOnly=$true;$open.ExpectedDatabaseId=$DatabaseId} else {$open.Create=$true;$open.RequireNew=$true}
    $store=Open-TfiPersistence @open
    try {
        if ($ResidualFrom) {
            $id=$settings.Outlook.InstanceId
            $corpus=Get-TfiOutlookCorpus -Semantic
            $mail=Get-7BTopicInput $store $id
            $team=Get-TfiPersistenceState $store $settings.TeamsSettings.Sources[0].InstanceId
            $calendar=Get-TfiCalendarInsights $store $settings.Calendar
            $fp=Get-TfiOutlookHash ('TFI.Outlook.Synthetic/2.0|'+$id+'|'+$corpus.Fingerprint)
            Assert-7B ($null -ne $team -and $team.confirmed -gt 0 -and $team.confirmed -eq $team.projected -and
                $mail.Frontier.fingerprint -ceq $fp -and $mail.Frontier.position -eq $corpus.Events.Count -and
                $calendar.Sources.Count -eq 2 -and @($calendar.Sources | Where-Object { -not $_.Complete }).Count -eq 0) 'fronteiras do laboratorio concluido preservadas'
            $session=[pscustomobject]@{Store=$store;Instance=$id;Variant='2.0'}
            $run=[pscustomobject]@{Teams=(Get-TfiSyntheticInsights $store $team.instance);Outlook=(Get-TfiOutlookInsights $session)
                Calendar=$calendar;TeamsState='Available';OutlookState='Available';Ai=(Get-TfiAiInsights $store $settings.Ai 'Disabled')}
        } else {
            $run=Invoke-TfiMultichannel $store $settings 180
            Assert-7B ($run.TeamsComplete -and $run.OutlookComplete -and $run.CalendarComplete -and $run.ReportFailures -eq 0) 'laboratorio sintético integrado concluido'
        }
        $before=Get-7BMailCanonical $store
        $topics=$run.Outlook.Topics
        Assert-7B ($topics.State -ceq 'Available' -and $topics.Coverage -ceq 'Unknown' -and ($topics.Rows | Measure-Object Count -Sum).Sum -eq $run.Outlook.Summary.CurrentMessages) 'temas reconciliados com estoque'
        Assert-7B (@($topics.Rows|Where-Object State -CEQ 'Candidate').Count -gt 0 -and @($topics.Rows|Where-Object State -CEQ 'UnverifiedRevision').Count -eq 0) 'corpus e hashes das revisoes verificados'
        Assert-7B (@($topics.Rows | Where-Object {@($_.PSObject.Properties.Name|Where-Object {$_ -cnotin @('Day','Partition','State','Topic','Count','Demand')}).Count}).Count -eq 0) 'projecao sem corpo, thread ou identidade de mensagem'
        $topicInput=Get-7BTopicInput $store $settings.Outlook.InstanceId
        $changed=@(foreach ($row in $topicInput.Rows) {$row.Clone()})
        $changed[0].fingerprint=('0'*64)
        $bad=Get-TfiOutlookTopicProjection $settings.Outlook.InstanceId $topicInput.Frontier $changed $changed.Count
        Assert-7B ($bad.State -ceq 'Available' -and ($bad.Rows|Where-Object State -CEQ 'UnverifiedRevision'|Measure-Object Count -Sum).Sum -eq 1) 'hash de revisao divergente nao autoriza tema'
        $badFrontier=[pscustomobject]@{fingerprint=('0'*64);position=$topicInput.Frontier.position;initial_utc=$topicInput.Frontier.initial_utc}
        $bad=Get-TfiOutlookTopicProjection $settings.Outlook.InstanceId $badFrontier $topicInput.Rows $topicInput.Rows.Count
        Assert-7B ($bad.State -ceq 'Unavailable' -and $bad.Rows.Count -eq 0) 'corpus divergente bloqueia a projecao'
        $emptyFrontier=[pscustomobject]@{fingerprint=$topicInput.Frontier.fingerprint;position=0;initial_utc=$topicInput.Frontier.initial_utc}
        $bad=Get-TfiOutlookTopicProjection $settings.Outlook.InstanceId $emptyFrontier $topicInput.Rows $topicInput.Rows.Count
        Assert-7B ($bad.State -ceq 'Available' -and @($bad.Rows|Where-Object State -CNE 'UnverifiedRevision').Count -eq 0) 'prefixo zero nao usa futuro do corpus'
        $projection=New-TfiWorkstreamProjection $run.Teams $run.Outlook $run.Calendar
        Assert-7B ($projection.Teams.State -ceq 'Available' -and $projection.Outlook.State -ceq 'Available' -and $projection.Outlook.TopicState -ceq 'Available' -and $projection.Calendar.Days.Count -gt 0) 'projecao multicanal integrada'
        $none=New-TfiWorkstreamProjection $null $null $null
        Assert-7B ($none.Teams.State -ceq 'Unavailable' -and $none.Outlook.State -ceq 'Unavailable' -and $none.Calendar.State -ceq 'Unavailable') 'ausencia nao vira zero'
        $report=Write-TfiMultichannelReport $store $lab $run.Teams $run.Outlook $run.TeamsState $run.OutlookState $settings.Mode $run.Calendar $run.Ai -ReportFile 'multichannel-7b.html'
        Assert-7B ((Get-7BMailCanonical $store) -ceq $before) 'relatorio e temas nao alteram o banco'
        $topicReference=ConvertTo-Json -InputObject $topics -Depth 7 -Compress
    } finally {Close-TfiPersistence $store}
    $reportHash=(Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash
    Write-Host "TFI_7B_REPORT $report SHA256=$reportHash"
    # Recuperacao abrupta real de um segundo laboratorio novo, sem escritores simultaneos.
    $crashLab='wave05-ai-'+[guid]::NewGuid().ToString('N')
    $childPath=Join-Path $PSScriptRoot 'Test-TfiWave07BRecoveryChild.ps1'
    $psi=[Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=Join-Path $PSHOME 'powershell.exe'
    $psi.Arguments='-NoProfile -NonInteractive -File "'+$childPath+'" -Lab '+$crashLab+' -EvidenceDir "'+$dir+'"'
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=$root
    $owned=[Diagnostics.Process]::Start($psi)
    if ($null -eq $owned) {throw 'TFI_7B_CHILD_START'}
    try {
        $ready=Join-Path $dir 'recovery-ready.json'
        $watch=[Diagnostics.Stopwatch]::StartNew()
        while (-not [IO.File]::Exists($ready) -and -not $owned.HasExited -and $watch.Elapsed.TotalSeconds -lt 90) {Start-Sleep -Milliseconds 100}
        if ($owned.HasExited -or -not [IO.File]::Exists($ready)) {throw 'TFI_7B_CHILD_READY'}
        $marker=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($ready,$utf8))
        Assert-7B ($marker.Lab -ceq $crashLab -and $marker.Pid -eq $owned.Id -and $marker.DatabaseId -cmatch '\A[a-f0-9]{32}\z' -and $marker.Position -eq 7 -and $marker.Confirmed -gt 0) 'filho proprio com prefixo duravel'
        # Usar somente o objeto Process criado neste gate, nunca localizar por nome/PID.
        $owned.Kill()
        if (-not $owned.WaitForExit(10000)) {throw 'TFI_7B_CHILD_EXIT'}
        Assert-7B ($owned.HasExited -and $owned.ExitCode -ne 0) 'interrupcao abrupta do filho confirmada'
    } finally {
        try {if (-not $owned.HasExited) {$owned.Kill();$null=$owned.WaitForExit(10000)}} finally {$owned.Dispose()}
    }
    $store=Open-TfiPersistence -Name $crashLab -Multichannel -OutlookSemantic -Calendar -Ai -ExpectedDatabaseId $marker.DatabaseId -MaxBatch 7 -MaxBacklog 14
    try {
        $session=New-TfiOutlookSession $store $settings.Outlook
        $frontier=Get-TfiOutlookState $session
        Assert-7B ($frontier.position -eq $marker.Position -and $frontier.confirmed -eq $marker.Confirmed) 'fronteira recuperada sem perda do commit'
        $complete=$false
        for ($i=0;$i -lt 60 -and -not $complete;$i++) {
            $step=Invoke-TfiOutlookBatch $session 7
            $complete=$step.Complete
        }
        Assert-7B $complete 'retomada finita do corpus Outlook'
        Assert-7B ((Get-7BMailCanonical $store) -ceq $before) 'equivalencia de revisoes entregas observacoes e cursor apos queda'
        $after=Get-TfiOutlookInsights $session
        Assert-7B ((ConvertTo-Json -InputObject $after.Topics -Depth 7 -Compress) -ceq $topicReference) 'temas iguais depois da recuperacao'
        & (Get-Module TFI.Persistence) {param($s) Assert-TfiIntegrity $s.Connection} $store
    } finally {Close-TfiPersistence $store}
    Write-Host "TFI_7B_RECOVERY_OK lab=$crashLab"
    Write-Host "TFI_7B_NATIVE_OK checks=$script:checks7b"
    & node (Join-Path $PSScriptRoot 'Test-TfiWave07BAnalysis.js') $report
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7B_ANALYSIS'}
    # Chrome pode bloquear a navegação no diretório com ACL privada do banco.
    $browserReport=Join-Path $dir 'multichannel-7b.html'
    [IO.File]::Copy($report,$browserReport,$false)
    if ((Get-FileHash -LiteralPath $browserReport -Algorithm SHA256).Hash -cne $reportHash) {throw 'TFI_7B_COPY'}
    & node (Join-Path $PSScriptRoot 'Test-TfiWave07BChrome.js') $browserReport $Chrome $dir
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7B_CHROME'}
    if ((Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash -cne $reportHash -or
        (Get-FileHash -LiteralPath $browserReport -Algorithm SHA256).Hash -cne $reportHash -or
        @(git status --porcelain -uall).Count -or (git rev-parse HEAD) -cne $ExpectedSha) {throw 'TFI_7B_PRESERVATION'}
    Write-Host "TFI_7B_GATE_OK SHA=$ExpectedSha TREE=$ExpectedTree"
} finally {Pop-Location}
