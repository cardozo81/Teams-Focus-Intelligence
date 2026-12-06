#requires -Version 5.1
[CmdletBinding()]
param([string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'))
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
Set-StrictMode -Version Latest
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_6F_DESKTOP_X64'}
$root=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$cli=Join-Path $root 'src/Invoke-TfiOperationalConfiguration.ps1'
$monitor=Join-Path $root 'src/Start-TfiMultichannelMonitor.ps1'
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
. (Join-Path $root 'src/OperationalConfiguration.ps1')
. (Join-Path $root 'src/OperationalRepository.ps1')
$script:wave06fChecks=0
function Assert-6F($Pass,[string]$Check) {
    if (-not $Pass) {throw "TFI_6F_FAIL $Check"}
    $script:wave06fChecks++
}
function Reject-6F([scriptblock]$Operation,[string]$Code) {
    try {$null=& $Operation}
    catch { Assert-6F ($_.Exception.Message -match [regex]::Escape($Code)) "$Code ($($_.Exception.Message))"; return }
    throw "TFI_6F_ACCEPTED $Code"
}
function New-6FFixture($Value,[string]$File) {
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $Value -Depth 20 -Compress))
    $stream=[IO.File]::Open($File,'CreateNew','Write','None')
    try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
    Get-TfiOperationalHash $bytes
}
function Open-6F($Run,[switch]$ReadOnly) {
    $options=@{Name=$Run.Name;Multichannel=$true;OutlookSemantic=$true;Calendar=$true;Ai=$true;ReadOnly=$ReadOnly
        ExpectedDatabaseId=$Run.DatabaseId;MaxBacklog=14}
    if (-not $ReadOnly) {$options.ExpectedOperationalFingerprint=$Run.Plan.Fingerprint}
    Open-TfiPersistence @options
}
function Get-6FCanonical($Run) {
    $store=Open-6F $Run -ReadOnly
    try {
        & (Get-Module TFI.Persistence) {
            param($s)
            $db=$s.Connection
            $queries=[ordered]@{
                TeamsFrontier='SELECT instance, cursor, generation, confirmed, projected FROM channel_instance'
                TeamsDecisions='SELECT seq,delivery,event,revision,configuration,decision,reason FROM observation ORDER BY seq'
                TeamsDerived="SELECT event,revision,category,priority,json_remove(attention_json,'$.ProcessedAtUtc') AS attention FROM derived ORDER BY event,revision"
                TeamsProjection='SELECT bucket,population,observed,unknown,unavailable,numerator,denominator,rules_only,inconclusive FROM accumulator ORDER BY bucket'
                OutlookFrontier='SELECT instance, position, generation, confirmed FROM outlook_instance'
                OutlookDecisions='SELECT * FROM outlook_observation ORDER BY seq'
                OutlookRevisions='SELECT * FROM outlook_revision ORDER BY message,revision'
                AgendaFrontier='SELECT source, position, generation, confirmed FROM cal_source ORDER BY source'
                AgendaDecisions='SELECT * FROM cal_observation ORDER BY source,seq'
                AgendaRevisions='SELECT * FROM cal_revision ORDER BY calendar_key,occurrence,revision'
                AiWork='SELECT domain,scope,subject,revision,task,state,configuration,charged,value FROM ai_work ORDER BY domain,scope,subject,revision,task'
            }
            $rows=[ordered]@{}
            foreach ($key in $queries.Keys) { $rows[$key]=Invoke-TfiSql $db $queries[$key] @{} Rows }
            ConvertTo-Json -InputObject $rows -Depth 8 -Compress
        } $store
    } finally {Close-TfiPersistence $store}
}
function Get-6FVolume($Run) {
    $health=$Run.Result.OperationalHealth
    [pscustomobject]@{State=$health.State;Mode=$health.Mode;Observations=($health.Sources | Measure-Object Confirmed -Sum).Sum
        Bytes=$health.Capacity.TotalBytes;CpuMs=$health.Resources.CpuMs;WorkingSetBytes=$health.Resources.SampledPeakWorkingSetBytes
        ElapsedMs=$Run.Result.ElapsedMs;PeakSlots=$health.PeakSlots;PeakCredits=$health.PeakCredits}
}
function Resume-6F($Run,[int]$MaxPolls) {
    & $cli -Action Resume -Lab $Run.Name -ExpectedFingerprint $Run.Plan.Fingerprint -ExpectedDatabaseId $Run.DatabaseId -MaxPolls $MaxPolls
}

$fixtures=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave06f-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($fixtures)
$baseFile=Join-Path $root 'config/operational.bundle.synthetic.example.json'
$seq=Join-Path $fixtures 'seq.json'
$con=Join-Path $fixtures 'concurrent.json'
$failure=Join-Path $fixtures 'failure.json'
try {
    $value=(Read-TfiOperationalBundle $baseFile).Value
    $value.Schema='TFI.Operational.Bundle/1.1'
    $value.Revision='wave06f-'+[guid]::NewGuid().ToString('N')
    $value.Configuration.Outlook.Enabled=$true
    $value.Configuration.Calendar.Enabled=$true
    $value.Configuration.Ai.Enabled=$true
    $value.Configuration.Ai.Limits.PerRun=2200
    $value.Configuration.PollMilliseconds=75
    $value.Configuration.BatchSize=7
    $value.Configuration.MaxBacklog=14
    $value.Runtime.MaxPolls=180
    $value | Add-Member -NotePropertyName Preferences -NotePropertyValue ([pscustomobject]@{
        Channels=[pscustomobject]@{TeamsMessage='Prioritize';OutlookEmail='Prioritize';TeamsAgenda='Mute';OutlookAgenda='Observe'}
        Groups=@([pscustomobject]@{Group='c-0625b49b6032dc8a6f01eb58e9e31d8372b72c3fec435ad05ca43fe8895440cb-2'
            Preference='Follow';FromUtc='2026-01-01T03:00:00Z';UntilUtc=$null})
        Priorities=@('P1','P2');QuietHours=[pscustomobject]@{StartMinute=1320;EndMinute=360}
    })
    $seqPin=New-6FFixture $value $seq
    $plan=& $cli -Action Inspect -Path $seq
    Assert-6F ($plan.Schema -ceq 'TFI.Operational.Plan/1.1' -and $plan.Fingerprint -ceq $seqPin -and $plan.Sound -ceq 'Disabled') 'plano 1.1 com hash dos bytes'
    $delta=& $cli -Action Compare -Path $seq -PreviousPath $baseFile
    Assert-6F ($delta.Schema -ceq 'TFI.Operational.Delta/1.1' -and $delta.ChangedSections -ccontains 'Preferences' -and $delta.RequiresNewLab) 'comparação entre versões'
    $null=& $cli -Action Register -Path $seq -ExpectedFingerprint $seqPin
    $null=& $cli -Action Register -Path $seq -ExpectedFingerprint $seqPin
    Assert-6F (@(& $cli -Action History | Where-Object Fingerprint -CEQ $seqPin).Count -eq 1) 'versão imutável e registro idempotente'
    $value.Configuration.Mode='Concurrent'
    $value.Revision+='-con'
    $conPin=New-6FFixture $value $con
    $null=& $cli -Action Register -Path $con -ExpectedFingerprint $conPin
    $reparse=Join-Path $fixtures 'reparse'
    $null=New-Item -ItemType Junction -Path $reparse -Target $fixtures
    try { Reject-6F {& $cli -Action Inspect -Path (Join-Path $reparse 'seq.json')} 'TFI_OP_READ' }
    finally {[IO.Directory]::Delete($reparse)}

    $first=& $cli -Action Run -Path $seq -ExpectedFingerprint $seqPin -MaxPolls 1
    $small=Get-6FVolume $first
    Assert-6F ($small.State -ceq 'RoundLimit' -and $small.Observations -gt 0) 'interrupção cooperativa com fronteira'
    $status=& $cli -Action Status -Lab $first.Name -ExpectedDatabaseId $first.DatabaseId
    Assert-6F ($status.ActiveFingerprint -ceq $seqPin -and $status.Health.State -ceq 'StoredSnapshot') 'vínculo ativo verificado no banco'
    $before=Get-6FCanonical $first
    Reject-6F {& $cli -Action Resume -Lab $first.Name -ExpectedFingerprint $conPin -ExpectedDatabaseId $first.DatabaseId -MaxPolls 1} 'TFI_OP_BINDING_MISMATCH'
    Reject-6F {& $cli -Action Resume -Lab $first.Name -ExpectedFingerprint $seqPin -ExpectedDatabaseId ('0'*32) -MaxPolls 1} 'TFI_OP_BINDING_MISMATCH'
    Reject-6F {& $monitor -Name $first.Name -Configuration $value.Configuration -MaxPolls 1} 'TFI_DB_OPERATIONAL_PIN_REQUIRED'
    Assert-6F ((Get-6FCanonical $first) -ceq $before) 'recusas preservam fronteiras, decisões e orçamento'
    $lease=Open-6F $first
    try {
        Reject-6F {Resume-6F $first 1} 'TFI_DB_IN_USE'
        $mailSession=New-TfiOutlookSession $lease $value.Configuration.Outlook
        $staleBatch=Get-TfiOutlookBatch $mailSession (Get-TfiOutlookState $mailSession) 7
    }
    finally {Close-TfiPersistence $lease}

    $second=Resume-6F $first 2
    $medium=Get-6FVolume $second
    $store=Open-6F $second
    try {
        $mailSession=New-TfiOutlookSession $store $value.Configuration.Outlook
        $frontier=Get-TfiOutlookState $mailSession
        Reject-6F {Invoke-TfiOutlookBatch $mailSession 7 -AcquiredBatch $staleBatch} 'TFI_OUT_STALE'
        $now=Get-TfiOutlookState $mailSession
        Assert-6F ($now.position -eq $frontier.position -and $now.generation -eq $frontier.generation) 'retorno obsoleto preserva a fronteira após retomada'
    } finally {Close-TfiPersistence $store}
    $resumed=Resume-6F $second 180
    $full=Get-6FVolume $resumed
    Assert-6F ($small.Observations -lt $medium.Observations -and $medium.Observations -lt $full.Observations) 'três volumetrias cumulativas'
    Assert-6F ($full.State -ceq 'CorpusCompleted' -and $resumed.DatabaseId -ceq $first.DatabaseId -and $resumed.Result.ReportFailures -eq 0) 'corpus finito concluído no mesmo banco'
    Write-Host ('TFI_6F_CHECKPOINTS '+(ConvertTo-Json -InputObject @($small,$medium,$full) -Compress))
    $continuous=& $cli -Action Run -ExpectedFingerprint $seqPin
    $stable=Get-6FCanonical $resumed
    Assert-6F ((Get-6FCanonical $continuous) -ceq $stable) 'equivalência contínua/retomada, inclusive livro de IA'
    Write-Host 'TFI_6F_CONTINUOUS_RESUMED_OK'
    $parallel=& $cli -Action Run -ExpectedFingerprint $conPin
    $conVolume=Get-6FVolume $parallel
    Assert-6F ($conVolume.State -ceq 'CorpusCompleted' -and $conVolume.PeakSlots -eq 2 -and $conVolume.PeakCredits -le 14) 'supervisor concorrente respeita slots e créditos'
    $parallelStable=Get-6FCanonical $parallel | ConvertFrom-Json
    $sequentialStable=$stable | ConvertFrom-Json
    foreach ($property in @('TeamsFrontier','TeamsDecisions','TeamsDerived','TeamsProjection','OutlookFrontier','OutlookDecisions','OutlookRevisions','AgendaFrontier','AgendaDecisions','AgendaRevisions')) {
        $left=ConvertTo-Json -InputObject $sequentialStable.$property -Depth 8 -Compress
        $right=ConvertTo-Json -InputObject $parallelStable.$property -Depth 8 -Compress
        Assert-6F ($left -ceq $right) "equivalência determinística dos modos ($property)"
    }
    $again=Resume-6F $resumed 180
    Assert-6F ((Get-6FCanonical $again) -ceq $stable) 'retomada após conclusão não duplica observações nem decisões'
    $store=Open-6F $resumed -ReadOnly
    try {
        $ai=& (Get-Module TFI.Persistence) {
            param($s)
            Invoke-TfiSql $s.Connection "SELECT sum(charged) charged, count(DISTINCT run_id) runs, sum(state='Budget') refused, sum(state='Abstained') abstained, sum(state='Succeeded') succeeded FROM ai_work" @{} Row
        } $store
        Assert-6F ($ai.charged -gt 0 -and $ai.charged -le 2200 -and $ai.runs -eq 1 -and $ai.refused -gt 0 -and
            $ai.abstained -gt 0 -and $ai.succeeded -gt 0) 'orçamento por laboratório, abstenções e decisões simuladas'
        Assert-6F ($resumed.Result.OperationalHealth.AiBudget.Charged -eq $ai.charged -and
            $resumed.Result.OperationalHealth.AiBudget.Remaining -eq (2200-$ai.charged)) 'saúde reconcilia orçamento com o livro'
        Assert-6F (-not (Test-TfiSupervisorCredit $store 8 7)) 'admissão recusa reservas acima da capacidade'
        $prefs=ConvertTo-TfiOperationalPreferences $value.Preferences $value.Revision
        $quiet=Get-TfiOperationalSimulation $store $prefs $resumed.Result.OperationalHealth ([datetime]'2026-12-07T03:15:00Z').ToUniversalTime()
        $open=Get-TfiOperationalSimulation $store $prefs $resumed.Result.OperationalHealth ([datetime]'2026-12-07T14:15:00Z').ToUniversalTime()
        Assert-6F ($quiet.Quiet -and -not $open.Quiet -and $quiet.Channels[1].Eligible -eq 0 -and $open.Channels[1].Eligible -gt 0 -and
            $open.Groups.Groups[0].Preference -ceq 'Follow') 'grupo vigente, simulação e silêncio atravessando meia-noite'
    } finally {Close-TfiPersistence $store}
    $stats=Measure-TfiSupervisorSamples @(1..100) -IncludeP99
    Assert-6F ($stats.P50 -eq 50 -and $stats.P95 -eq 95 -and $stats.P99 -eq 99 -and $null -eq (Measure-TfiSupervisorSamples @(1..99) -IncludeP99).P99) 'latências por população'

    $value.Revision+='-failure'
    $value.Configuration.OutlookUnavailable=$true
    $value.Configuration.Ai.Enabled=$false
    $failurePin=New-6FFixture $value $failure
    $degraded=& $cli -Action Run -Path $failure -ExpectedFingerprint $failurePin
    $health=$degraded.Result.OperationalHealth
    $mail=$health.Sources | Where-Object Source -CEQ 'OutlookEmail'
    Assert-6F ($health.State -ceq 'RetryExhausted' -and $degraded.Result.TeamsComplete -and $degraded.Result.CalendarComplete -and
        $mail.Availability -ceq 'Unavailable' -and $mail.Retries -eq 2 -and $null -eq $mail.LastSuccessfulAcquisitionUtc) 'falha de fonte isolada com retentativas e indicadores conservadores'

    $html=[IO.File]::ReadAllText($resumed.Result.ReportPath)
    Assert-6F ($html.Contains('id="operational-health"') -and $html.Contains($seqPin) -and -not $html.Contains('sim:present') -and
        -not $html.Contains($value.PromptCatalog.Guard) -and -not $html.Contains($resumed.DatabaseId)) 'HTML com plano, saúde e minimização'
    $profiles=@($small,$medium,$full,(Get-6FVolume $continuous),$conVolume)
    Write-Host ('TFI_6F_VOLUMES '+(ConvertTo-Json -InputObject $profiles -Compress))
    Write-Host ('TFI_6F_AI '+(ConvertTo-Json -InputObject $ai -Compress))
    Write-Host ('TFI_6F_REPORT '+$resumed.Result.ReportPath)
    Write-Host ('TFI_6F_NATIVE_OK checks='+$script:wave06fChecks)
    & node (Join-Path $root 'src/operational/build-editor.js') --verify
    if ($LASTEXITCODE) {throw 'TFI_6F_EDITOR_BUILD'}
    & node (Join-Path $PSScriptRoot 'Test-TfiWave06CChrome.js') $resumed.Result.ReportPath $Chrome (Join-Path $root 'src/operational/editor.html') --wave06f
    if ($LASTEXITCODE) {throw 'TFI_6F_CHROME'}
    Write-Host 'TFI_6F_OK'
} finally {
    foreach ($file in @($seq,$con,$failure)) {if ([IO.File]::Exists($file)) {[IO.File]::Delete($file)}}
    [IO.Directory]::Delete($fixtures)
}
