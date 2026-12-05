#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Name='m8-demo',
    [string]$FromUtc,
    [switch]$AcknowledgeSyntheticGap,
    [ValidateRange(0,10000)][int]$MaxPolls=0,
    [ValidateRange(32,1024)][int]$MaxDiskMiB=512,
    [switch]$Multisource,$SupervisorConfiguration
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if ($Multisource) {
    if ($PSBoundParameters.ContainsKey('FromUtc') -or $PSBoundParameters.ContainsKey('AcknowledgeSyntheticGap')) { throw 'TFI_MULTI_PER_SOURCE_BOUNDARY' }
    if (-not $PSBoundParameters.ContainsKey('Name')) { $Name='wave03-demo' }
    & (Join-Path $PSScriptRoot 'src/Start-TfiMultisourceMonitor.ps1') -Name $Name -Configuration $SupervisorConfiguration -MaxPolls $MaxPolls -MaxDiskMiB $MaxDiskMiB
    return
}
if ($PSBoundParameters.ContainsKey('SupervisorConfiguration')) { throw 'TFI_MULTI_OPT_IN_REQUIRED' }
$parameters=@{Name=$Name;MaxPolls=$MaxPolls;MaxDiskMiB=$MaxDiskMiB}
if ($PSBoundParameters.ContainsKey('FromUtc')) { $parameters.FromUtc=$FromUtc }
if ($PSBoundParameters.ContainsKey('AcknowledgeSyntheticGap')) { $parameters.AcknowledgeSyntheticGap=$AcknowledgeSyntheticGap.IsPresent }
& (Join-Path $PSScriptRoot 'src/Start-TfiSyntheticMonitor.ps1') @parameters
