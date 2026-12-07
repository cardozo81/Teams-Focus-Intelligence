#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Initialize','Publish','Run','Status')][string]$Action,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{32}\z')][string]$LabId,
      [switch]$AuthorizedFictionalLab,[string]$FromUtc,
      [ValidateRange(0,6000)][int]$Through=6000,[string]$Stream='All',
      [ValidateRange(1,100)][int]$Rounds=1,[ValidateRange(1,7)][int]$BatchSize=7,
      [ValidateRange(0,5000)][int]$PollMilliseconds=0,[ValidateRange(1,3600)][int]$BudgetSeconds=300,[switch]$Report,[switch]$AsJson)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'AcquisitionLab.ps1')
$options=@{}
foreach ($key in $PSBoundParameters.Keys) {if ($key -cne 'AsJson') {$options[$key]=$PSBoundParameters[$key]}}
$result=Invoke-TfiAlt05Lab @options
if ($AsJson) {ConvertTo-Json -InputObject $result -Depth 16} else {$result}
