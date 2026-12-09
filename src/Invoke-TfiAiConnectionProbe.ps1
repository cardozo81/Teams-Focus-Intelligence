[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ConfigurationPath,
    [Parameter(Mandatory=$true)][string]$ConnectionId,
    [switch]$AuthorizePaidProbe,
    [switch]$ListModels,
    [switch]$AuthorizeNetwork
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'AiExternalProbe.ps1')
. (Join-Path $PSScriptRoot 'AiModelDiscovery.ps1')
try {
    if (($ListModels -and $AuthorizePaidProbe) -or (-not $ListModels -and $AuthorizeNetwork)) {throw 'TFI_AI_PROBE_CONFIG'}
    $file=Get-Item -LiteralPath $ConfigurationPath -Force -ErrorAction Stop
    if ($file -isnot [IO.FileInfo] -or $file.FullName -cnotmatch '\A[A-Za-z]:\\' -or $file.FullName.Substring(2).Contains(':') -or
        [IO.DriveInfo]::new([IO.Path]::GetPathRoot($file.FullName)).DriveType -ne 'Fixed') {throw 'TFI_AI_PROBE_CONFIG'}
    $node=$file
    while ($null -ne $node) {
        if ($node.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'TFI_AI_PROBE_CONFIG'}
        $node=if ($node -is [IO.FileInfo]) {$node.Directory} else {$node.Parent}
    }
    $stream=[IO.File]::Open($file.FullName,'Open','Read','Read')
    try {
        if ($stream.Length -lt 2 -or $stream.Length -gt 262144) {throw 'TFI_AI_PROBE_CONFIG'}
        $reader=[IO.BinaryReader]::new($stream)
        $bytes=$reader.ReadBytes([int]$stream.Length)
        if ($bytes.Length -ne $stream.Length) {throw 'TFI_AI_PROBE_CONFIG'}
    } finally {$stream.Dispose()}
    $raw=[Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xfeff)
    $config=ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    $connection=Get-TfiAiProbeConnection $config $ConnectionId
    $root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')+'\'
    if ($file.FullName.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -and @($config.Connections | Where-Object {$_.ApiKey.Length -gt 0}).Count -gt 0) {throw 'TFI_AI_PROBE_PRIVATE_PATH'}
    if ($ListModels) {$result=Invoke-TfiAiModelDiscovery $connection -AuthorizeNetwork:$AuthorizeNetwork}
    else {$result=Invoke-TfiAiSyntheticProbe $connection -AuthorizePaidProbe:$AuthorizePaidProbe}
    $result | ConvertTo-Json -Depth 5
    if ($result.State -cin @('Succeeded','ConfigurationValidNotTested','NotAuthorized')) { exit 0 }
    exit 2
} catch {
    # Never echo the source file, parser exception, secret, URI, or response.
    '{"Schema":"TFI.Ai.ProbeResult/1.0","State":"ConfigurationInvalid","NetworkAttempted":false}'
    exit 2
}
