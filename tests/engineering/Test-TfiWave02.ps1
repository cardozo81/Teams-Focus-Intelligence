#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedTree,
    [switch]$Residual
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$watch=[Diagnostics.Stopwatch]::StartNew()
trap {
    Write-Host ('FALHA WAVE-02 linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
    exit 1
}
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess) { throw 'Exige Windows PowerShell Desktop 5.1 x64.' }
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Não executar com elevação.' }
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if ([IO.Path]::GetFullPath((Get-Location).Path) -ine $root) { throw 'Executar na raiz TFI.' }
$git=(Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
function Invoke-SemGit([string[]]$Arguments) {
    $output=@(& $git --no-optional-locks -c core.fsmonitor=false @Arguments)
    if ($LASTEXITCODE -ne 0) { throw 'Conferência Git reprovada.' }
    $output
}
function Assert-Physical([string]$Path) {
    $item=Get-Item -LiteralPath $Path -Force
    while ($null -ne $item) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Caminho redirecionado.' }
        # Get-Item acrescenta PSIsContainer; Parent/Directory podem devolver objetos .NET sem esse membro.
        if ($item -is [IO.DirectoryInfo]) { $item=$item.Parent }
        elseif ($item -is [IO.FileInfo]) { $item=$item.Directory }
        else { throw 'Tipo de caminho físico inesperado.' }
    }
}
function Assert-Workspace {
    if ([string](Invoke-SemGit @('rev-parse','HEAD')) -cne $ExpectedCommit -or
        [string](Invoke-SemGit @('rev-parse','origin/main')) -cne $ExpectedCommit -or
        [string](Invoke-SemGit @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        @(Invoke-SemGit @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0) { throw 'SHA, árvore ou workspace divergente.' }
}
Assert-Physical $root
Assert-Physical (Join-Path $root '.git')
if (-not (Test-Path -LiteralPath (Join-Path $root '.git') -PathType Container) -or
    [IO.Path]::GetFullPath([string](Invoke-SemGit @('rev-parse','--show-toplevel'))) -ine $root -or
    [string](Invoke-SemGit @('symbolic-ref','--short','HEAD')) -cne 'main') { throw 'Checkout inesperado.' }
$origins=@(Invoke-SemGit @('remote','get-url','--all','origin'))
if ($origins.Count -ne 1 -or $origins[0] -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git') { throw 'Origem inesperada.' }
Assert-Workspace
$base='408b5630f92c506fb2705d40cf7de439e4ad23db'
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne '61097cc17ec2059d057cc70d61fa1b58e57e7664') { throw 'Árvore base divergente.' }
$allowed=@(
    'AGENTS.md',
    'CHANGELOG.md',
    'config/followup.synthetic.example.json',
    'docs/engineering/TEST-PLAN.md',
    'docs/engineering/TFI-WAVE-02.md',
    'docs/project/PROJECT-STATUS.md',
    'docs/project/ROADMAP.md',
    'src/FollowupSynthetic.ps1',
    'src/New-TfiSyntheticReport.ps1',
    'src/Start-TfiSyntheticMonitor.ps1',
    'src/modules/TFI.Reporting/TFI.Reporting.psm1',
    'src/modules/TFI.Reporting/assets/components.js',
    'src/modules/TFI.Reporting/assets/navigation.js',
    'src/modules/TFI.Reporting/assets/refresh.js',
    'src/modules/TFI.Reporting/assets/views.js',
    'tests/engineering/Test-TfiWave02.ps1',
    'tests/engineering/Test-TfiWave02Report.js'
)
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$runner='tests/engineering/Test-TfiWave02.ps1'
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','Start-TFI.ps1','src','config','contracts','synthetic-data'))+@($runner,'tests/engineering/Test-TfiWave02Report.js','tests/engineering/Test-TfiSem03H1Report.js','tests/engineering/Test-TfiSem03H2Report.js','tests/engineering/Test-TfiSem03H3Report.js','tests/engineering/Test-TfiReportPeriod.js')
foreach ($relative in $files) {
    $full=Join-Path $root $relative
    Assert-Physical $full
    if ([string](Invoke-SemGit @('hash-object','--no-filters','--',$relative)) -cne [string](Invoke-SemGit @('rev-parse',($ExpectedCommit+':'+$relative)))) { throw ('Bytes divergentes: '+$relative) }
    $bytes=[IO.File]::ReadAllBytes($full)
    $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
    if ($bom -ne ($relative -match '\.ps(1|m1|d1)$')) { throw ('BOM divergente: '+$relative) }
    $offset=if ($bom) { 3 } else { 0 }
    $null=$strictUtf8.GetString($bytes,$offset,$bytes.Length-$offset)
}
$parsers=@($delta | Where-Object { $_ -match '\.ps(1|m1|d1)$' })
foreach ($path in $parsers) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -ne 0) { throw ('Parser focal reprovado: '+$path+' '+$errors[0].Message) }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal={1}' -f $files.Count,$parsers.Count)
function Read-SemJson([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),$strictUtf8))
}
$script:checks=0
function Check([bool]$Ok,[string]$Label) {
    if (-not $Ok) { throw ('TFI_WAVE02_ASSERT '+$Label) }
    $script:checks++
    Write-Host ('APROVADO: '+$Label)
}
. (Join-Path $root 'src/PersistentSynthetic.ps1')
. (Join-Path $root 'src/ReportingSynthetic.ps1')
. (Join-Path $root 'src/FollowupSynthetic.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Reporting/TFI.Reporting.psd1') -ErrorAction Stop
$policy=Read-SemJson 'config/followup.synthetic.example.json'
if (-not $Residual) { Check (-not (ConvertTo-TfiFollowupPolicy $policy).Sound.Enabled -and $policy.Sound.FocusState -ceq 'Unknown') 'som desabilitado por padrão' }
$policy.Groups=@(
    [pscustomobject]@{Group='wave-busy';Preference='DoNotFollow';FromUtc='2026-12-01T00:00:00Z';UntilUtc=$null},
    [pscustomobject]@{Group='wave-relevant';Preference='DoNotFollow';FromUtc='2026-11-01T00:00:00Z';UntilUtc='2026-12-02T00:00:00Z'},
    [pscustomobject]@{Group='wave-relevant';Preference='Follow';FromUtc='2026-12-02T00:00:00Z';UntilUtc=$null},
    [pscustomobject]@{Group='wave-future';Preference='Follow';FromUtc='2027-01-01T00:00:00Z';UntilUtc=$null}
)
$at=ConvertTo-TfiFollowupUtc '2026-12-02T13:00:00Z'
if (-not $Residual) {
$presentation=Get-TfiFollowupPresentation $policy $at
Check ($presentation.Groups.Count -eq 2 -and @($presentation.Groups | Where-Object {$_.Group -ceq 'wave-relevant' -and $_.Preference -ceq 'Follow'}).Count -eq 1) 'vigência e preferência explícita'
$bad=ConvertTo-TfiFollowupPolicy $policy
$bad.Groups[1].UntilUtc='2026-12-03T00:00:00Z'
$rejected=$false
try { $null=ConvertTo-TfiFollowupPolicy $bad } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_FOLLOWUP_OVERLAP' }
Check $rejected 'vigência sobreposta recusada'
foreach ($case in @('P0','Interval','Field')) {
    $bad=ConvertTo-TfiFollowupPolicy $policy
    switch ($case) {
        'P0' {$bad.Sound.Priorities=@('P0')}
        'Interval' {$bad.Sound.MinIntervalSeconds=0}
        'Field' {$bad.Sound | Add-Member -NotePropertyName Command -NotePropertyValue 'not-executable'}
    }
    $rejected=$false
    try { $null=ConvertTo-TfiFollowupPolicy $bad } catch { $rejected=$true }
    Check $rejected ('política inválida recusada '+$case)
}
} else { Write-Output 'WAVE02_RESIDUAL evidência anterior=14 checks aprovados; reconstrução mínima de prefixo em laboratório novo' }
$sourceConfig=Read-SemJson 'config/synthetic.example.json'
$probe=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $sourceConfig -BatchSize 1
if ($probe.Error) { throw 'Fonte sintética indisponível.' }
$cap=$probe.Capabilities
$sourceTemplate=(Read-SemJson 'contracts/v1/examples/synthetic-contracts.json').SourceEvent
$processed='2026-12-02T13:00:00Z'
function New-WaveEvent([string]$Id,[int]$Second,[string]$Text,[string]$Group='', [int]$Revision=1,[string]$Kind='Created') {
    $e=$sourceTemplate.PSObject.Copy()
    $e.EventId=$Id; $e.EventRevision=$Revision; $e.DeliveryId='delivery-'+$Id+'-'+$Revision
    $e.EventKind=$Kind; $e.Text=$Text; $e.TextStatus='Known'
    $e.ObservedAtUtc=('2026-12-02T12:00:{0:00}Z' -f $Second); $e.OccurredAtUtc=$e.ObservedAtUtc
    if ($Group) { $e.ConversationKind='Group'; $e.ConversationId=$Group }
    $e
}
$repeat=New-WaveEvent 'wave-demand-b' 7 'Favor verificar o saldo.'
$events=@(
    (New-WaveEvent 'wave-busy-a' 1 'Bom dia!' 'wave-busy'),
    (New-WaveEvent 'wave-busy-b' 2 'Bom dia!' 'wave-busy'),
    (New-WaveEvent 'wave-busy-c' 3 'Bom dia!' 'wave-busy'),
    (New-WaveEvent 'wave-rel-a' 4 'Projeto Alfa' 'wave-relevant'),
    (New-WaveEvent 'wave-rel-b' 5 'Projeto Alfa' 'wave-relevant'),
    (New-WaveEvent 'wave-demand-a' 6 'Favor verificar o saldo.'),
    $repeat,
    $repeat.PSObject.Copy(),
    (New-WaveEvent 'wave-demand-b' 9 'Obrigado!' '' 2 'Edited'),
    (New-WaveEvent 'wave-rate' 10 'Favor verificar o saldo.'),
    (New-WaveEvent 'wave-fail' 11 'Favor verificar o saldo.'),
    (New-WaveEvent 'wave-focus' 12 'Favor verificar o saldo.'),
    (New-WaveEvent 'wave-quiet' 13 'Favor verificar o saldo.'),
    (New-WaveEvent 'wave-hours' 14 'Favor verificar o saldo.'),
    (New-WaveEvent 'wave-filter' 15 'Favor verificar o saldo.'),
    (New-WaveEvent 'wave-last' 16 'Favor verificar o saldo.')
)
$reader={
    param($cursor,$size)
    $index=if ($cursor -ceq '') {0} else {[int]$cursor.Substring(10)}
    $n=[Math]::Min($size,$events.Count-$index)
    $batch=@(for ($i=0;$i -lt $n;$i++) { $events[$index+$i].PSObject.Copy() })
    $next=$index+$n; $done=$next -eq $events.Count
    [pscustomobject]@{State=if ($done) {'Completed'} else {'Available'};Capabilities=$cap;Events=$batch;NextCursor=('w2-cursor-'+$next);IsComplete=$done;Error=$null}
}.GetNewClosure()
$lab='wave02-'+[guid]::NewGuid().ToString('N').Substring(0,16)
Write-Output ('WAVE02_LAB '+$lab)
$calls=[pscustomobject]@{Count=0}
$sink={ $calls.Count++ }.GetNewClosure()
$failure={ $calls.Count++; throw 'TFI_FAKE_AUDIO_FAILURE' }.GetNewClosure()
function Count-Wave($Store,[string]$Metric,[string]$Configuration,[string]$Group) {
    $page=Get-TfiPersistenceIndicators -Store $Store -Instance 'demo-01' -Metric $Metric -Configuration $Configuration -Group $Group -PageSize 500
    if ($page.NextPage -or @($page.Rows | Where-Object value_status -CNE 'Observed').Count -gt 0) { throw 'Indicador indisponível.' }
    $n=0L; foreach ($row in $page.Rows) { $n+=[long]$row.metric_numerator }; return $n
}
function Step-Wave($Session,[int]$Size,[long]$Expected) {
    $res=Invoke-TfiPersistentBatch $Session -ProcessedAtUtc $processed -BatchSize $Size
    if ($Residual -and $Expected -le 7) {
        if ($res.Confirmed -ne $Expected) { throw 'TFI_WAVE02_SETUP_FRONTIER' }
        Write-Host ('SETUP_OK fronteira '+$Expected)
    } else { Check ($res.Confirmed -eq $Expected) ('fronteira '+$Expected) }
    $null=Invoke-TfiPersistenceProjection $Session.Store 'demo-01'
}
$store=Open-TfiPersistence -Name $lab -Create
try {
    $default=Get-TfiFollowupPolicy $store $lab -Create
    if (-not $Residual) { Check (-not $default.Sound.Enabled -and $default.Groups.Count -eq 0) 'arquivo privado default' }
    elseif ($default.Sound.Enabled -or $default.Groups.Count -ne 0) { throw 'TFI_WAVE02_SETUP_DEFAULT' }
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h2-product-1.0'
    Step-Wave $session 4 4
    $v2=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    if (-not $Residual) {
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 0 4 $at $sink) -ceq 'Disabled' -and $calls.Count -eq 0 -and $null -eq (Read-TfiAudioAudit $store $lab -MissingAsNull)) 'desabilitado sem efeito e sem auditoria fictícia'
    Check ((Count-Wave $store 'REV_CLASSIFIED_COUNT' $v2 'wave-busy') -eq 3 -and (Count-Wave $store 'REV_CLASSIFIED_COUNT' $v2 'wave-relevant') -eq 1) 'grupos de volumes diferentes'
    Check ((Count-Wave $store 'REV_RELEVANT_SUBJECT_SIGNAL_COUNT' $v2 'wave-relevant') -eq 1) 'sinal relevante independente de volume'
    }
    $policy.Sound.Enabled=$true; $policy.Sound.FocusState='Inactive'; $policy.Sound.StartMinute=0; $policy.Sound.EndMinute=1440
    $policy.Sound.Priorities=@('P2'); $policy.Sound.Reasons=@('DemandRecommended')
    $path=Join-Path $store.Directory 'followup.json'
    [IO.File]::WriteAllText($path,(ConvertTo-Json -InputObject $policy -Depth 8),[Text.UTF8Encoding]::new($false,$true))
    $policy=Get-TfiFollowupPolicy $store $lab
    if (-not $Residual) { Check ($policy.Sound.Enabled -and $policy.Groups.Count -eq 4) 'preferências e som recuperados de arquivo privado' }
    elseif (-not $policy.Sound.Enabled -or $policy.Groups.Count -ne 4) { throw 'TFI_WAVE02_SETUP_POLICY' }
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h3-product-1.0'
    $v3=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    Step-Wave $session 3 7
    if (-not $Residual) { Check ($v3 -cne $v2 -and (Count-Wave $store 'REV_CLASSIFIED_COUNT' $v3 'wave-relevant') -eq 1) 'partição H3 do mesmo grupo' }
    elseif ($v3 -ceq $v2) { throw 'TFI_WAVE02_SETUP_VERSION' }
    # Diagnóstico independente: distinguir ausência de intenção durável de erro de cardinalidade da porta.
    $rawSql=@'
SELECT r.seq,d.category,d.priority,json_extract(d.attention_json,'$.Decision') AS decision,
json_extract(d.attention_json,'$.ReasonCode') AS reason,
CASE WHEN a.event IS NULL THEN 0 ELSE 1 END AS intent
FROM revision r JOIN derived d USING(instance,event,revision)
LEFT JOIN simulated_alert a USING(instance,event,revision)
WHERE r.instance=@instance AND r.seq>4 AND r.seq<=7 ORDER BY r.seq
'@
    $rawRows=$store.Connection.Execute($rawSql,@{instance='demo-01'},'Rows',$null)
    $candidateRows=@(Get-TfiConfirmedAudioCandidates $store 'demo-01' 4 7)
    Write-Output ('WAVE02_AUDIO_DIAG '+(ConvertTo-Json -InputObject ([ordered]@{
        Rows=@($rawRows);PortCount=$candidateRows.Count;PortTypes=@($candidateRows | ForEach-Object { $_.GetType().Name })
    }) -Depth 5 -Compress))
    Check (@($rawRows | Where-Object { $_.intent -eq 1 -and $_.decision -ceq 'Alert' -and $_.priority -ceq 'P2' -and $_.reason -ceq 'DemandRecommended' }).Count -eq 2) 'duas intenções P2 confirmadas no SQLite'
    Check ($candidateRows.Count -eq 2 -and @($candidateRows | Where-Object { $_ -isnot [hashtable] }).Count -eq 0 -and
        ($candidateRows[0].seq -eq 6) -and ($candidateRows[1].seq -eq 7)) 'som somente intenções confirmadas novas'
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 4 7 $at $sink) -ceq 'Requested' -and $calls.Count -eq 1) 'rajada produz uma tentativa'
    $a=Read-TfiAudioAudit $store $lab
    Check ($a.Through -eq 7 -and $a.Eligible -eq 2 -and $a.Suppressed -eq 1 -and $a.Attempts -eq 1 -and $a.Requested -eq 1) 'reserva e contabilidade duráveis'
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 4 7 $at $sink) -ceq 'AlreadyConsumed' -and $calls.Count -eq 1) 'mesma fronteira não reemite'
    Step-Wave $session 2 9
    Check (@(Get-TfiConfirmedAudioCandidates $store 'demo-01' 7 9).Count -eq 0) 'replay e edição sem alerta não reemitem'
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 7 9 ($at.AddSeconds(2)) $sink) -ceq 'Suppressed' -and $calls.Count -eq 1) 'sem candidato não chama sink'
    Step-Wave $session 1 10
    $one=@(Get-TfiConfirmedAudioCandidates $store 'demo-01' 9 10)
    Check ($one.Count -eq 1 -and $one[0] -is [hashtable] -and $one[0].seq -eq 10) 'porta sonora: uma linha individual'
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 9 10 ($at.AddSeconds(10)) $sink) -ceq 'Suppressed' -and $calls.Count -eq 1) 'limite de frequência'
} finally { Close-TfiPersistence $store }
$store=Open-TfiPersistence -Name $lab
try {
    $policy=Get-TfiFollowupPolicy $store $lab
    Check ((Read-TfiAudioAudit $store $lab).Through -eq 10 -and (Read-TfiAudioAudit $store $lab).Attempts -eq 1) 'retomada da reserva sem replay'
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 9 10 ($at.AddSeconds(70)) $sink) -ceq 'AlreadyConsumed' -and $calls.Count -eq 1) 'reinício não reemite intervalo consumido'
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h3-product-1.0'
    Step-Wave $session 1 11
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 10 11 ($at.AddSeconds(70)) $failure) -ceq 'Failed' -and $calls.Count -eq 2) 'falha do sink isolada e contabilizada'
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 10 11 ($at.AddSeconds(71)) $sink) -ceq 'AlreadyConsumed' -and $calls.Count -eq 2) 'falha não reenvia'
    Step-Wave $session 1 12
    $active=ConvertTo-TfiFollowupPolicy $policy; $active.Sound.FocusState='Active'
    Check ((Invoke-TfiConfirmedAudio $store $lab $active 11 12 ($at.AddSeconds(140)) $sink) -ceq 'Suppressed' -and $calls.Count -eq 2) 'foco declarado ativo'
    Step-Wave $session 1 13
    $quiet=ConvertTo-TfiFollowupPolicy $policy; $quiet.Sound.Quiet=$true
    Check ((Invoke-TfiConfirmedAudio $store $lab $quiet 12 13 ($at.AddSeconds(150)) $sink) -ceq 'Suppressed' -and $calls.Count -eq 2) 'silêncio declarado'
    Step-Wave $session 1 14
    $hours=ConvertTo-TfiFollowupPolicy $policy; $hours.Sound.StartMinute=0; $hours.Sound.EndMinute=1
    Check ((Invoke-TfiConfirmedAudio $store $lab $hours 13 14 ($at.AddSeconds(160)) $sink) -ceq 'Suppressed' -and $calls.Count -eq 2) 'janela civil São Paulo'
    Step-Wave $session 1 15
    $filter=ConvertTo-TfiFollowupPolicy $policy; $filter.Sound.Priorities=@('P1'); $filter.Sound.Reasons=@('DemandUrgent')
    Check ((Invoke-TfiConfirmedAudio $store $lab $filter 14 15 ($at.AddSeconds(170)) $sink) -ceq 'Suppressed' -and $calls.Count -eq 2) 'filtro por prioridade e fato'
    Step-Wave $session 1 16
    Check ((Invoke-TfiConfirmedAudio $store $lab $policy 15 16 ($at.AddSeconds(180)) $sink) -ceq 'Requested' -and $calls.Count -eq 3) 'retomada normal após falha'
    $a=Read-TfiAudioAudit $store $lab
    Check ($a.Eligible -eq 9 -and $a.Suppressed -eq 6 -and $a.Attempts -eq 3 -and $a.Requested -eq 2 -and $a.Failed -eq 1 -and $a.Through -eq 16) 'auditoria reconciliada sem afirmar audição'
    $state=Get-TfiPersistenceState $store 'demo-01'
    Check ($state.confirmed -eq 16 -and $state.projected -eq 16 -and $store.Connection.Execute('PRAGMA integrity_check',@{},'Scalar',$null) -ceq 'ok') 'fila zero e SQLite íntegro após falha sonora'
    $insights=Get-TfiSyntheticInsights $store 'demo-01'
    Check ($insights.State -ceq 'Available' -and $insights.ClassificationVersions.Count -eq 2) 'insights multiversão'
    $html=ConvertTo-TfiReportHtml $insights -Followup (Get-TfiFollowupPresentation $policy $at $a)
    $payload=[regex]::Match($html,'(?s)<script[^>]+id="model"[^>]*>(.*?)</script>')
    Check $payload.Success 'modelo HTML'
    $model=ConvertFrom-Json -InputObject $payload.Groups[1].Value
    Check ($model.Followup.Groups.Count -eq 2 -and $model.Followup.AudioAudit.Attempts -eq 3 -and $model.ClassificationVersions.Count -eq 2) 'preferências e auditoria no HTML'
    Check (-not $payload.Groups[1].Value.Contains('Favor verificar o saldo.') -and -not $payload.Groups[1].Value.Contains('LastAttemptUtc') -and -not $payload.Groups[1].Value.Contains('delivery-wave-')) 'modelo sem mensagens ou chaves de entrega'
    $poison=Get-TfiFollowupPresentation $policy $at $a
    $poison.Version=[pscustomobject]@{Text='not-a-version'}
    $badHtml=ConvertTo-TfiReportHtml $insights -Followup $poison
    $badPayload=[regex]::Match($badHtml,'(?s)<script[^>]+id="model"[^>]*>(.*?)</script>')
    Check ($null -eq (ConvertFrom-Json -InputObject $badPayload.Groups[1].Value).PSObject.Properties['Followup']) 'acessório inválido não contamina modelo'
} finally { Close-TfiPersistence $store }
$generated=& (Join-Path $root 'src/New-TfiSyntheticReport.ps1') -Name $lab
Check ($generated.State -ceq 'Available' -and (Test-Path -LiteralPath $generated.Path -PathType Leaf)) 'composição de relatório operacional'
Write-Output ('WAVE02_VISUAL '+$generated.Path)
$monitorLab='m8-wave02-'+[guid]::NewGuid().ToString('N').Substring(0,12)
$monitor=& (Join-Path $root 'src/Start-TfiSyntheticMonitor.ps1') -Name $monitorLab -MaxPolls 1
Check ($monitor.Polls -eq 1 -and $monitor.Critical -eq $monitor.Analytical -and (Test-Path -LiteralPath $monitor.ReportPath)) 'monitor integrado default'
Check ((Test-Path -LiteralPath (Join-Path (Split-Path $monitor.SettingsPath -Parent) 'followup.json')) -and -not (Test-Path -LiteralPath (Join-Path (Split-Path $monitor.SettingsPath -Parent) 'audio-audit.json'))) 'monitor default com preferências e sem auditoria sonora'
$node=Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($null -eq $node) { throw 'Node indisponível para gate de reporting.' }
foreach ($test in @('Test-TfiReportPeriod.js','Test-TfiSem03H1Report.js','Test-TfiSem03H2Report.js','Test-TfiSem03H3Report.js','Test-TfiWave02Report.js')) {
    & $node.Source (Join-Path $root ('tests/engineering/'+$test))
    if ($LASTEXITCODE -ne 0) { throw ('JS reprovado: '+$test) }
}
Assert-Workspace
Write-Output ('WAVE02_OK checks='+$script:checks+'; preservados='+$(if ($Residual) {14} else {0})+'; observacoes=16; sink_falso=3; duracao_ms='+$watch.ElapsedMilliseconds+'; workspace=preservado; laboratório='+$lab+'; monitor='+$monitorLab)
