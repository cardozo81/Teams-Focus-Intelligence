$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'src/AiExternalProbe.ps1')
$script:checks=0
function Assert-Probe($Condition,[string]$Name) {
    if (-not $Condition) { throw ('TFI_AI_PROBE_TEST: '+$Name) }
    $script:checks++
}
function Assert-Rejected([scriptblock]$Action,[string]$Name) {
    $failed=$false
    try { $null=& $Action } catch { $failed=$true }
    Assert-Probe $failed $Name
}
$config=ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $root 'config/ai/probe.example.json')))
$fixtures=@{
 OpenAI='{"status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"output_text","text":"TFI_OK"}]}],"usage":{"input_tokens":10,"output_tokens":4}}'
 Anthropic='{"type":"message","role":"assistant","stop_reason":"end_turn","content":[{"type":"text","text":"TFI_OK"}],"usage":{"input_tokens":10,"output_tokens":4}}'
 DeepSeek='{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"TFI_OK"}}],"usage":{"prompt_tokens":10,"completion_tokens":4}}'
 Gemini='{"candidates":[{"finishReason":"STOP","content":{"role":"model","parts":[{"text":"TFI_OK"}]}}],"usageMetadata":{"promptTokenCount":10,"candidatesTokenCount":4}}'
}
foreach ($c in $config.Connections) {
    $c.Enabled=$true
    $c.ApiKey='TEST_ONLY_NOT_A_SECRET'
    $selected=Get-TfiAiProbeConnection $config $c.ConnectionId
    $request=New-TfiAiProbeRequest $selected
    Assert-Probe ($request.Uri.StartsWith('https://')) 'HTTPS'
    Assert-Probe (-not $request.Uri.Contains($c.ApiKey)) 'no credential in URI'
    Assert-Probe (($request.Body | ConvertTo-Json -Depth 12) -notmatch 'TEST_ONLY_NOT_A_SECRET') 'no key in body'
    $result=Invoke-TfiAiSyntheticProbe $selected
    Assert-Probe ($result.State -ceq 'ConfigurationValidNotTested' -and -not $result.NetworkAttempted) 'no default network'
    Assert-Probe (($result | ConvertTo-Json) -notmatch 'TEST_ONLY_NOT_A_SECRET') 'sanitized result'
    $valid=Convert-TfiAiProbeResponse $c.Provider 200 $fixtures[$c.Provider]
    Assert-Probe ($valid.State -ceq 'Succeeded' -and $valid.InputTokens -eq 10 -and $valid.OutputTokens -eq 4) 'valid fixture'
    $invalid=Convert-TfiAiProbeResponse $c.Provider 200 ($fixtures[$c.Provider].Replace('TFI_OK','unexpected'))
    Assert-Probe ($invalid.State -cne 'Succeeded') 'wrong response'
    $noUsage=Convert-TfiAiProbeResponse $c.Provider 200 '{}'
    Assert-Probe ($null -eq $noUsage.InputTokens -and $null -eq $noUsage.OutputTokens) 'unknown usage'
    foreach ($status in @(301,401,403,404,429,500)) {
        $failure=Convert-TfiAiProbeResponse $c.Provider $status 'untrusted response'
        Assert-Probe ($failure.State -cne 'Succeeded' -and $null -eq $failure.InputTokens) 'HTTP failure'
    }
    $c | Add-Member -NotePropertyName Endpoint -NotePropertyValue 'https://example.invalid/'
    Assert-Rejected {New-TfiAiProbeRequest $c} 'foreign destination'
    $c.PSObject.Properties.Remove('Endpoint')
    $c.ApiKey=''
    $missing=Invoke-TfiAiSyntheticProbe $c
    Assert-Probe ($missing.State -ceq 'CredentialMissing' -and -not $missing.NetworkAttempted) 'missing credential'
    $c.Enabled=$false
    $disabled=Invoke-TfiAiSyntheticProbe $c
    Assert-Probe ($disabled.State -ceq 'Disabled' -and -not $disabled.NetworkAttempted) 'disabled'
}
$c=$config.Connections[0]
$original=$c.Model
$c.Model='x/../../other'
Assert-Rejected {Get-TfiAiProbeConnection $config $c.ConnectionId} 'model path'
$c.Model=$original
$c.TimeoutMs='30000'
Assert-Rejected {Get-TfiAiProbeConnection $config $c.ConnectionId} 'wrong type'
$c.TimeoutMs=30000
$config.Connections[1].ConnectionId=$c.ConnectionId
Assert-Rejected {Get-TfiAiProbeConnection $config $c.ConnectionId} 'duplicate identity'
Write-Host "TFI_AI_PROBE_OFFLINE_OK checks=$script:checks network=0"
