[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ConfigurationPath,
    [Parameter(Mandatory=$true)][string]$ConnectionId,
    [switch]$AuthorizePaidProbe,
    [switch]$ListModels,
    [switch]$AuthorizeNetwork,
    [ValidatePattern('\A[a-f0-9]{64}\z')][string]$ExpectedConnectionFingerprint
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'AiExternalProbe.ps1')
. (Join-Path $PSScriptRoot 'AiModelDiscovery.ps1')
try {
    if (($ListModels -and $AuthorizePaidProbe) -or (-not $ListModels -and $AuthorizeNetwork)) {throw 'TFI_AI_PROBE_CONFIG'}
    $config=Read-TfiAiProbeConfiguration $ConfigurationPath
    $connection=Get-TfiAiProbeConnection $config $ConnectionId
    if ($ExpectedConnectionFingerprint -and (Get-TfiAiConnectionFingerprint $connection) -cne $ExpectedConnectionFingerprint) {throw 'TFI_AI_PROBE_PIN'}
    if ($ListModels) {$result=Invoke-TfiAiModelDiscovery $connection -AuthorizeNetwork:$AuthorizeNetwork}
    else {$result=Invoke-TfiAiSyntheticProbe $connection -AuthorizePaidProbe:$AuthorizePaidProbe}
    $result | ConvertTo-Json -Depth 5
    if ($result.State -cin @('Succeeded','ConfigurationValidNotTested','NotAuthorized')) { exit 0 }
    exit 2
} catch {
    # Never echo the source file, parser exception, secret, URI, or response.
    if ($ListModels) {'{"Schema":"TFI.Ai.ModelDiscovery/1.0","State":"ConfigurationInvalid","NetworkAttempted":false}'}
    else {'{"Schema":"TFI.Ai.ProbeResult/1.0","State":"ConfigurationInvalid","NetworkAttempted":false}'}
    exit 2
}
