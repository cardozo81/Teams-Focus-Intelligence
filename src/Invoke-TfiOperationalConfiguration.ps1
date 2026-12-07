#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Inspect','Compare','Run','Register','History','Status','Resume','InspectDemandProfile')][string]$Action,
    [string]$Path,
    [string]$PreviousPath,
    [ValidatePattern('\A[a-f0-9]{64}\z')][string]$ExpectedFingerprint,
    [ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$Lab,
    [ValidatePattern('\A[a-f0-9]{32}\z')][string]$ExpectedDatabaseId,
    [ValidateRange(0,10000)][int]$MaxPolls,
    [string]$DemandProfilePath,
    [ValidatePattern('\A[a-f0-9]{64}\z')][string]$ExpectedDemandProfileHash
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'OperationalConfiguration.ps1')
. (Join-Path $PSScriptRoot 'OperationalRepository.ps1')
if ($Action -ceq 'Compare' -and -not $PreviousPath) {throw 'TFI_OP_PREVIOUS_REQUIRED'}
if ($Action -cne 'Compare' -and $PreviousPath) {throw 'TFI_OP_PREVIOUS_UNEXPECTED'}
if ($Action -cnotin @('Run','Register','Resume') -and $ExpectedFingerprint) {throw 'TFI_OP_PIN_UNEXPECTED'}
if ($Action -cnotin @('Resume','Status') -and ($Lab -or $ExpectedDatabaseId)) {throw 'TFI_OP_IDENTITY_UNEXPECTED'}
if ($Action -cnotin @('Run','Resume') -and $PSBoundParameters.ContainsKey('MaxPolls')) {throw 'TFI_OP_POLLS_UNEXPECTED'}
if ($Action -cin @('Resume','Status','History') -and $Path) {throw 'TFI_OP_PATH_UNEXPECTED'}
if ($Action -ceq 'History') {return (Get-TfiOperationalHistory)}
if ($Action -cin @('Resume','Status') -and -not $Lab) {throw 'TFI_OP_LAB_REQUIRED'}
$monitor=Join-Path $PSScriptRoot 'Start-TfiMultichannelMonitor.ps1'
$options=@{}
if ($PSBoundParameters.ContainsKey('MaxPolls')) {$options.MaxPolls=$MaxPolls}
if ($DemandProfilePath -or $ExpectedDemandProfileHash -or $Action -ceq 'InspectDemandProfile') {
    if (-not $DemandProfilePath -or $Action -cnotin @('InspectDemandProfile','Run','Resume') -or
        ($Action -cne 'InspectDemandProfile' -and -not $ExpectedDemandProfileHash)) {throw 'TFI_DEMAND_PROFILE_OPTIONS'}
    . (Join-Path $PSScriptRoot 'DemandSettings.ps1')
    $demand=Read-TfiDemandProfile $DemandProfilePath $ExpectedDemandProfileHash
    if ($Action -ceq 'InspectDemandProfile') {return $demand.Profile}
    $options.DemandProfile=$demand.Value
}
if ($Action -ceq 'Status') {
    $binding=Read-TfiOperationalBinding $Lab
    if ($ExpectedDatabaseId -and $binding.DatabaseId -cne $ExpectedDatabaseId) {throw 'TFI_OP_BINDING_MISMATCH'}
    $storedBundle=Read-TfiRegisteredBundle $binding.Fingerprint
    $plan=New-TfiOperationalPlan $storedBundle
    $settings=ConvertTo-TfiMultichannelSettings $storedBundle.Value.Configuration $storedBundle.Value.PromptCatalog
    $store=Open-TfiPersistence -Name $Lab -ReadOnly -Multichannel -OutlookSemantic -Calendar -Ai -ExpectedDatabaseId $binding.DatabaseId
    try {
        $health=Get-TfiOperationalHealth $store $settings
        return [pscustomobject]@{Name=$Lab;DatabaseId=$binding.DatabaseId;ActiveFingerprint=$binding.Fingerprint;Plan=$plan;Health=$health}
    }
    finally {Close-TfiPersistence $store}
}
if ($Action -ceq 'Resume') {
    if (-not $ExpectedDatabaseId -or -not $ExpectedFingerprint) {throw 'TFI_OP_RESUME_PIN_REQUIRED'}
    $result=& $monitor -Name $Lab -RegisteredFingerprint $ExpectedFingerprint -ExpectedDatabaseId $ExpectedDatabaseId @options
    return [pscustomobject]@{Name=$Lab;DatabaseId=$result.DatabaseId;Plan=$result.OperationalPlan;Result=$result}
}
if (-not $Path -and $Action -cne 'Run') {throw 'TFI_OP_PATH_REQUIRED'}
$bundle=if ($Path) {Read-TfiOperationalBundle $Path} else {Read-TfiRegisteredBundle $ExpectedFingerprint}
$plan=New-TfiOperationalPlan $bundle
if ($Action -ceq 'Inspect') {return $plan}
if ($Action -ceq 'Compare') {
    $prior=New-TfiOperationalPlan (Read-TfiOperationalBundle $PreviousPath)
    return (Compare-TfiOperationalPlan $prior $plan)
}
if (-not $ExpectedFingerprint -or $plan.Fingerprint -cne $ExpectedFingerprint) {throw 'TFI_OP_PIN_MISMATCH'}
Register-TfiOperationalBundle $bundle
if ($Action -ceq 'Register') {return $plan}
$name='wave05-ai-'+[Guid]::NewGuid().ToString('N')
$result=& $monitor -Name $name -RegisteredFingerprint $plan.Fingerprint @options
[pscustomobject]@{Name=$name;DatabaseId=$result.DatabaseId;Plan=$plan;Result=$result}
