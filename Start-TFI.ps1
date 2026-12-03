#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidatePattern('\Am8-[A-Za-z0-9][A-Za-z0-9_-]{0,59}\z')][string]$Name='m8-demo',
    [string]$FromUtc,
    [switch]$AcknowledgeSyntheticGap,
    [ValidateRange(0,10000)][int]$MaxPolls=0,
    [ValidateRange(32,1024)][int]$MaxDiskMiB=512
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$parameters=@{Name=$Name;MaxPolls=$MaxPolls;MaxDiskMiB=$MaxDiskMiB}
if ($PSBoundParameters.ContainsKey('FromUtc')) { $parameters.FromUtc=$FromUtc }
if ($PSBoundParameters.ContainsKey('AcknowledgeSyntheticGap')) { $parameters.AcknowledgeSyntheticGap=$AcknowledgeSyntheticGap.IsPresent }
& (Join-Path $PSScriptRoot 'src/Start-TfiSyntheticMonitor.ps1') @parameters
