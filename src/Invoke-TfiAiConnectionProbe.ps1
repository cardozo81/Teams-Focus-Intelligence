[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ConfigurationPath,
    [Parameter(Mandatory=$true)][string]$ConnectionId,
    [switch]$AuthorizePaidProbe
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'AiExternalProbe.ps1')
try {
    $file=Get-Item -LiteralPath $ConfigurationPath -ErrorAction Stop
    if ($file -isnot [System.IO.FileInfo] -or $file.Length -gt 262144) { throw 'TFI_AI_PROBE_CONFIG' }
    $config=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file.FullName)) -ErrorAction Stop
    $connection=Get-TfiAiProbeConnection $config $ConnectionId
    $result=Invoke-TfiAiSyntheticProbe $connection -AuthorizePaidProbe:$AuthorizePaidProbe
    $result | ConvertTo-Json -Depth 4
    if ($result.State -cin @('Succeeded','ConfigurationValidNotTested')) { exit 0 }
    exit 2
} catch {
    # Never echo the source file, parser exception, secret, URI, or response.
    '{"Schema":"TFI.Ai.ProbeResult/1.0","State":"ConfigurationInvalid","NetworkAttempted":false}'
    exit 2
}
