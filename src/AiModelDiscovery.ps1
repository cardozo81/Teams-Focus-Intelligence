# Bounded, explicitly authorized discovery; only model IDs leave the transport layer.
# Provider list endpoints are independently allowlisted, not inferred from user URLs.
function Get-TfiAiModelListEndpoint([string]$Provider) {
    switch -CaseSensitive ($Provider) {
        'OpenAI' {'https://api.openai.com/v1/models'}
        'Anthropic' {'https://api.anthropic.com/v1/models'}
        'MiMo' {'https://api.xiaomimimo.com/v1/models'}
        'DeepSeek' {'https://api.deepseek.com/models'}
        'Perplexity' {'https://api.perplexity.ai/v1/models'}
        'Gemini' {'https://generativelanguage.googleapis.com/v1beta/models'}
        'xAI' {'https://api.x.ai/v1/models'}
        'Mistral' {'https://api.mistral.ai/v1/models'}
        'Groq' {'https://api.groq.com/openai/v1/models'}
        'OpenRouter' {'https://openrouter.ai/api/v1/models'}
        'Ollama' {'http://127.0.0.1:11434/v1/models'}
        'LMStudio' {'http://127.0.0.1:1234/v1/models'}
        default {return $null}
    }
}
function Convert-TfiAiModelList([string]$Provider,[string]$Json,[string]$Credential='') {
    Set-StrictMode -Off
    $p=Get-TfiAiExternalProvider $Provider
    $v=ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    if ($v -isnot [pscustomobject]) {throw 'TFI_AI_MODELS_RESPONSE'}
    $items=if ($Provider -ceq 'Gemini') {$v.models} else {$v.data}
    # Do not lose a one-element or empty JSON array through the pipeline.
    if ($Provider -ceq 'Gemini') {$items=$v.models} else {$items=$v.data}
    if ($items -isnot [array]) {throw 'TFI_AI_MODELS_RESPONSE'}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $ids=[Collections.Generic.List[string]]::new()
    $rejected=0
    $truncated=$false
    foreach ($item in $items) {
        if ($item -isnot [pscustomobject]) {$rejected++;continue}
        $id=$item.id
        if ($Provider -ceq 'Gemini') {
            if ($item.name -isnot [string] -or -not $item.name.StartsWith('models/',[StringComparison]::Ordinal) -or
                $item.supportedGenerationMethods -isnot [array] -or 'generateContent' -cnotin $item.supportedGenerationMethods) {$rejected++;continue}
            $id=$item.name.Substring(7)
        }
        if (-not (Test-TfiAiExternalModel $p $id) -or $id -ceq 'REPLACE_WITH_MODEL_ID' -or
            ($Credential.Length -gt 0 -and $id.Contains($Credential))) {$rejected++;continue}
        if (-not $seen.Add($id)) {continue}
        if ($ids.Count -ge 500) {$truncated=$true;continue}
        $ids.Add($id)
    }
    $ids.Sort([StringComparer]::Ordinal)
    [pscustomobject]@{Models=@($ids.ToArray());Partial=($truncated -or $v.has_more -eq $true -or -not [string]::IsNullOrEmpty([string]$v.nextPageToken));Rejected=$rejected}
}

function Invoke-TfiAiModelDiscovery($Connection,[switch]$AuthorizeNetwork) {
    $result=[pscustomobject]@{Schema='TFI.Ai.ModelDiscovery/1.0';Provider=$Connection.Provider;ConnectionId=$Connection.ConnectionId
        State='NotAuthorized';ObservedUtc=$null;NetworkAttempted=$false;HttpStatus=$null;Models=@();Partial=$null;Rejected=$null}
    $handler=$null;$client=$null;$message=$null;$response=$null
    try {
        $spec=New-TfiAiProbeRequest $Connection
        $uri=Get-TfiAiModelListEndpoint $Connection.Provider
        if (-not $uri) {$result.State='NotSupported';return $result}
        if (-not $AuthorizeNetwork) {return $result}
        if ($Connection.Provider -cne 'Perplexity' -and -not (Test-TfiAiExternalCredential $Connection)) {$result.State='CredentialMissing';return $result}
        Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
        $handler=[System.Net.Http.HttpClientHandler]::new()
        $handler.AllowAutoRedirect=$false;$handler.UseCookies=$false;$handler.UseDefaultCredentials=$false
        if ($spec.Loopback) {$handler.UseProxy=$false}
        $client=[System.Net.Http.HttpClient]::new($handler)
        $client.Timeout=[timespan]::FromMilliseconds($Connection.TimeoutMs)
        $client.MaxResponseContentBufferSize=2097152
        $message=[System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get,[uri]$uri)
        # Perplexity's model list is public, so no credential is sent there.
        if ($Connection.Provider -cne 'Perplexity') {
            foreach ($name in $spec.Headers.Keys) {
                if (-not $message.Headers.TryAddWithoutValidation($name,[string]$spec.Headers[$name])) {throw 'TFI_AI_MODELS_HEADER'}
            }
        }
        $result.NetworkAttempted=$true
        $response=$client.SendAsync($message).GetAwaiter().GetResult()
        $result.HttpStatus=[int]$response.StatusCode
        if ($result.HttpStatus -lt 200 -or $result.HttpStatus -ge 300) {
            $result.State=(Convert-TfiAiProbeResponse $Connection.Provider $result.HttpStatus '').State
            return $result
        }
        try {
            $parsed=Convert-TfiAiModelList $Connection.Provider ($response.Content.ReadAsStringAsync().GetAwaiter().GetResult()) $Connection.ApiKey
            $result.Models=$parsed.Models;$result.Partial=$parsed.Partial;$result.Rejected=$parsed.Rejected
            $result.State='Succeeded'
        } catch {$result.State='InvalidResponse'}
        return $result
    } catch {
        $result.State=if ($result.NetworkAttempted) {'TransportOrResponseError'} else {'ConfigurationOrRuntimeError'}
        return $result
    } finally {
        if ($null -ne $response) {$response.Dispose()}
        if ($null -ne $message) {$message.Dispose()}
        if ($null -ne $client) {$client.Dispose()} elseif ($null -ne $handler) {$handler.Dispose()}
        $result.ObservedUtc=[datetime]::UtcNow.ToString('o')
    }
}
