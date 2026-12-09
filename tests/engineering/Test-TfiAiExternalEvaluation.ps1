#requires -Version 5.1
[CmdletBinding()]
param([switch]$Integrated)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$src=Join-Path $root 'src'
. (Join-Path $src 'MultichannelSynthetic.ps1')
. (Join-Path $src 'AiExternalEvaluation.ps1')
$script:checks=0
function Assert-External($Condition,[string]$Name) {
    if (-not $Condition) {throw ('TFI_AI_EXTERNAL_GATE '+$Name)}
    $script:checks++
}
function Reject-External([scriptblock]$Action,[string]$Name) {
    $rejected=$false
    try {$null=& $Action} catch {$rejected=$true}
    Assert-External $rejected $Name
}
foreach ($path in @('AiExternalProbe.ps1','AiExternalEvaluation.ps1','Start-TfiMultichannelMonitor.ps1','Invoke-TfiOperationalConfiguration.ps1','AiReporting.ps1','MultichannelReporting.ps1','Start-TfiControlCenter.ps1','modules/TFI.Reporting/TFI.Reporting.psm1')) {
    $tokens=$null;$errors=$null
    $null=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $src $path),[ref]$tokens,[ref]$errors)
    Assert-External ($errors.Count -eq 0) ('parser '+$path)
}
$example=ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $root 'config/ai/external-evaluation.example.json')))
foreach ($c in $example.ConnectionConfiguration.Connections) {$c.Enabled=$true;$c.Model='fixture-model';$c.ApiKey='TEST_ONLY_NOT_A_SECRET'}
$settings=ConvertTo-TfiAiExternalEvaluation $example
Assert-External ($settings.Routes.Count -eq 4) 'four routes'
Assert-External ((ConvertTo-Json $settings.Public -Depth 10) -notmatch 'TEST_ONLY_NOT_A_SECRET') 'no secret in plan'
$example.ConnectionConfiguration.Connections[0].ApiKey='ANOTHER_TEST_ONLY_KEY'
$rotated=ConvertTo-TfiAiExternalEvaluation $example
Assert-External ($rotated.Fingerprint -ceq $settings.Fingerprint) 'no key in fingerprint'
$settings=$rotated
$e=[pscustomobject]@{Task='MessageSemantics';Signal='ExplicitRequest';Baseline='Unknown'}
$decision='{"state":"Succeeded","value":"Demand","supports":["signal-1"]}'
Assert-External ((Convert-TfiAiExternalDecision $decision $e).Value -ceq 'Demand') 'valid evidence'
Assert-External ((Convert-TfiAiExternalDecision '{"state":"Abstained","value":null,"supports":[]}' $e).State -ceq 'Abstained') 'abstention'
Reject-External {Convert-TfiAiExternalDecision ($decision.Replace('signal-1','outside')) $e} 'outside evidence'
Reject-External {Convert-TfiAiExternalDecision ($decision.Replace('Demand','Informational')) $e} 'unsupported value'
Reject-External {New-TfiAiExternalPrompt ([pscustomobject]@{Task='MessageSemantics';Signal='ExplicitRequest';Baseline='Unknown';Text='forbidden'})} 'reject free text'
$fixtures=@{
 OpenAI=(@{status='completed';output=@(@{type='message';role='assistant';status='completed';content=@(@{type='output_text';text=$decision})});usage=@{input_tokens=20;output_tokens=12}}|ConvertTo-Json -Depth 10 -Compress)
 Anthropic=(@{type='message';role='assistant';stop_reason='end_turn';content=@(@{type='text';text=$decision});usage=@{input_tokens=20;output_tokens=12}}|ConvertTo-Json -Depth 10 -Compress)
 DeepSeek=(@{choices=@(@{finish_reason='stop';message=@{role='assistant';content=$decision}});usage=@{prompt_tokens=20;completion_tokens=12}}|ConvertTo-Json -Depth 10 -Compress)
 Gemini=(@{candidates=@(@{finishReason='STOP';content=@{role='model';parts=@(@{text=$decision})}});usageMetadata=@{promptTokenCount=20;candidatesTokenCount=12}}|ConvertTo-Json -Depth 10 -Compress)
}
foreach ($c in $example.ConnectionConfiguration.Connections) {
    $wire=New-TfiAiProbeRequest $c $e
    Assert-External (($wire.Body|ConvertTo-Json -Depth 10) -match 'ExplicitRequest') 'bounded task'
    Assert-External (($wire.Body|ConvertTo-Json -Depth 10) -notmatch 'TEST_ONLY') 'no key in body'
    $p=Convert-TfiAiProbeResponse $c.Provider 200 $fixtures[$c.Provider] $e
    Assert-External ($p.State -ceq 'Succeeded' -and $p.Value -ceq 'Demand' -and $p.InputTokens -eq 20) 'provider response'
    $dry=Invoke-TfiAiSyntheticProbe $c -Evidence $e
    Assert-External (-not $dry.NetworkAttempted -and $dry.State -ceq 'ConfigurationValidNotTested') 'no network'
}
$lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
$store=Open-TfiPersistence -Name $lab -Create -RequireNew -Multichannel -OutlookSemantic -Calendar -Ai
try {
    Initialize-TfiAiExternalEvaluation $store $settings $true ('b'*64)
    & (Get-Module TFI.Persistence) {
        param($s)
        $db=$s.Connection
        Invoke-TfiSql $db "INSERT INTO ai_configuration VALUES(@fp,@at,'[]')" @{fp=('a'*64);at=(Get-TfiNow)} Exec
        foreach ($i in 1..8) {
            $domain=if ($i -le 3) {'Teams'} elseif ($i -le 6) {'Outlook'} else {'Calendar'}
            $channel=if ($i -le 3) {'TeamsMessage'} elseif ($i -le 6) {'OutlookEmail'} elseif ($i -eq 7) {'TeamsAgenda'} else {'OutlookAgenda'}
            $task=if ($i -le 6) {'MessageSemantics'} else {'CalendarSemantics'}
            $signal=if ($i -le 6) {'ExplicitRequest'} else {'Individual'}
            Invoke-TfiSql $db @'
INSERT INTO ai_work(id,domain,scope,subject,revision,channel,task,configuration,signal,baseline)
VALUES(@id,@domain,'test',@subject,1,@channel,@task,@fp,@signal,'Unknown')
'@ @{id=$i;domain=$domain;channel=$channel;task=$task;signal=$signal;subject=('fixture-'+$i);fp=('a'*64)} Exec
        }
        Invoke-TfiSql $db "UPDATE ai_external_evaluation_config_v1 SET phase='Running',eligible=8,selected=8 WHERE singleton=1" @{} Exec
    } $store
    $row={param($id)
        $channel=if ($id -le 3) {'TeamsMessage'} elseif ($id -le 6) {'OutlookEmail'} elseif ($id -eq 7) {'TeamsAgenda'} else {'OutlookAgenda'}
        $task=if ($id -le 6) {'MessageSemantics'} else {'CalendarSemantics'}
        [pscustomobject]@{id=$id;channel=$channel;task=$task}
    }
    $first=Add-TfiAiExternalReservation $store (& $row 1) $settings.Routes['TeamsMessage'] $settings $true
    Assert-External ($first.State -ceq 'Reserved') 'reserve'
    $failure=[pscustomobject]@{State='Timeout';CompletedUtc=[datetime]::UtcNow.ToString('o');NetworkAttempted=$true;HttpStatus=$null;InputTokens=$null;OutputTokens=$null;LatencyMs=10;Value=$null}
    Complete-TfiAiExternalReservation $store $first $failure
    $second=Add-TfiAiExternalReservation $store (& $row 2) $settings.Routes['TeamsMessage'] $settings $true
    Assert-External ($second.State -ceq 'CircuitOpen') 'circuit'
    Reject-External {Add-TfiAiExternalReservation $store (& $row 1) $settings.Routes['TeamsMessage'] $settings $true} 'duplicate blocked'
    Reject-External {Add-TfiAiExternalReservation $store (& $row 3) $settings.Routes['TeamsMessage'] $settings $false} 'authorization pin'
    $third=Add-TfiAiExternalReservation $store (& $row 3) $null $settings $true
    Assert-External ($third.State -ceq 'NotConfigured') 'unconfigured'
    # Fixtures exercise a successful completion and abstention without invoking any network transport.
    # This is an isolated reservation test with fixture rows on their respective channels.
    $route2=$settings.Routes['OutlookEmail'];$route3=$settings.Routes['TeamsAgenda']
    $fourth=Add-TfiAiExternalReservation $store (& $row 4) $route2 $settings $true
    Assert-External ($fourth.State -ceq 'Reserved') 'second provider admitted'
    $success=[pscustomobject]@{State='Succeeded';CompletedUtc=[datetime]::UtcNow.ToString('o');NetworkAttempted=$false;HttpStatus=$null;InputTokens=20L;OutputTokens=12L;LatencyMs=4L;Value='Demand'}
    Complete-TfiAiExternalReservation $store $fourth $success
    Reject-External {Complete-TfiAiExternalReservation $store $fourth $success} 'completion cannot be replayed'
    $fifth=Add-TfiAiExternalReservation $store (& $row 5) $route2 $settings $true
    Assert-External ($fifth.State -ceq 'Reserved') 'second reservation on connection'
    $abstain=[pscustomobject]@{State='Abstained';CompletedUtc=[datetime]::UtcNow.ToString('o');NetworkAttempted=$false;HttpStatus=$null;InputTokens=20L;OutputTokens=8L;LatencyMs=5L;Value=$null}
    Complete-TfiAiExternalReservation $store $fifth $abstain
    $sixth=Add-TfiAiExternalReservation $store (& $row 6) $route2 $settings $true
    Assert-External ($sixth.State -ceq 'QuotaExceeded') 'connection quota'
    $seventh=Add-TfiAiExternalReservation $store (& $row 7) $route3 $settings $true
    Assert-External ($seventh.State -ceq 'Reserved') 'last reserve before budget'
    $eighth=Add-TfiAiExternalReservation $store (& $row 8) $settings.Routes['OutlookAgenda'] $settings $true
    Assert-External ($eighth.State -ceq 'BudgetExceeded') 'budget cap'
    # Intentionally leave the final reservation without a completion: no inference was issued by this fixture.
    $snapshot=Get-TfiAiExternalEvaluationSnapshot $store
    Assert-External ($snapshot.Rows.Count -eq 8 -and $snapshot.ReservedMicroUsd -eq 40000 -and $snapshot.RemainingMicroUsd -eq 0) 'reserve retained'
    Assert-External (@($snapshot.Rows | Where-Object {$_.state -ceq 'Succeeded' -and $_.value -ceq 'Demand'}).Count -eq 1) 'persisted success'
    Assert-External (@($snapshot.Rows | Where-Object {$_.state -ceq 'Abstained' -and $null -eq $_.value}).Count -eq 1) 'persisted abstention'
    Assert-External (@($snapshot.Rows | Where-Object {$_.state -ceq 'Reserved' -and $null -eq $_.network_attempted}).Count -eq 1) 'unknown delivery retained'
    Assert-External ($null -eq $snapshot.Rows[0].input_tokens) 'unknown tokens'
    Assert-External ((ConvertTo-Json $snapshot -Depth 12) -notmatch 'TEST_ONLY') 'no credentials'
    Set-TfiAiExternalPhase $store 'Failed'
} finally {Close-TfiPersistence $store}
if ($Integrated) {
    $tmp=Join-Path ([IO.Path]::GetTempPath()) ('tfi-ai-eval-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $tmp
    $bundle=ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $root 'config/operational.bundle.synthetic.example.json')))
    $bundle.Configuration.Ai.Enabled=$true;$bundle.Configuration.Outlook.Enabled=$true;$bundle.Configuration.Calendar.Enabled=$true
    $bundle.Revision='ai-human-gate';$bundle.Runtime.MaxPolls=10
    $bp=Join-Path $tmp 'bundle.json';$ep=Join-Path $tmp 'evaluation.private.json'
    [IO.File]::WriteAllText($bp,(ConvertTo-Json $bundle -Depth 30))
    [IO.File]::WriteAllText($ep,(ConvertTo-Json $example -Depth 12))
    $op=Join-Path $src 'Invoke-TfiOperationalConfiguration.ps1'
    $plan=& $op -Action Inspect -Path $bp
    $ext=& $op -Action InspectExternalAi -ExternalAiPath $ep
    $run=& $op -Action Run -Path $bp -ExpectedFingerprint $plan.Fingerprint -ExternalAiPath $ep -ExpectedExternalFingerprint $ext.Fingerprint -MaxPolls 10
    $s=$run.Result.Ai.ExternalEvaluation
    Assert-External ($s.Phase -ceq 'Completed' -and $s.Rows.Count -gt 0 -and $s.Rows.Count -eq $s.Selected -and $s.ReservedMicroUsd -eq 0 -and -not $s.Authorized) 'finite integrated dry-run'
    Assert-External (@($s.Rows | Where-Object {$_.network_attempted -ne 0}).Count -eq 0) 'zero external calls'
    $html=[IO.File]::ReadAllText($run.Result.ReportPath)
    Assert-External ($html.Contains('external-ai-executions') -and $html.Contains('href="configuration.html"') -and $html -notmatch 'TEST_ONLY') 'report and global shortcut'
    $status=& $op -Action Status -Lab $run.Name -ExpectedDatabaseId $run.DatabaseId
    Assert-External ($status.ExternalEvaluation.Fingerprint -ceq $s.Fingerprint -and $status.ExternalEvaluation.Rows.Count -eq $s.Rows.Count) 'persisted status'
    $reportHash=(Get-FileHash -LiteralPath $run.Result.ReportPath).Hash
    $refused=$false
    try {$null=& $op -Action Resume -Lab $run.Name -ExpectedDatabaseId $run.DatabaseId -ExpectedFingerprint $plan.Fingerprint -MaxPolls 1}
    catch {$refused=$_.Exception.Message -ceq 'TFI_AI_EXTERNAL_NO_REPLAY'}
    Assert-External $refused 'external lab replay refused by exact guard'
    Assert-External ((Get-FileHash -LiteralPath $run.Result.ReportPath).Hash -ceq $reportHash) 'report unchanged after refused replay'
    $after=& $op -Action Status -Lab $run.Name -ExpectedDatabaseId $run.DatabaseId
    Assert-External ($after.ExternalEvaluation.Phase -ceq 'Completed' -and $after.ExternalEvaluation.Rows.Count -eq $s.Rows.Count) 'status preserved after refused replay'
    Write-Host ('TFI_AI_EXTERNAL_EVIDENCE lab='+$run.Name+' report='+$run.Result.ReportPath)
    Write-Host ('TFI_AI_HUMAN_DEMO '+(ConvertTo-Json -Compress -InputObject ([pscustomobject]@{Lab=$run.Name;DatabaseId=$run.DatabaseId;ReportPath=$run.Result.ReportPath;BundlePath=$bp;EvaluationPath=$ep;Eligible=$s.Eligible;Selected=$s.Selected;Rows=$s.Rows.Count})))
}
Write-Host ('TFI_AI_EXTERNAL_GATE_OK checks='+$script:checks+' network=0 lab='+$lab)
