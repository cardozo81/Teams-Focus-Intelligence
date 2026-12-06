#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Inspect','Compare','Run')][string]$Action,
    [Parameter(Mandatory)][string]$Path,
    [string]$PreviousPath,
    [ValidatePattern('\A[a-f0-9]{64}\z')][string]$ExpectedFingerprint
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'OperationalConfiguration.ps1')
if ($Action -ceq 'Compare' -and -not $PreviousPath) {throw 'TFI_OP_PREVIOUS_REQUIRED'}
if ($Action -cne 'Compare' -and $PreviousPath) {throw 'TFI_OP_PREVIOUS_UNEXPECTED'}
if ($Action -cne 'Run' -and $ExpectedFingerprint) {throw 'TFI_OP_PIN_UNEXPECTED'}
$bundle=Read-TfiOperationalBundle $Path
$plan=New-TfiOperationalPlan $bundle
if ($Action -ceq 'Inspect') {return $plan}
if ($Action -ceq 'Compare') {
    $prior=New-TfiOperationalPlan (Read-TfiOperationalBundle $PreviousPath)
    return (Compare-TfiOperationalPlan $prior $plan)
}
if (-not $ExpectedFingerprint -or $plan.Fingerprint -cne $ExpectedFingerprint) {throw 'TFI_OP_PIN_MISMATCH'}
# O nome é criado pelo lançador; nenhuma reutilização de laboratório anterior nem migração.
$name='wave05-ai-'+[Guid]::NewGuid().ToString('N')
$root=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'TFI-PERSIST-02'
if (Test-Path -LiteralPath (Join-Path $root $name)) {throw 'TFI_OP_LAB_EXISTS'}
Write-Host ('TFI_OP_RUN '+$name+' SHA256='+$plan.Fingerprint)
$result=& (Join-Path $PSScriptRoot 'Start-TfiMultichannelMonitor.ps1') -Name $name -Configuration $bundle.Value.Configuration -PromptCatalog $bundle.Value.PromptCatalog -MaxPolls $bundle.Value.Runtime.MaxPolls -MaxDiskMiB $bundle.Value.Runtime.MaxDiskMiB -OperationalPlan $plan
[pscustomobject]@{Name=$name;Plan=$plan;Result=$result}
