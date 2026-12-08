# Optional extension of a NEW synthetic schema-6 laboratory only.
# The existing ai_work queue and deterministic outputs are read-only to this evaluator.
. (Join-Path $PSScriptRoot 'AiExternalProbe.ps1')

function Assert-TfiExternalInteger($Value,[long]$Min,[long]$Max) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt $Min -or $Value -gt $Max) {throw 'TFI_AI_EXTERNAL_CONFIG'}
}

function ConvertTo-TfiAiExternalEvaluation($Value) {
    Get-TfiAiProbeFields $Value @('Schema','Revision','ConnectionConfiguration','Routes','Limits')
    if ($Value.Schema -isnot [string] -or $Value.Schema -cne 'TFI.Ai.ExternalEvaluation/1.0' -or
        $Value.Revision -isnot [string] -or $Value.Revision -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.-]{0,63}\z' -or
        $Value.Routes -isnot [array] -or $Value.Routes.Count -lt 1 -or $Value.Routes.Count -gt 4) {throw 'TFI_AI_EXTERNAL_CONFIG'}
    Get-TfiAiProbeFields $Value.Limits @('MaxCalls','MaxCallsPerConnection','MaxCallsPerMinute','BudgetMicroUsd','FailureThreshold')
    foreach ($n in @('MaxCalls','MaxCallsPerConnection','MaxCallsPerMinute')) {Assert-TfiExternalInteger $Value.Limits.$n 1 32}
    Assert-TfiExternalInteger $Value.Limits.BudgetMicroUsd 1 100000000
    Assert-TfiExternalInteger $Value.Limits.FailureThreshold 1 5
    if ($Value.Limits.MaxCallsPerConnection -gt $Value.Limits.MaxCalls -or $Value.Limits.MaxCallsPerMinute -gt $Value.Limits.MaxCalls) {throw 'TFI_AI_EXTERNAL_CONFIG'}
    $routes=@{}
    $public=@(foreach ($route in $Value.Routes) {
        Get-TfiAiProbeFields $route @('Channel','ConnectionId','ReservationMicroUsd')
        if ($route.Channel -isnot [string] -or $route.Channel -cnotin @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda') -or
            $routes.ContainsKey($route.Channel) -or $route.ConnectionId -isnot [string]) {throw 'TFI_AI_EXTERNAL_CONFIG'}
        Assert-TfiExternalInteger $route.ReservationMicroUsd 1 $Value.Limits.BudgetMicroUsd
        $c=Get-TfiAiProbeConnection $Value.ConnectionConfiguration $route.ConnectionId
        if ($c.Enabled -and $c.Model -ceq 'REPLACE_WITH_MODEL_ID') {throw 'TFI_AI_EXTERNAL_CONFIG'}
        $task=if ($route.Channel -clike '*Agenda') {'CalendarSemantics'} else {'MessageSemantics'}
        $routes.Add($route.Channel,[pscustomobject]@{Connection=$c;Task=$task;Reservation=[long]$route.ReservationMicroUsd})
        [pscustomobject][ordered]@{Channel=$route.Channel;Task=$task;ConnectionId=$c.ConnectionId;Provider=$c.Provider;Model=$c.Model
            Enabled=$c.Enabled;TimeoutMs=$c.TimeoutMs;MaxOutputTokens=$c.MaxOutputTokens;ReservationMicroUsd=$route.ReservationMicroUsd}
    })
    $limits=$Value.Limits | Select-Object MaxCalls,MaxCallsPerConnection,MaxCallsPerMinute,BudgetMicroUsd,FailureThreshold
    $metadata=[pscustomobject][ordered]@{Schema='TFI.Ai.ExternalEvaluation.Public/1.0';Revision=$Value.Revision;Prompt='TFI-AI-EXTERNAL-CATEGORICAL/1.0'
        Routes=@($public | Sort-Object Channel);Limits=$limits}
    $fp=Get-TfiOutlookHash (ConvertTo-Json -InputObject $metadata -Depth 8 -Compress)
    [pscustomobject]@{Revision=$Value.Revision;Routes=$routes;Limits=$limits;Public=$metadata;Fingerprint=$fp}
}

function Read-TfiAiExternalEvaluation([string]$Path) {
    try {
        $f=Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($f -isnot [IO.FileInfo] -or $f.Length -gt 262144 -or $f.Length -eq 0 -or
            $f.FullName.StartsWith(([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)) {throw 'TFI_AI_EXTERNAL_CONFIG'}
        $value=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($f.FullName)) -ErrorAction Stop
        ConvertTo-TfiAiExternalEvaluation $value
    } catch {throw 'TFI_AI_EXTERNAL_CONFIG'}
}

function Initialize-TfiAiExternalEvaluation($Store,$External,[bool]$Authorized) {
    $sql=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ai/external-evaluation-v1.sql'))
    & (Get-Module TFI.Persistence) {
        param($s,$c,$approved,$ddl)
        $db=$s.Connection
        if ($s.ReadOnly -or (Invoke-TfiSql $db 'PRAGMA user_version' @{} Scalar) -ne 6 -or
            (Invoke-TfiSql $db 'SELECT count(*) FROM ai_work' @{} Scalar) -ne 0) {throw 'TFI_AI_EXTERNAL_NEW_LAB'}
        $tx=Begin-TfiDbTransaction $db $true
        try {
            Invoke-TfiSql $db $ddl @{} Exec $tx
            $p=@{revision=$c.Revision;fingerprint=$c.Fingerprint;metadata=(ConvertTo-Json -InputObject $c.Public -Depth 8 -Compress)
                authorized=[int]$approved;calls=$c.Limits.MaxCalls;budget=$c.Limits.BudgetMicroUsd}
            Invoke-TfiSql $db 'INSERT INTO ai_external_evaluation_config_v1 VALUES(1,@revision,@fingerprint,@metadata,@authorized,@calls,@budget,0,0)' $p Exec $tx
            $tx.Commit()
        } finally {$tx.Dispose()}
    } $Store $External $Authorized $sql
}

function Test-TfiAiExternalEvaluationExists($Store) {
    & (Get-Module TFI.Persistence) {
        param($s)
        (Invoke-TfiSql $s.Connection "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='ai_external_evaluation_config_v1'" @{} Scalar) -eq 1
    } $Store
}

function Add-TfiAiExternalReservation($Store,$Row,$Route,$External,[bool]$Authorized) {
    $at=[datetime]::UtcNow
    $q=@{id=$Row.id;attempt=[guid]::NewGuid().ToString('N');channel=$Row.channel;task=$Row.task;at=$at.ToString('o')
        minute=$at.AddMinutes(-1).ToString('o');provider=$null;connection=$null;model=$null;reserve=0L;state='NotConfigured'}
    if ($null -ne $Route) {
        $c=$Route.Connection
        $q.provider=$c.Provider;$q.connection=$c.ConnectionId;$q.model=$c.Model
        $q.state=if (-not $c.Enabled) {'Disabled'} elseif ([string]::IsNullOrEmpty($c.ApiKey)) {'CredentialMissing'} elseif (-not $Authorized) {'NotAuthorized'} else {'Reserved'}
        if ($q.state -ceq 'Reserved') {$q.reserve=$Route.Reservation}
    }
    & (Get-Module TFI.Persistence) {
        param($s,$p,$limits)
        $db=$s.Connection;$tx=Begin-TfiDbTransaction $db $true
        try {
            if ((Invoke-TfiSql $db 'SELECT count(*) FROM ai_external_evaluation_v1 WHERE work_id=@id' $p Scalar $tx) -gt 0) {throw 'TFI_AI_EXTERNAL_DUPLICATE'}
            if ($p.state -ceq 'Reserved') {
                $usage=Invoke-TfiSql $db @'
SELECT coalesce(sum(reserved_micro_usd),0) AS reserved,
 count(CASE WHEN reserved_micro_usd>0 THEN 1 END) AS calls,
 count(CASE WHEN reserved_micro_usd>0 AND connection_id=@connection THEN 1 END) AS connection_calls,
 count(CASE WHEN reserved_micro_usd>0 AND started_utc>@minute THEN 1 END) AS minute_calls,
 count(CASE WHEN reserved_micro_usd>0 AND connection_id=@connection AND state NOT IN ('Succeeded','Abstained') THEN 1 END) AS failures
FROM ai_external_evaluation_v1
'@ $p Row $tx
                if ($usage.reserved+$p.reserve -gt $limits.BudgetMicroUsd) {$p.state='BudgetExceeded'}
                elseif ($usage.calls -ge $limits.MaxCalls -or $usage.connection_calls -ge $limits.MaxCallsPerConnection) {$p.state='QuotaExceeded'}
                elseif ($usage.failures -ge $limits.FailureThreshold) {$p.state='CircuitOpen'}
                elseif ($usage.minute_calls -ge $limits.MaxCallsPerMinute) {$p.state='RateLimited'}
            }
            if ($p.state -cne 'Reserved') {$p.reserve=0L;$p.finished=$p.at;$p.network=0}
            else {$p.finished=$null;$p.network=$null}
            Invoke-TfiSql $db @'
INSERT INTO ai_external_evaluation_v1(work_id,attempt_id,channel,task,provider,connection_id,model,state,started_utc,finished_utc,network_attempted,reserved_micro_usd)
VALUES(@id,@attempt,@channel,@task,@provider,@connection,@model,@state,@at,@finished,@network,@reserve)
'@ $p Exec $tx
            $tx.Commit()
            [pscustomobject]@{State=$p.state;AttemptId=$p.attempt}
        } finally {$tx.Dispose()}
    } $Store $q $External.Limits
}

function Complete-TfiAiExternalReservation($Store,$Reservation,$Result) {
    $q=@{attempt=$Reservation.AttemptId;state=$Result.State;finished=$Result.CompletedUtc;network=[int]$Result.NetworkAttempted
        status=$Result.HttpStatus;input=$Result.InputTokens;output=$Result.OutputTokens;latency=$Result.LatencyMs;value=$Result.Value}
    & (Get-Module TFI.Persistence) {
        param($s,$p)
        Invoke-TfiSql $s.Connection @'
UPDATE ai_external_evaluation_v1 SET state=@state,finished_utc=@finished,network_attempted=@network,http_status=@status,
input_tokens=@input,output_tokens=@output,latency_ms=@latency,value=@value WHERE attempt_id=@attempt AND state='Reserved'
'@ $p Exec
        if ((Invoke-TfiSql $s.Connection 'SELECT changes()' @{} Scalar) -ne 1) {throw 'TFI_AI_EXTERNAL_STALE'}
    } $Store $q
}

function Invoke-TfiAiExternalEvaluation($Store,$External,[bool]$Authorized) {
    # This entry point is called only after the finite synthetic supervisor exits.
    # Limit the audit selection explicitly; no retries, replay, fallback or source access.
    $selection=& (Get-Module TFI.Persistence) {
        param($s)
        $db=$s.Connection
        $total=Invoke-TfiSql $db 'SELECT count(*) FROM ai_work' @{} Scalar
        $rows=@(Invoke-TfiSql $db 'SELECT id,channel,task,signal,baseline FROM ai_work ORDER BY id LIMIT 256' @{} Rows)
        Invoke-TfiSql $db 'UPDATE ai_external_evaluation_config_v1 SET eligible=@total,selected=@selected WHERE singleton=1' @{total=$total;selected=$rows.Count} Exec
        [pscustomobject]@{Rows=$rows}
    } $Store
    foreach ($row in $selection.Rows) {
        $route=$External.Routes[$row.channel]
        if ($null -ne $route -and $row.task -cne $route.Task) {throw 'TFI_AI_EXTERNAL_TASK'}
        $evidence=[pscustomobject]@{Task=$row.task;Signal=$row.signal;Baseline=$row.baseline}
        $null=Get-TfiAiExternalAllowed $evidence
        $reservation=Add-TfiAiExternalReservation $Store $row $route $External $Authorized
        if ($reservation.State -cne 'Reserved') {continue}
        $result=Invoke-TfiAiSyntheticProbe $route.Connection -AuthorizePaidProbe -Evidence $evidence
        Complete-TfiAiExternalReservation $Store $reservation $result
    }
}

function Get-TfiAiExternalEvaluationSnapshot($Store) {
    if (-not (Test-TfiAiExternalEvaluationExists $Store)) {return $null}
    & (Get-Module TFI.Persistence) {
        param($s)
        $db=$s.Connection
        $c=Invoke-TfiSql $db 'SELECT * FROM ai_external_evaluation_config_v1 WHERE singleton=1' @{} Row
        $rows=@(Invoke-TfiSql $db @'
SELECT attempt_id,channel,task,provider,connection_id,model,state,started_utc,finished_utc,network_attempted,http_status,
 input_tokens,output_tokens,latency_ms,reserved_micro_usd,value FROM ai_external_evaluation_v1 ORDER BY work_id
'@ @{} Rows)
        $reserved=Invoke-TfiSql $db 'SELECT coalesce(sum(reserved_micro_usd),0) FROM ai_external_evaluation_v1' @{} Scalar
        [pscustomobject]@{Schema='TFI.Ai.ExternalEvaluation.Snapshot/1.0';Revision=$c.revision;Fingerprint=$c.fingerprint
            Plan=(ConvertFrom-Json -InputObject $c.metadata);Authorized=($c.authorized -eq 1);Eligible=$c.eligible;Selected=$c.selected
            MaxCalls=$c.max_calls;BudgetMicroUsd=$c.budget_micro_usd;ReservedMicroUsd=$reserved
            RemainingMicroUsd=[math]::Max(0,$c.budget_micro_usd-$reserved);Rows=@($rows | ForEach-Object {[pscustomobject]$_})}
    } $Store
}
