#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Inspect','Decide')][string]$Action,
    [Parameter(Mandatory)][ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$Lab,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{32}\z')][string]$DatabaseId,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{64}\z')][string]$Configuration,
    [Parameter(Mandatory)][string]$ProfilePath,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{64}\z')][string]$ProfileFingerprint,
    [string]$ExpectedSnapshot,[string]$ExpectedHead,[string]$Association,[string]$Decision,[string]$Reason,[string]$Reviewer)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'OperationalConfiguration.ps1')
. (Join-Path $PSScriptRoot 'OperationalRepository.ps1')
. (Join-Path $PSScriptRoot 'DemandIntelligence.ps1')
. (Join-Path $PSScriptRoot 'DemandReview.ps1')
Assert-TfiOperationalBinding $Lab $Configuration $DatabaseId
$bundle=Read-TfiRegisteredBundle $Configuration
$settings=ConvertTo-TfiMultichannelSettings $bundle.Value.Configuration $bundle.Value.PromptCatalog
if ($settings.Ai.Enabled) {throw 'TFI_REVIEW_DETERMINISTIC_ONLY'}
$profile=(Read-TfiDemandProfile $ProfilePath $ProfileFingerprint).Profile
$catalogFile=Join-Path $script:tfiSyntheticRoot 'synthetic-data/demand/evidence.v1.json'
$catalog=ConvertTo-TfiDemandEvidence (Read-TfiSyntheticFixture 'synthetic-data/demand/evidence.v1.json')
$catalogHash=(Get-FileHash -LiteralPath $catalogFile -Algorithm SHA256).Hash.ToLowerInvariant()
$store=Open-TfiPersistence -Name $Lab -ReadOnly -Multichannel -OutlookSemantic -Calendar -Ai -ExpectedDatabaseId $DatabaseId
try {
    $context=Get-TfiDemandReviewContext (Read-TfiDemandSnapshot $store $settings) $profile $catalog $DatabaseId $Configuration $catalogHash
    if ($null -eq $context) {throw 'TFI_REVIEW_CAPACITY'}
    if ($Action -ceq 'Inspect') {
        if ($ExpectedSnapshot -or $ExpectedHead -or $Association -or $Decision -or $Reason -or $Reviewer) {throw 'TFI_REVIEW_OPTIONS'}
        $records=@(Read-TfiDemandReviewRecords $store)
        $head=if ($records.Count) {$records[-1].Hash} else {'0'*64}
        [pscustomobject]@{Context=$context;Head=$head;Summary=(Get-TfiDemandReviewSummary $records $context)}
    } else {
        if ($ExpectedSnapshot -cne $context.Snapshot) {throw 'TFI_REVIEW_SNAPSHOT_CHANGED'}
        Save-TfiDemandReviewDecision $store $context $Association $ExpectedHead $Decision $Reason $Reviewer
    }
} finally {Close-TfiPersistence $store}
