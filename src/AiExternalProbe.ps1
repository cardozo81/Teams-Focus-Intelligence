# External provider protocol boundary, synthetic connection probe only.
# No source adapters, arbitrary messages, tools, or canonical state changes.
function Get-TfiAiProbeFields($Object, [string[]]$Required, [string[]]$Optional = @()) {
    if ($null -eq $Object -or $Object -isnot [pscustomobject]) { throw 'TFI_AI_PROBE_CONFIG' }
    $names = @($Object.PSObject.Properties.Name)
    foreach ($n in $Required) { if ($n -cnotin $names) { throw 'TFI_AI_PROBE_CONFIG' } }
    foreach ($n in $names) { if ($n -cnotin ($Required + $Optional)) { throw 'TFI_AI_PROBE_CONFIG' } }
}

function Get-TfiAiProbeConnection($Configuration, [string]$ConnectionId) {
    Get-TfiAiProbeFields $Configuration @('Schema','Connections')
    if ($Configuration.Schema -isnot [string] -or $Configuration.Schema -cne 'TFI.Ai.ProbeConfiguration/1.0' -or
        $Configuration.Connections -isnot [array] -or $Configuration.Connections.Count -lt 1 -or
        $Configuration.Connections.Count -gt 32) { throw 'TFI_AI_PROBE_CONFIG' }
    $ids = @()
    $selected = $null
    foreach ($c in $Configuration.Connections) {
        Get-TfiAiProbeFields $c @('ConnectionId','Provider','Enabled','Model','ApiKey','TimeoutMs','MaxOutputTokens') @('Endpoint')
        if ($c.ConnectionId -isnot [string] -or $c.ConnectionId -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}\z' -or
            $c.ConnectionId -in $ids -or $c.Enabled -isnot [bool] -or
            $c.Provider -isnot [string] -or $c.Provider -cnotin @('OpenAI','Anthropic','DeepSeek','Gemini') -or
            $c.Model -isnot [string] -or $c.Model -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}\z' -or
            $c.ApiKey -isnot [string] -or ($c.ApiKey.Length -gt 0 -and $c.ApiKey -cnotmatch '\A[!-~]{1,4096}\z') -or
            ($c.TimeoutMs -isnot [int] -and $c.TimeoutMs -isnot [long]) -or $c.TimeoutMs -lt 1000 -or $c.TimeoutMs -gt 120000 -or
            ($c.MaxOutputTokens -isnot [int] -and $c.MaxOutputTokens -isnot [long]) -or $c.MaxOutputTokens -lt 64 -or $c.MaxOutputTokens -gt 1024) {
            throw 'TFI_AI_PROBE_CONFIG'
        }
        $null = New-TfiAiProbeRequest $c
        $ids += $c.ConnectionId
        if ($c.ConnectionId -ceq $ConnectionId) { $selected = $c }
    }
    if ($null -eq $selected) { throw 'TFI_AI_PROBE_CONFIG' }
    return $selected
}

function New-TfiAiProbeRequest($Connection) {
    if ($Connection.Model -isnot [string] -or $Connection.Model -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}\z' -or
        $Connection.ApiKey -isnot [string] -or ($Connection.ApiKey.Length -gt 0 -and $Connection.ApiKey -cnotmatch '\A[!-~]{1,4096}\z')) { throw 'TFI_AI_PROBE_CONFIG' }
    $model = $Connection.Model
    $limit = $Connection.MaxOutputTokens
    $prompt = 'This is a synthetic connectivity test. Reply with exactly TFI_OK and nothing else.'
    $headers = @{}
    switch -CaseSensitive ($Connection.Provider) {
        'OpenAI' {
            $uri = 'https://api.openai.com/v1/responses'
            $headers.Authorization = 'Bearer ' + $Connection.ApiKey
            $body = @{model=$model;input=$prompt;max_output_tokens=$limit;store=$false;stream=$false}
        }
        'Anthropic' {
            $uri = 'https://api.anthropic.com/v1/messages'
            $headers['x-api-key'] = $Connection.ApiKey
            $headers['anthropic-version'] = '2023-06-01'
            $body = @{model=$model;messages=@(@{role='user';content=$prompt});max_tokens=$limit;stream=$false}
        }
        'DeepSeek' {
            $uri = 'https://api.deepseek.com/chat/completions'
            $headers.Authorization = 'Bearer ' + $Connection.ApiKey
            $body = @{model=$model;messages=@(@{role='user';content=$prompt});max_tokens=$limit;stream=$false}
        }
        'Gemini' {
            $uri = 'https://generativelanguage.googleapis.com/v1beta/models/' + $model + ':generateContent'
            $headers['x-goog-api-key'] = $Connection.ApiKey
            $body = @{contents=@(@{role='user';parts=@(@{text=$prompt})});generationConfig=@{maxOutputTokens=$limit;candidateCount=1}}
        }
        default { throw 'TFI_AI_PROBE_CONFIG' }
    }
    # Fixed HTTPS destination; no custom endpoint or redirect in this slice.
    if ('Endpoint' -cin @($Connection.PSObject.Properties.Name) -and
        ($Connection.Endpoint -isnot [string] -or $Connection.Endpoint -cne $uri)) { throw 'TFI_AI_PROBE_CONFIG' }
    [pscustomobject]@{Uri=$uri;Headers=$headers;Body=$body}
}

function Get-TfiAiProbeCount($Value) {
    if (($Value -is [int] -or $Value -is [long]) -and $Value -ge 0) { return [long]$Value }
    return $null
}

function Convert-TfiAiProbeResponse([string]$Provider, [int]$HttpStatus, [string]$Json) {
    $r = [pscustomobject]@{State='InvalidResponse';InputTokens=$null;OutputTokens=$null}
    if ($HttpStatus -lt 200 -or $HttpStatus -ge 300) {
        $r.State = switch ($HttpStatus) {
            400 {'ConfigurationRejected'}
            401 {'AuthenticationFailed'}
            402 {'PaymentRequired'}
            403 {'AuthorizationDenied'}
            404 {'EndpointOrModelUnavailable'}
            408 {'Timeout'}
            429 {'RateLimitedOrQuotaExceeded'}
            default {
                if ($HttpStatus -ge 300 -and $HttpStatus -lt 400) {'RedirectBlocked'}
                elseif ($HttpStatus -ge 500) {'ProviderError'}
                else {'HttpError'}
            }
        }
        return $r
    }
    try { $p = ConvertFrom-Json -InputObject $Json -ErrorAction Stop } catch { return $r }
    if ($p -isnot [pscustomobject]) { return $r }
    $pieces = @()
    $complete = $false
    switch -CaseSensitive ($Provider) {
        'OpenAI' {
            $r.InputTokens = Get-TfiAiProbeCount $p.usage.input_tokens
            $r.OutputTokens = Get-TfiAiProbeCount $p.usage.output_tokens
            $complete = $p.status -ceq 'completed'
            foreach ($item in @($p.output)) {
                if ($item.type -ceq 'message' -and $item.role -ceq 'assistant' -and $item.status -ceq 'completed') {
                    foreach ($part in @($item.content)) {
                        if ($part.type -ceq 'output_text' -and $part.text -is [string]) { $pieces += $part.text }
                    }
                }
            }
        }
        'Anthropic' {
            $r.InputTokens = Get-TfiAiProbeCount $p.usage.input_tokens
            $r.OutputTokens = Get-TfiAiProbeCount $p.usage.output_tokens
            $complete = $p.type -ceq 'message' -and $p.role -ceq 'assistant' -and $p.stop_reason -ceq 'end_turn'
            foreach ($part in @($p.content)) {
                if ($part.type -ceq 'text' -and $part.text -is [string]) { $pieces += $part.text }
            }
        }
        'DeepSeek' {
            $r.InputTokens = Get-TfiAiProbeCount $p.usage.prompt_tokens
            $r.OutputTokens = Get-TfiAiProbeCount $p.usage.completion_tokens
            if (@($p.choices).Count -eq 1) {
                $choice = @($p.choices)[0]
                $complete = $choice.finish_reason -ceq 'stop' -and $choice.message.role -ceq 'assistant'
                if ($choice.message.content -is [string]) { $pieces += $choice.message.content }
            }
        }
        'Gemini' {
            $r.InputTokens = Get-TfiAiProbeCount $p.usageMetadata.promptTokenCount
            # candidatesTokenCount is reported candidate output, not total billed usage.
            $r.OutputTokens = Get-TfiAiProbeCount $p.usageMetadata.candidatesTokenCount
            if (@($p.candidates).Count -eq 1) {
                $choice = @($p.candidates)[0]
                $complete = $choice.finishReason -ceq 'STOP' -and $choice.content.role -ceq 'model'
                foreach ($part in @($choice.content.parts)) {
                    if ($part.thought -ne $true -and $part.text -is [string]) { $pieces += $part.text }
                }
            }
        }
    }
    if (-not $complete) { $r.State = 'IncompleteOrInvalidResponse' }
    elseif (($pieces -join '').Trim() -ceq 'TFI_OK') { $r.State = 'Succeeded' }
    return $r
}

function Invoke-TfiAiSyntheticProbe($Connection, [switch]$AuthorizePaidProbe) {
    $result = [pscustomobject]@{
        Schema='TFI.Ai.ProbeResult/1.0';AttemptId=[guid]::NewGuid().ToString('N')
        Mode='ExternalSyntheticProbe';Provider=$Connection.Provider;State='ConfigurationInvalid'
        StartedUtc=[datetime]::UtcNow.ToString('o');CompletedUtc=$null;LatencyMs=$null
        NetworkAttempted=$false;HttpStatus=$null;InputTokens=$null;OutputTokens=$null;Retries=0
    }
    $handler=$null; $client=$null; $message=$null; $response=$null; $clock=$null
    try {
        $spec = New-TfiAiProbeRequest $Connection
        if (-not $Connection.Enabled) { $result.State='Disabled'; return $result }
        if ([string]::IsNullOrEmpty($Connection.ApiKey)) { $result.State='CredentialMissing'; return $result }
        if (-not $AuthorizePaidProbe) { $result.State='ConfigurationValidNotTested'; return $result }
        Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
        $handler = [System.Net.Http.HttpClientHandler]::new()
        $handler.AllowAutoRedirect = $false
        $handler.UseCookies = $false
        $handler.UseDefaultCredentials = $false
        $client = [System.Net.Http.HttpClient]::new($handler)
        $client.Timeout = [timespan]::FromMilliseconds($Connection.TimeoutMs)
        $client.MaxResponseContentBufferSize = 1048576
        $message = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Post,[uri]$spec.Uri)
        foreach ($name in $spec.Headers.Keys) {
            if (-not $message.Headers.TryAddWithoutValidation($name,[string]$spec.Headers[$name])) { throw 'TFI_AI_PROBE_HEADER' }
        }
        $message.Content = [System.Net.Http.StringContent]::new(($spec.Body | ConvertTo-Json -Depth 12 -Compress),[text.encoding]::UTF8,'application/json')
        $clock = [diagnostics.stopwatch]::StartNew()
        $result.NetworkAttempted = $true
        $response = $client.SendAsync($message).GetAwaiter().GetResult()
        $result.HttpStatus = [int]$response.StatusCode
        $raw = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        $parsed = Convert-TfiAiProbeResponse $Connection.Provider $result.HttpStatus $raw
        $result.State=$parsed.State; $result.InputTokens=$parsed.InputTokens; $result.OutputTokens=$parsed.OutputTokens
        return $result
    } catch {
        if ($result.NetworkAttempted) {
            $result.State='TransportOrResponseError'
            $e=$_.Exception
            while ($null -ne $e) {
                if ($e -is [System.OperationCanceledException] -or $e -is [System.TimeoutException]) { $result.State='Timeout'; break }
                $e=$e.InnerException
            }
        } else { $result.State='ConfigurationOrRuntimeError' }
        return $result
    } finally {
        if ($null -ne $clock) { $clock.Stop(); $result.LatencyMs=$clock.ElapsedMilliseconds }
        if ($null -ne $response) { $response.Dispose() }
        if ($null -ne $message) { $message.Dispose() }
        if ($null -ne $client) { $client.Dispose() } elseif ($null -ne $handler) { $handler.Dispose() }
        $result.CompletedUtc=[datetime]::UtcNow.ToString('o')
    }
}
