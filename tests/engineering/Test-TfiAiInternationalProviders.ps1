#requires -Version 5.1
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$src=Join-Path $root 'src'
. (Join-Path $src 'AiExternalProbe.ps1')
. (Join-Path $src 'AiModelDiscovery.ps1')
$script:checks=0
function Assert-Intl($Condition,[string]$Name) {
    if (-not $Condition) {throw ('TFI_AI_INTL_GATE '+$Name)}
    $script:checks++
}
function Reject-Intl([scriptblock]$Action,[string]$Name) {
    $failed=$false
    try {$null=& $Action} catch {$failed=$true}
    Assert-Intl $failed $Name
}
foreach ($path in @('AiExternalProbe.ps1','AiModelDiscovery.ps1','Invoke-TfiAiConnectionProbe.ps1','AiExternalEvaluation.ps1','Start-TfiControlCenter.ps1','AiReporting.ps1')) {
    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $src $path),[ref]$tokens,[ref]$errors)
    Assert-Intl ($errors.Count -eq 0) ('parser '+$path)
}
$config=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root 'config/ai/probe.international.example.json')))
Assert-Intl ($config.Connections.Count -eq 16) 'catalog size'
Assert-Intl (@($config.Connections | Where-Object {$_.Enabled -or $_.ApiKey.Length -gt 0}).Count -eq 0) 'safe defaults'
foreach ($c in $config.Connections) {
    $c.Enabled=$true
    $c.Model=switch -CaseSensitive ($c.Provider) {
        'Perplexity' {'openai/fixture'}
        'OpenRouter' {'anthropic/fixture:free'}
        'Ollama' {'qwen3:8b'}
        'LMStudio' {'vendor/fixture'}
        'Fireworks' {'accounts/fireworks/models/fixture'}
        default {'fixture-model'}
    }
    $p=Get-TfiAiExternalProvider $c.Provider
    $c.ApiKey=if ($p.Auth -ceq 'OptionalBearer') {''} else {'TEST_ONLY_NOT_A_SECRET'}
    if ($c.Provider -ceq 'AzureOpenAI') {$c.Endpoint='https://fixture.openai.azure.com/openai/v1/responses'}
    if ($c.Provider -ceq 'Qwen') {$c.Endpoint='https://llm-fixture.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1/chat/completions'}
}
$fixtures=@{
 Responses='{"status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"output_text","text":"TFI_OK"}]}],"usage":{"input_tokens":10,"output_tokens":4}}'
 Messages='{"type":"message","role":"assistant","stop_reason":"end_turn","content":[{"type":"text","text":"TFI_OK"}],"usage":{"input_tokens":10,"output_tokens":4}}'
 Chat='{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"TFI_OK"}}],"usage":{"prompt_tokens":10,"completion_tokens":4}}'
 Gemini='{"candidates":[{"finishReason":"STOP","content":{"role":"model","parts":[{"text":"TFI_OK"}]}}],"usageMetadata":{"promptTokenCount":10,"candidatesTokenCount":4}}'
}
$discoveryCount=0
foreach ($c in $config.Connections) {
    $p=Get-TfiAiExternalProvider $c.Provider
    $selected=Get-TfiAiProbeConnection $config $c.ConnectionId
    $wire=New-TfiAiProbeRequest $selected
    Assert-Intl ($wire.Protocol -ceq $p.Protocol) 'protocol'
    Assert-Intl (($wire.Uri -clike 'https://*' -and -not $wire.Loopback) -or ($wire.Loopback -and $wire.Uri -cmatch '\Ahttp://127\.0\.0\.1:(11434|1234)/v1/chat/completions\z')) 'restricted destination'
    Assert-Intl ($wire.Uri -notmatch 'TEST_ONLY' -and ($wire.Body|ConvertTo-Json -Depth 12) -notmatch 'TEST_ONLY') 'no key in URI or body'
    if ($p.Auth -ceq 'ApiKey') {Assert-Intl ($wire.Headers['api-key'] -ceq $c.ApiKey) 'resource or MiMo header'}
    if ($p.Auth -ceq 'OptionalBearer') {Assert-Intl (-not $wire.Headers.ContainsKey('Authorization')) 'local key optional'}
    if ($p.Protocol -ceq 'Chat') {Assert-Intl ($wire.Body[$p.OutputParameter] -eq 256) 'output cap'}
    if ($c.Provider -ceq 'MiMo') {Assert-Intl ($wire.Body.thinking.type -ceq 'disabled') 'MiMo bounded non-thinking probe'}
    if ($c.Provider -ceq 'Perplexity') {Assert-Intl ($wire.Body.tools.Count -eq 0 -and $wire.Body.max_tool_calls -eq 0) 'no tools'}
    if ($c.Provider -ceq 'OpenRouter') {Assert-Intl (-not $wire.Body.provider.allow_fallbacks -and $wire.Body.provider.data_collection -ceq 'deny') 'gateway policy'}
    $dry=Invoke-TfiAiSyntheticProbe $selected
    Assert-Intl ($dry.State -ceq 'ConfigurationValidNotTested' -and -not $dry.NetworkAttempted) 'probe default offline'
    $valid=Convert-TfiAiProbeResponse $c.Provider 200 $fixtures[$p.Protocol]
    Assert-Intl ($valid.State -ceq 'Succeeded' -and $valid.InputTokens -eq 10 -and $valid.OutputTokens -eq 4) 'response fixture'
    $bad=Convert-TfiAiProbeResponse $c.Provider 200 ($fixtures[$p.Protocol].Replace('TFI_OK','unexpected'))
    Assert-Intl ($bad.State -cne 'Succeeded') 'wrong answer'
    Assert-Intl ((Convert-TfiAiProbeResponse $c.Provider 429 '{}').State -ceq 'RateLimitedOrQuotaExceeded') 'quota'
    $pin=Get-TfiAiConnectionFingerprint $c
    Assert-Intl ($pin -cmatch '\A[a-f0-9]{64}\z') 'fingerprint'
    $old=$c.MaxOutputTokens;$c.MaxOutputTokens=512
    Assert-Intl ((Get-TfiAiConnectionFingerprint $c) -cne $pin) 'pin changes'
    $c.MaxOutputTokens=$old
    $saved=$c.ApiKey
    if ($saved.Length -gt 0) {$c.ApiKey='ANOTHER_TEST_KEY';Assert-Intl ((Get-TfiAiConnectionFingerprint $c) -ceq $pin) 'key rotation excluded';$c.ApiKey=$saved}
    $models=Invoke-TfiAiModelDiscovery $c
    Assert-Intl (-not $models.NetworkAttempted) 'discovery default offline'
    if (Get-TfiAiModelListEndpoint $c.Provider) {
        $discoveryCount++
        Assert-Intl ($models.State -ceq 'NotAuthorized') 'explicit GET consent'
        if ($p.Protocol -ceq 'Gemini') {
            $json='{"models":[{"name":"models/fixture-model","supportedGenerationMethods":["generateContent"]},{"name":"models/embedding","supportedGenerationMethods":["embedContent"]}],"nextPageToken":"fixture"}'
        } else {
            $json=ConvertTo-Json -InputObject @{data=@(@{id=$c.Model},@{id='x/../bad'},@{id=$c.Model});has_more=$true} -Depth 5 -Compress
        }
        $list=Convert-TfiAiModelList $c.Provider $json $saved
        Assert-Intl ($list.Models.Count -eq 1 -and $list.Models[0] -ceq $c.Model -and $list.Partial -and $list.Rejected -eq 1) 'bounded sanitized list'
    } else {Assert-Intl ($models.State -ceq 'NotSupported') 'unsupported discovery'}
}
Assert-Intl ($discoveryCount -eq 12) '12 discovery destinations'
$mi=Get-TfiAiProbeConnection $config 'mimo'
Assert-Intl ((Convert-TfiAiModelList 'MiMo' '{"data":[]}').Models.Count -eq 0) 'empty list'
Assert-Intl ((Convert-TfiAiModelList 'MiMo' '{"data":[{"id":"fixture-model"}]}').Models.Count -eq 1) 'single list'
Assert-Intl ((Convert-TfiAiModelList 'MiMo' '{"data":[{"id":"TEST_ONLY_NOT_A_SECRET"}]}' 'TEST_ONLY_NOT_A_SECRET').Models.Count -eq 0) 'reject echoed key'
Reject-Intl {Convert-TfiAiModelList 'MiMo' '{"data":{}}'} 'invalid array'
$openRouter=Get-TfiAiExternalProvider 'OpenRouter'
Assert-Intl (-not (Test-TfiAiExternalModel $openRouter 'OpenRouter/free')) 'reject auto'
Assert-Intl (-not (Test-TfiAiExternalModel (Get-TfiAiExternalProvider 'Perplexity') 'sonar')) 'reject legacy sonar'
$azure=Get-TfiAiProbeConnection $config 'azureopenai'
$azure.Endpoint='https://fixture.openai.azure.com.evil.invalid/openai/v1/responses'
Reject-Intl {New-TfiAiProbeRequest $azure} 'foreign Azure host'
$azure.Endpoint='https://fixture.openai.azure.com/openai/v1/responses'
$ollama=Get-TfiAiProbeConnection $config 'ollama'
$ollama|Add-Member -NotePropertyName Endpoint -NotePropertyValue 'http://192.168.1.2:11434/v1/chat/completions'
Reject-Intl {New-TfiAiProbeRequest $ollama} 'nonloopback local'
$toolResponse='{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"TFI_OK","tool_calls":[{"type":"function"}]}}]}'
Assert-Intl ((Convert-TfiAiProbeResponse 'MiMo' 200 $toolResponse).State -ceq 'InvalidResponse') 'reject tool calls'
Write-Host ('TFI_AI_INTERNATIONAL_GATE_OK checks='+$script:checks+' providers=16 discovery=12 network=0')
