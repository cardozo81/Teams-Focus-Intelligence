# ENG-11. A fila nasce na transação do domínio, e a reserva precede a chamada.
function Start-TfiAiLedger($Store,$Configuration,[string]$RunId) {
    if (-not $RunId) { $RunId=[guid]::NewGuid().ToString('N') }
    & (Get-Module TFI.Persistence) {
        param($s,$c)
        $db=$s.Connection
        if ((Invoke-TfiSql $db 'PRAGMA user_version' @{} Scalar) -ne 6) { throw 'TFI_AI_SCHEMA' }
        $tx=Begin-TfiDbTransaction $db $true
        try {
            $p=@{at=(Get-TfiNow);configuration=$c.Fingerprint;metadata=(ConvertTo-Json -InputObject @($c.Public) -Depth 6 -Compress)}
            Invoke-TfiSql $db 'DELETE FROM ai_route' @{} Exec $tx
            Invoke-TfiSql $db "UPDATE ai_work SET state='Interrupted',finished_utc=@at WHERE state='Reserved'" $p Exec $tx
            if ($c.Enabled) {
                Invoke-TfiSql $db @'
INSERT INTO ai_configuration VALUES(@configuration,@at,@metadata)
ON CONFLICT(fingerprint) DO NOTHING
'@ $p Exec $tx
                foreach ($route in $c.Routes.Values) {
                    $p.channel=$route.Channel;$p.task=$route.Task
                    Invoke-TfiSql $db 'INSERT INTO ai_route VALUES(@channel,@task,@configuration)' $p Exec $tx
                }
            }
            $p.current=if ($c.Enabled) {$c.Fingerprint} else {''}
            Invoke-TfiSql $db "UPDATE ai_work SET state='ConfigurationChanged',finished_utc=@at WHERE state='Pending' AND configuration<>@current" $p Exec $tx
            $tx.Commit()
        } finally { $tx.Dispose() }
    } $Store $Configuration
    $runId
}

function Stop-TfiAiIntake($Store) {
    & (Get-Module TFI.Persistence) {param($s) Invoke-TfiSql $s.Connection 'DELETE FROM ai_route'} $Store
}

function Reserve-TfiAiWork($Store,$Row,$Route,$Configuration,[string]$RunId,[long]$InputUnits) {
    $at=[DateTime]::UtcNow
    $format="yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'"
    $invariant=[Globalization.CultureInfo]::InvariantCulture
    $estimate=$InputUnits*$Route.InputRate+[long]$Route.OutputLimit*$Route.OutputRate
    $p=@{id=$Row.id;configuration=$Configuration.Fingerprint;channel=$Row.channel;task=$Row.task;run=$RunId
        profile=$Route.Profile;provider=$Route.Provider;model=$Route.Model;effort=$Route.RequestedEffort;estimate=$estimate
        at=$at.ToString($format,$invariant);day=$at.ToString('yyyy-MM-dd',$invariant);month=$at.ToString('yyyy-MM',$invariant)+'-'
        minute=$at.AddMinutes(-1).ToString($format,$invariant);cool=$at.AddSeconds(-$Configuration.Limits.CooldownSeconds).ToString($format,$invariant)
        failures=[int]$Configuration.Limits.FailureThreshold}
    & (Get-Module TFI.Persistence) {
        param($s,$r,$q,$limits,$units)
        $db=$s.Connection
        $tx=Begin-TfiDbTransaction $db $true
        try {
            $work=Invoke-TfiSql $db "SELECT * FROM ai_work WHERE id=@id AND state='Pending' AND configuration=@configuration" $q Row $tx
            if ($null -eq $work) { throw 'TFI_AI_STALE' }
            $usage=Invoke-TfiSql $db @'
SELECT coalesce(sum(CASE WHEN run_id=@run THEN charged ELSE 0 END),0) AS total_run,
 coalesce(sum(CASE WHEN run_id=@run AND task=@task THEN charged ELSE 0 END),0) AS total_task,
 coalesce(sum(CASE WHEN run_id=@run AND channel=@channel THEN charged ELSE 0 END),0) AS total_channel,
 coalesce(sum(CASE WHEN day=@day THEN charged ELSE 0 END),0) AS total_day,
 coalesce(sum(CASE WHEN day>=@month AND day<=@day THEN charged ELSE 0 END),0) AS total_month,
 count(CASE WHEN day=@day THEN 1 END) AS calls_day,
 count(CASE WHEN day>=@month AND day<=@day THEN 1 END) AS calls_month,
 count(CASE WHEN started_utc>@minute THEN 1 END) AS calls_minute
FROM ai_work WHERE started_utc IS NOT NULL AND (day>=@month OR run_id=@run OR started_utc>@minute)
'@ $q Row $tx
            $recent=Invoke-TfiSql $db @'
SELECT state,finished_utc FROM ai_work WHERE provider=@provider AND started_utc IS NOT NULL
ORDER BY started_utc DESC,id DESC LIMIT @failures
'@ $q Rows $tx
            $conflict=($work.domain -ceq 'Calendar' -and (Invoke-TfiSql $db @'
SELECT count(*) FROM cal_observation o JOIN ai_work w ON o.calendar_key=w.scope AND o.occurrence=w.subject
WHERE w.id=@id AND o.disposition='Conflict'
'@ $q Scalar $tx) -gt 0)
            $q.state=if ($conflict) {'Cancelled'}
                elseif ($units -gt $r.InputLimit) {'TokenLimit'}
                elseif ($q.estimate -gt $limits.PerCall -or $q.estimate+$usage.total_run -gt $limits.PerRun -or
                    $q.estimate+$usage.total_task -gt $limits.PerTask -or $q.estimate+$usage.total_channel -gt $limits.PerChannel -or
                    $q.estimate+$usage.total_day -gt $limits.Daily -or $q.estimate+$usage.total_month -gt $limits.Monthly) {'Budget'}
                elseif ($usage.calls_day -ge $limits.DailyCalls -or $usage.calls_month -ge $limits.MonthlyCalls) {'Quota'}
                elseif ($recent.Count -eq $limits.FailureThreshold -and $recent[0].finished_utc -cgt $q.cool -and
                    @($recent | Where-Object { $_.state -cnotin @('Unavailable','Timeout','InvalidResponse','CredentialMissing','CredentialInvalid','Interrupted') }).Count -eq 0) {'CircuitOpen'}
                elseif ($usage.calls_minute -ge $limits.CallsPerMinute) {'RateLimit'}
                else {'Reserved'}
            if ($q.state -ceq 'Reserved') {
                Invoke-TfiSql $db @'
UPDATE ai_work SET state='Reserved',run_id=@run,profile=@profile,provider=@provider,model=@model,effort=@effort,
 day=@day,started_utc=@at,estimated=@estimate,charged=@estimate WHERE id=@id
'@ $q Exec $tx
            } else {
                Invoke-TfiSql $db @'
UPDATE ai_work SET state=@state,run_id=@run,profile=@profile,provider=@provider,model=@model,effort=@effort,
 finished_utc=@at,estimated=@estimate WHERE id=@id
'@ $q Exec $tx
            }
            $tx.Commit()
            $q.state -ceq 'Reserved'
        } finally { $tx.Dispose() }
    } $Store $Route $p $Configuration.Limits $InputUnits
}

function Complete-TfiAiWork($Store,$Row,$Route,[string]$RunId,$Response) {
    $p=@{id=$Row.id;run=$RunId;state='InvalidResponse';input=0L;output=0L;latency=$null;value=$null;effort=$null
        evidence=$null;supports=$null;charged=$null}
    if ($null -ne $Response) {
        $p.state=$Response.State;$p.input=[long]$Response.InputTokens;$p.output=[long]$Response.OutputTokens
        $p.latency=[long]$Response.LatencyMs;$p.effort=$Response.EffectiveEffort
        $p.charged=$p.input*$Route.InputRate+$p.output*$Route.OutputRate
        if ($p.state -ceq 'Succeeded') { $p.value=$Response.Attribute.Value;$p.evidence='signal-1';$p.supports=1 }
    }
    & (Get-Module TFI.Persistence) {
        param($s,$q)
        $q.at=Get-TfiNow
        Invoke-TfiSql $s.Connection @'
UPDATE ai_work SET state=@state,finished_utc=@at,input_tokens=@input,output_tokens=@output,latency_ms=@latency,
 value=@value,evidence=@evidence,supports=@supports,effective_effort=@effort,simulated_cost=@charged,charged=coalesce(@charged,charged)
WHERE id=@id AND state='Reserved' AND run_id=@run
'@ $q
        if ((Invoke-TfiSql $s.Connection 'SELECT changes()' @{} Scalar) -ne 1) { throw 'TFI_AI_STALE' }
    } $Store $p
}

function Invoke-TfiAiDrain($Store,$Configuration,[string]$RunId,[switch]$Governed) {
    if (-not $Configuration.Enabled) { return }
    $rows=& (Get-Module TFI.Persistence) {
        param($s,$fp,$stable)
        # A ordem de inserção entre fontes muda quando o supervisor é retomado.
        $order=if ($stable) {'domain,scope,subject,revision,task'} else {'id'}
        Invoke-TfiSql $s.Connection "SELECT id,channel,task,signal,baseline FROM ai_work WHERE state='Pending' AND configuration=@fp ORDER BY $order LIMIT 32" @{fp=$fp} Rows
    } $Store $Configuration.Fingerprint ([bool]$Governed)
    foreach ($row in $rows) {
        $route=$Configuration.Routes[$row.channel]
        if ($null -eq $route -or $route.Task -cne $row.task) { throw 'TFI_AI_STALE' }
        $request=New-TfiAiRequest $route $Configuration.Fingerprint $row.signal $row.baseline
        if (-not (Reserve-TfiAiWork $Store $row $route $Configuration $RunId (Get-TfiAiInputUnits $request))) { continue }
        try {
            $response=Invoke-TfiAiAdapter $request $route
            Assert-TfiAiResponse $request $route $response
        } catch { $response=$null }
        Complete-TfiAiWork $Store $row $route $RunId $response
    }
}

function Get-TfiAiInsights($Store,$Configuration,[string]$State) {
    $snapshot=& (Get-Module TFI.Persistence) {
        param($s)
        $db=$s.Connection
        $rows=Invoke-TfiSql $db @'
SELECT configuration,channel,task,state,effective_effort,count(*) AS total,
 count(started_utc) AS calls,sum(input_tokens) AS input_tokens,sum(output_tokens) AS output_tokens,
 sum(estimated) AS estimated,sum(charged) AS charged,sum(simulated_cost) AS simulated_cost,
 count(simulated_cost) AS simulated_cost_count,count(latency_ms) AS latency_count,sum(latency_ms) AS latency_total,
 count(CASE WHEN state='Succeeded' AND baseline<>'Unknown' THEN 1 END) AS comparable,
 count(CASE WHEN state='Succeeded' AND baseline<>'Unknown' AND baseline<>value THEN 1 END) AS divergences
FROM ai_work GROUP BY configuration,channel,task,state,effective_effort ORDER BY configuration,channel,task,state,effective_effort
'@ @{} Rows
        $configurations=Invoke-TfiSql $db 'SELECT fingerprint,activated_utc,metadata FROM ai_configuration ORDER BY activated_utc,fingerprint' @{} Rows
        $at=[datetime]::UtcNow
        $culture=[Globalization.CultureInfo]::InvariantCulture
        $usage=Invoke-TfiSql $db @'
SELECT coalesce(sum(CASE WHEN day=@day THEN charged ELSE 0 END),0) AS day,
 coalesce(sum(charged),0) AS month FROM ai_work WHERE day>=@month AND day<=@day
'@ @{day=$at.ToString('yyyy-MM-dd',$culture);month=($at.ToString('yyyy-MM',$culture)+'-')} Row
        [pscustomobject]@{Rows=@($rows | ForEach-Object {[pscustomobject]$_});Configurations=@($configurations);Usage=$usage}
    } $Store
    [pscustomobject]@{Schema='TFI.Ai.Insights/1.0';State=$State;Configuration=$Configuration.Fingerprint
        PresentationLocale=$Configuration.PresentationLocale;Routes=$Configuration.Public
        DailyAvailable=[math]::Max(0,$Configuration.Limits.Daily-$snapshot.Usage.day)
        MonthlyAvailable=[math]::Max(0,$Configuration.Limits.Monthly-$snapshot.Usage.month)
        Rows=$snapshot.Rows;Configurations=@(foreach ($c in $snapshot.Configurations) {
            $routes=ConvertFrom-Json -InputObject $c.metadata
            [pscustomobject]@{Fingerprint=$c.fingerprint;ActivatedUtc=$c.activated_utc;Routes=@($routes)}
        });Quality=@()}
}
