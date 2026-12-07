#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
      [string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'))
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
    if ($LASTEXITCODE -ne 0 -or @($fixes | Where-Object {$_ -cnotin @('src/IndependentSemanticQuality.ps1','tests/engineering/Test-TfiWave07B.ps1')}).Count) {throw 'TFI_7B_FIX_DELTA'}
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
    $quality=Measure-TfiIndependentSemanticQuality
    Write-7BJson $quality (Join-Path $dir 'quality-7b.json')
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
    $lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -RequireNew -Multichannel -OutlookSemantic -Calendar -Ai -MaxBatch 7 -MaxBacklog 14
    try {
        $run=Invoke-TfiMultichannel $store $settings 180
        Assert-7B ($run.TeamsComplete -and $run.OutlookComplete -and $run.CalendarComplete -and $run.ReportFailures -eq 0) 'laboratorio sintético integrado concluido'
        $before=Get-7BMailCanonical $store
        $topics=$run.Outlook.Topics
        Assert-7B ($topics.State -ceq 'Available' -and $topics.Coverage -ceq 'Unknown' -and ($topics.Rows | Measure-Object Count -Sum).Sum -eq $run.Outlook.Summary.CurrentMessages) 'temas reconciliados com estoque'
        Assert-7B (@($topics.Rows|Where-Object State -CEQ 'Candidate').Count -gt 0 -and @($topics.Rows|Where-Object State -CEQ 'UnverifiedRevision').Count -eq 0) 'corpus e hashes das revisoes verificados'
        Assert-7B (@($topics.Rows | Where-Object {@($_.PSObject.Properties.Name|Where-Object {$_ -cnotin @('Day','Partition','State','Topic','Count','Demand')}).Count}).Count -eq 0) 'projecao sem corpo, thread ou identidade de mensagem'
        $topicInput=Get-7BTopicInput $store $settings.Outlook.InstanceId
        $changed=@(ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $topicInput.Rows -Depth 5 -Compress))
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
    & node (Join-Path $PSScriptRoot 'Test-TfiWave07BChrome.js') $report $Chrome $dir
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7B_CHROME'}
    if ((Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash -cne $reportHash -or
        @(git status --porcelain -uall).Count -or (git rev-parse HEAD) -cne $ExpectedSha) {throw 'TFI_7B_PRESERVATION'}
    Write-Host "TFI_7B_GATE_OK SHA=$ExpectedSha TREE=$ExpectedTree"
} finally {Pop-Location}
