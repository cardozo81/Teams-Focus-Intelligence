# ENG-11. Contratos fechados e adaptadores locais sem transporte ou resolução de segredos.
function Get-TfiAiTaskCatalog {
    [ordered]@{
        MessageSemantics=@('TFI-AI-MESSAGE-SEMANTICS','MessageEvidence','TeamsMessage','OutlookEmail')
        ContextRelation=@('TFI-AI-CONTEXT-RELATION','RelationEvidence','TeamsMessage','OutlookEmail')
        CalendarSemantics=@('TFI-AI-CALENDAR-SEMANTICS','CalendarEvidence','TeamsAgenda','OutlookAgenda')
        CalendarRelation=@('TFI-AI-CALENDAR-RELATION','RelationEvidence','TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')
        GroupQualification=@('TFI-AI-GROUP-QUALIFICATION','GroupEvidence','TeamsMessage')
        Insights=@('TFI-AI-INSIGHTS','InsightEvidence','TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')
    }
}

function Assert-TfiAiId($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[a-z][a-z0-9-]{0,31}\z') { throw 'TFI_AI_CONFIG' }
}

function Assert-TfiAiNumber($Value,[int]$Min,[int]$Max) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt $Min -or $Value -gt $Max) { throw 'TFI_AI_CONFIG' }
}

function New-TfiAiRouteSnapshot([string]$Channel,$Prompt,$Profile,$Model,$Provider,[string]$Guard,[string]$PresentationLocale) {
    [pscustomobject][ordered]@{
        Channel=$Channel;Task=$prompt.Task;Provider=$model.Provider;Adapter=$Provider.Adapter
        Model=$model.Id;ModelVersion=$model.Version;Profile=$profile.Id;Deployment=$profile.Deployment
        RequestedEffort=$profile.Effort;Temperature=$profile.Temperature;TimeoutMs=$profile.TimeoutMs
        InputLimit=$profile.InputLimit;OutputLimit=$profile.OutputLimit;InputRate=$model.InputRate;OutputRate=$model.OutputRate
        LatencyMs=$model.LatencyMs;CredentialRef=$profile.CredentialRef;Scenario=$profile.Scenario
        PromptId=$prompt.Id;PromptVersion=$prompt.Version;PromptFingerprint=(Get-TfiOutlookHash ($Guard+[char]10+(ConvertTo-Json $prompt -Depth 6 -Compress)))
        PromptLocale=$prompt.Locale;PresentationLocale=$PresentationLocale;EvidenceMode=$prompt.EvidenceMode
    }
}

function Get-TfiAiConfiguration($Value,$Catalog) {
    Assert-TfiSupervisorShape $Value @('Schema','Enabled','PromptLocale','PresentationLocale','Security','Providers','Models','Profiles','Routing','Limits')
    Assert-TfiSupervisorShape $Value.Security @('Mode','AllowExternal','AllowTools','AllowProviderFallback')
    if ($Value.Schema -cne 'TFI.Ai.Configuration/1.0' -or $Value.Enabled -isnot [bool] -or
        $Value.PromptLocale -cnotmatch '\A[a-z]{2}-[A-Z]{2}\z' -or $Value.PresentationLocale -cnotin @('pt-BR','en-US') -or
        $Value.Security.Mode -cne 'SyntheticOnly') { throw 'TFI_AI_CONFIG' }
    foreach ($flag in @($Value.Security.AllowExternal,$Value.Security.AllowTools,$Value.Security.AllowProviderFallback)) {
        if ($flag -isnot [bool] -or $flag) { throw 'TFI_AI_POLICY' }
    }
    $limits=@('PerCall','PerRun','PerTask','PerChannel','Daily','Monthly','DailyCalls','MonthlyCalls','CallsPerMinute','FailureThreshold','CooldownSeconds')
    Assert-TfiSupervisorShape $Value.Limits $limits
    foreach ($key in $limits) { Assert-TfiAiNumber $Value.Limits.$key 1 100000000 }
    Assert-TfiAiNumber $Value.Limits.CooldownSeconds 1 86400
    foreach ($set in @('Providers','Models','Profiles','Routing')) {
        if ($Value.$set -isnot [array] -or $Value.$set.Count -lt 1 -or $Value.$set.Count -gt 32) { throw 'TFI_AI_CONFIG' }
    }

    $providers=@{}
    foreach ($provider in $Value.Providers) {
        Assert-TfiSupervisorShape $provider @('Id','Adapter','DefaultProfile')
        Assert-TfiAiId $provider.Id
        Assert-TfiAiId $provider.DefaultProfile
        if ($providers.ContainsKey($provider.Id) -or $provider.Adapter -cnotin @('Literal','Conservative')) { throw 'TFI_AI_CONFIG' }
        $providers.Add($provider.Id,$provider)
    }
    $models=@{}
    foreach ($model in $Value.Models) {
        Assert-TfiSupervisorShape $model @('Id','Provider','Version','Efforts','Temperature','MaxInput','MaxOutput','InputRate','OutputRate','LatencyMs')
        Assert-TfiAiId $model.Id
        Assert-TfiAiId $model.Provider
        if ($models.ContainsKey($model.Id) -or $model.Provider -cnotin $providers.Keys -or $model.Version -cnotmatch '\A[0-9]{1,4}\.[0-9]{1,4}\z' -or
            $model.Temperature -isnot [bool] -or $model.Efforts -isnot [array] -or $model.Efforts.Count -notin 1..4 -or
            @($model.Efforts | Select-Object -Unique).Count -ne $model.Efforts.Count) { throw 'TFI_AI_CONFIG' }
        foreach ($effort in $model.Efforts) {
            if ($effort -cnotin @('Standard','Deep','Minimal','Balanced')) { throw 'TFI_AI_CONFIG' }
        }
        foreach ($key in @('MaxInput','MaxOutput','InputRate','OutputRate','LatencyMs')) { Assert-TfiAiNumber $model.$key 1 10000 }
        $models.Add($model.Id,$model)
    }
    $profiles=@{}
    foreach ($profile in $Value.Profiles) {
        Assert-TfiSupervisorShape $profile @('Id','Model','Deployment','Effort','Temperature','TimeoutMs','InputLimit','OutputLimit','CredentialRef','Scenario')
        foreach ($key in @('Id','Model','Deployment')) { Assert-TfiAiId $profile.$key }
        if ($profiles.ContainsKey($profile.Id) -or $profile.Model -cnotin $models.Keys -or
            $profile.CredentialRef -cnotin @('sim:present','sim:missing','sim:invalid') -or
            $profile.Scenario -cnotin @('Normal','Unavailable','Timeout','InvalidResponse','Cancelled','Abstain')) { throw 'TFI_AI_CONFIG' }
        $model=$models[$profile.Model]
        if ($profile.Effort -cnotin $model.Efforts) { throw 'TFI_AI_CAPABILITY' }
        if ($null -ne $profile.Temperature -and (-not $model.Temperature -or
            ($profile.Temperature -isnot [int] -and $profile.Temperature -isnot [long] -and $profile.Temperature -isnot [double]) -or
            -not ($profile.Temperature -ge 0 -and $profile.Temperature -le 2))) { throw 'TFI_AI_CAPABILITY' }
        Assert-TfiAiNumber $profile.TimeoutMs 1 60000
        Assert-TfiAiNumber $profile.InputLimit 1 $model.MaxInput
        Assert-TfiAiNumber $profile.OutputLimit 1 $model.MaxOutput
        $profiles.Add($profile.Id,$profile)
    }
    foreach ($provider in $providers.Values) {
        if ($provider.DefaultProfile -cnotin $profiles.Keys -or $models[$profiles[$provider.DefaultProfile].Model].Provider -cne $provider.Id) { throw 'TFI_AI_CONFIG' }
    }

    $tasks=Get-TfiAiTaskCatalog
    Assert-TfiSupervisorShape $Catalog @('Schema','Guard','Prompts')
    if ($Catalog.Schema -cne 'TFI.Ai.Prompts/1.0' -or $Catalog.Guard -isnot [string] -or
        $Catalog.Guard.Length -notin 1..4096 -or $Catalog.Prompts -isnot [array] -or
        $Catalog.Prompts.Count -notin 6..64) { throw 'TFI_AI_PROMPT' }
    $prompts=@{}
    foreach ($prompt in $Catalog.Prompts) {
        Assert-TfiSupervisorShape $prompt @('Id','Version','Task','Channels','Locale','Instructions','Parameters','Output','PreferredProfile','Restrictions','EvidenceMode')
        if ($prompt.Task -cnotin $tasks.Keys) { throw 'TFI_AI_PROMPT' }
        $task=$tasks[$prompt.Task]
        $key=$prompt.Task+'|'+$prompt.Version+'|'+$prompt.Locale
        if ($prompts.ContainsKey($key) -or $prompt.Id -cne $task[0] -or $prompt.Output -cne $task[1] -or
            $prompt.Version -cnotmatch '\A[0-9]{1,4}\.[0-9]{1,4}\z' -or $prompt.Locale -cnotmatch '\A[a-z]{2}-[A-Z]{2}\z' -or
            $prompt.Instructions -isnot [string] -or $prompt.Instructions.Length -notin 1..4096 -or
            $prompt.Restrictions -cne 'OpaqueEvidenceOnly' -or $prompt.EvidenceMode -cnotin @('Corroborate','AmbiguityOnly') -or
            $prompt.Channels -isnot [array] -or $prompt.Channels.Count -lt 1 -or
            @($prompt.Channels | Where-Object { $_ -cnotin $task[2..($task.Length-1)] }).Count -ne 0 -or
            $prompt.Parameters -isnot [array] -or ($prompt.Parameters -join '|') -cne 'Signal|Baseline|References' -or
            ($null -ne $prompt.PreferredProfile -and $prompt.PreferredProfile -cnotin $profiles.Keys)) { throw 'TFI_AI_PROMPT' }
        $prompts.Add($key,$prompt)
    }
    foreach ($task in $tasks.Keys) {
        if (@($Catalog.Prompts | Where-Object Task -CEQ $task).Count -eq 0) { throw 'TFI_AI_PROMPT' }
    }

    $routes=@{}
    foreach ($route in $Value.Routing) {
        Assert-TfiSupervisorShape $route @('Channel','Task','PromptVersion','Profile','ExplicitProfile')
        if ($route.Channel -cnotin @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda') -or $routes.ContainsKey($route.Channel) -or
            $route.Task -cne $(if ($route.Channel -clike '*Agenda') {'CalendarSemantics'} else {'MessageSemantics'})) { throw 'TFI_AI_ROUTE' }
        foreach ($selection in @($route.Profile,$route.ExplicitProfile)) {
            if ($null -ne $selection -and $selection -cnotin $profiles.Keys) { throw 'TFI_AI_ROUTE' }
        }
        $key=$route.Task+'|'+$route.PromptVersion+'|'+$Value.PromptLocale
        if (-not $prompts.ContainsKey($key) -or $route.Channel -cnotin $prompts[$key].Channels) { throw 'TFI_AI_ROUTE' }
        $prompt=$prompts[$key]
        $profileId=@($route.ExplicitProfile,$route.Profile,$prompt.PreferredProfile | Where-Object { $null -ne $_ } | Select-Object -First 1)
        if ($profileId.Count -eq 0) {
            if ($providers.Count -ne 1) { throw 'TFI_AI_ROUTE' }
            $profileId=@($Value.Providers[0].DefaultProfile)
        }
        $profile=$profiles[$profileId[0]]
        $model=$models[$profile.Model]
        $routes.Add($route.Channel,(New-TfiAiRouteSnapshot $route.Channel $prompt $profile $model $providers[$model.Provider] $Catalog.Guard $Value.PresentationLocale))
    }
    $fingerprint=Get-TfiOutlookHash (ConvertTo-Json @($Value,$Catalog) -Depth 12 -Compress)
    $publicRoutes=@(foreach ($channel in @($routes.Keys | Sort-Object)) {
        $routes[$channel] | Select-Object Channel,Task,Provider,Model,ModelVersion,Profile,Deployment,RequestedEffort,PromptId,PromptVersion,PromptFingerprint,PromptLocale,PresentationLocale
    })
    $evaluation=@(if ($Value.Enabled) {
        foreach ($channel in @($routes.Keys | Sort-Object)) {
            foreach ($prompt in $Catalog.Prompts) {
                if ($prompt.Task -cne $routes[$channel].Task -or $prompt.Locale -cne $Value.PromptLocale -or $channel -cnotin $prompt.Channels) { continue }
                foreach ($profile in $Value.Profiles) {
                    if ($profile.Scenario -cne 'Normal' -or $profile.CredentialRef -cne 'sim:present') { continue }
                    $model=$models[$profile.Model]
                    New-TfiAiRouteSnapshot $channel $prompt $profile $model $providers[$model.Provider] $Catalog.Guard $Value.PresentationLocale
                }
            }
        }
    })
    [pscustomobject]@{Schema='TFI.Ai.EffectiveConfiguration/1.0';Enabled=$Value.Enabled;Fingerprint=$fingerprint;Routes=$routes
        Limits=($Value.Limits | Select-Object -Property $limits);Public=$publicRoutes;Evaluation=$evaluation;PresentationLocale=$Value.PresentationLocale}
}

function New-TfiAiRequest($Route,[string]$Fingerprint,[string]$Signal,[string]$Baseline) {
    [pscustomobject]@{
        Schema='TFI.Ai.Request/1.0';Configuration=$Fingerprint;Task=$Route.Task;Channel=$Route.Channel
        Provider=$Route.Provider;Model=$Route.Model;ModelVersion=$Route.ModelVersion;Profile=$Route.Profile
        RequestedEffort=$Route.RequestedEffort;PromptId=$Route.PromptId;PromptVersion=$Route.PromptVersion;PromptFingerprint=$Route.PromptFingerprint
        PromptLocale=$Route.PromptLocale;PresentationLocale=$Route.PresentationLocale
        Signal=$Signal;Baseline=$Baseline;References=@('signal-1')
    }
}

function Get-TfiAiInputUnits($Request) {
    # Unidade sintética reproduzível. Nenhum tokenizador nem conteúdo original é usado.
    [long](24+[math]::Ceiling(($Request.Signal.Length+$Request.Baseline.Length)/4.0))
}

function Invoke-TfiAiAdapter($Request,$Route) {
    Assert-TfiSupervisorShape $Request @('Schema','Configuration','Task','Channel','Provider','Model','ModelVersion','Profile','RequestedEffort',
        'PromptId','PromptVersion','PromptFingerprint','PromptLocale','PresentationLocale','Signal','Baseline','References')
    foreach ($key in @('Task','Channel','Provider','Model','ModelVersion','Profile','RequestedEffort','PromptId','PromptVersion','PromptFingerprint','PromptLocale','PresentationLocale')) {
        if ($Request.$key -cne $Route.$key) { throw 'TFI_AI_REQUEST' }
    }
    if ($Request.Schema -cne 'TFI.Ai.Request/1.0' -or $Request.Configuration -cnotmatch '\A[0-9a-f]{64}\z' -or
        $Request.References -isnot [array] -or $Request.References.Count -ne 1 -or $Request.References[0] -cne 'signal-1' -or
        $Request.Signal -cnotin @('ExplicitRequest','Direct','Informational','Individual','Meeting','Unknown') -or
        $Request.Baseline -cnotin @('Demand','Informational','Individual','Coordination','Unknown')) { throw 'TFI_AI_REQUEST' }
    $state=switch -CaseSensitive ($Route.CredentialRef) {
        'sim:missing' {'CredentialMissing'}
        'sim:invalid' {'CredentialInvalid'}
        default {
            if ($Route.Scenario -ceq 'Timeout' -or $Route.LatencyMs -gt $Route.TimeoutMs) {'Timeout'}
            elseif ($Route.Scenario -cin @('Unavailable','Cancelled')) {$Route.Scenario}
            else {'Abstained'}
        }
    }
    $latency=if ($state -ceq 'Timeout') {$Route.TimeoutMs} elseif ($state -clike 'Credential*') {0} else {$Route.LatencyMs}
    $inputUnits=if ($state -clike 'Credential*' -or $state -cin @('Unavailable','Cancelled')) {0} else {Get-TfiAiInputUnits $Request}
    $attribute=$null
    $value=$null
    if ($state -ceq 'Abstained' -and $Route.Scenario -cne 'Abstain' -and
        ($Route.EvidenceMode -ceq 'Corroborate' -or $Request.Baseline -ceq 'Unknown')) {
        $value=switch -CaseSensitive ($Request.Task+'|'+$Request.Signal) {
            'MessageSemantics|ExplicitRequest' {'Demand'}
            'MessageSemantics|Informational' {'Informational'}
            'CalendarSemantics|Individual' {'Individual'}
            'CalendarSemantics|Meeting' {if ($Route.Adapter -ceq 'Literal' -or $Route.RequestedEffort -ceq 'Balanced') {'Coordination'}}
        }
    }
    if ($Route.Scenario -ceq 'InvalidResponse' -and $state -ceq 'Abstained') {
        $attribute=[pscustomobject]@{Value='Demand';Supports=@('outside-request');Contradicts=@();Confidence=$null}
        $state='Succeeded'
    } elseif ($null -ne $value) {
        $attribute=[pscustomobject]@{Value=$value;Supports=@('signal-1');Contradicts=@();Confidence=$null}
        $state='Succeeded'
    }
    $outputUnits=if ($null -ne $attribute) {12} elseif ($state -ceq 'Abstained') {4} else {0}
    if ($outputUnits -gt $Route.OutputLimit) { $state='TokenLimit';$attribute=$null;$outputUnits=$Route.OutputLimit }
    [pscustomobject]@{Schema='TFI.Ai.Response/1.0';State=$state;Attribute=$attribute;InputTokens=$inputUnits;OutputTokens=$outputUnits
        LatencyMs=$latency;EffectiveEffort=if ($inputUnits -gt 0) {$Route.RequestedEffort} else {$null}}
}

function Assert-TfiAiResponse($Request,$Route,$Response) {
    Assert-TfiSupervisorShape $Response @('Schema','State','Attribute','InputTokens','OutputTokens','LatencyMs','EffectiveEffort')
    if ($Response.Schema -cne 'TFI.Ai.Response/1.0' -or
        $Response.State -cnotin @('Succeeded','Abstained','Unavailable','CredentialMissing','CredentialInvalid','Timeout','TokenLimit','Cancelled') -or
        (($Response.State -ceq 'Succeeded') -ne ($null -ne $Response.Attribute)) -or
        ($null -ne $Response.EffectiveEffort -and $Response.EffectiveEffort -cne $Route.RequestedEffort)) { throw 'TFI_AI_RESPONSE' }
    Assert-TfiAiNumber $Response.InputTokens 0 ([math]::Min($Route.InputLimit,(Get-TfiAiInputUnits $Request)))
    Assert-TfiAiNumber $Response.OutputTokens 0 $Route.OutputLimit
    Assert-TfiAiNumber $Response.LatencyMs 0 $Route.TimeoutMs
    if ($Response.State -ceq 'Succeeded') {
        $attribute=$Response.Attribute
        Assert-TfiSupervisorShape $attribute @('Value','Supports','Contradicts','Confidence')
        $allowed=switch -CaseSensitive ($Request.Task+'|'+$Request.Signal) {
            'MessageSemantics|ExplicitRequest' {'Demand'}
            'MessageSemantics|Informational' {'Informational'}
            'CalendarSemantics|Individual' {'Individual'}
            'CalendarSemantics|Meeting' {'Coordination'}
        }
        if ($null -eq $allowed -or ($Route.EvidenceMode -ceq 'AmbiguityOnly' -and $Request.Baseline -cne 'Unknown') -or
            $attribute.Value -cne $allowed -or $attribute.Supports -isnot [array] -or $attribute.Supports.Count -ne 1 -or
            $attribute.Supports[0] -cne $Request.References[0] -or $attribute.Contradicts -isnot [array] -or $attribute.Contradicts.Count -ne 0 -or
            $null -ne $attribute.Confidence -or $Response.InputTokens -eq 0 -or $Response.OutputTokens -eq 0 -or
            $null -eq $Response.EffectiveEffort) { throw 'TFI_AI_RESPONSE' }
    }
}
