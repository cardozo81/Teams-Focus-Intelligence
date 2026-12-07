#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ConfigurationPath,
      [string]$OutlookPolicyPath='',[switch]$ProbeOutlookEnvironment,[switch]$IncludeEvidence)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
# Inspeção declarativa; não abre fonte, cliente, rede ou banco.
$surfaces=@('TeamsMessages','OutlookEmail','TeamsAgenda','OutlookAgenda')
$root=Split-Path -Parent $PSScriptRoot
try {
    if ($IncludeEvidence -and (-not $OutlookPolicyPath.Length -or -not $ProbeOutlookEnvironment)) {throw 'TFI_ACQ_EVIDENCE_PARAMETERS'}
    $file=[IO.FileInfo]::new([IO.Path]::GetFullPath($ConfigurationPath))
    if (-not $file.Exists -or $file.Length -lt 1 -or $file.Length -gt 262144) {throw 'TFI_ACQ_CONFIG_FILE'}
    $bytes=[IO.File]::ReadAllBytes($file.FullName)
    if ($bytes.Length -gt 262144) {throw 'TFI_ACQ_CONFIG_FILE'}
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    $config=ConvertFrom-Json -InputObject ($utf8.GetString($bytes))
    if ($config -isnot [pscustomobject] -or @($config.PSObject.Properties).Count -ne 2 -or
        @($config.PSObject.Properties | Where-Object {$_.Name -cnotin @('Schema','Sources')}).Count -ne 0 -or
        $config.Schema -cne 'TFI.Acquisition.Config/1.0' -or $config.Sources -isnot [array] -or
        $config.Sources.Count -ne 4) {throw 'TFI_ACQ_CONFIG_SHAPE'}
    Import-Module (Join-Path $root 'adapters/input/TFI.Source.Local/TFI.Source.Local.psd1') -ErrorAction Stop
    $selection=$null
    if ($OutlookPolicyPath.Length -or $ProbeOutlookEnvironment) {
        $preference='Auto'
        if ($OutlookPolicyPath.Length) {
            $policyFile=[IO.FileInfo]::new([IO.Path]::GetFullPath($OutlookPolicyPath))
            if (-not $policyFile.Exists -or $policyFile.Length -lt 1 -or $policyFile.Length -gt 4096) {throw 'TFI_ACQ_OUTLOOK_POLICY'}
            $policyBytes=[IO.File]::ReadAllBytes($policyFile.FullName)
            if ($policyBytes.Length -gt 4096) {throw 'TFI_ACQ_OUTLOOK_POLICY'}
            $policy=ConvertFrom-Json -InputObject ($utf8.GetString($policyBytes))
            if ($policy -isnot [pscustomobject] -or @($policy.PSObject.Properties).Count -ne 2 -or
                @($policy.PSObject.Properties | Where-Object {$_.Name -cnotin @('Schema','Preference')}).Count -ne 0 -or
                $policy.Schema -cne 'TFI.OutlookClient.Policy/1.0' -or $policy.Preference -cnotin @('Auto','New','Classic')) {throw 'TFI_ACQ_OUTLOOK_POLICY'}
            $preference=$policy.Preference
        }
        Import-Module (Join-Path $root 'adapters/input/TFI.Source.OutlookClient/TFI.Source.OutlookClient.psd1') -ErrorAction Stop
        $inventory=if ($ProbeOutlookEnvironment) {TFI.Source.OutlookClient\Get-TfiOutlookClientInventory}
            else {[pscustomobject]@{Schema='TFI.OutlookClient.Inventory/1.0';New='Unknown';Classic='Unknown';NewRunning=$null;ClassicRunning=$null}}
        $selection=TFI.Source.OutlookClient\Resolve-TfiOutlookClient -Preference $preference -Inventory $inventory
    }
    $result=[Collections.Generic.List[object]]::new()
    foreach ($surface in $surfaces) {
        $matching=@($config.Sources | Where-Object {$_ -is [pscustomobject] -and $_.PSObject.Properties['Surface'] -and $_.Surface -ceq $surface})
        if ($matching.Count -ne 1) {throw 'TFI_ACQ_SURFACE'}
        $source=$matching[0]
        try {
            $route=TFI.Source.Local\Resolve-TfiAcquisitionRoute -Source $source
            $qualification=if ($route.SelectedMode -ceq 'Synthetic') {'LaboratoryOnly'}
                elseif ($route.SelectedMode -ceq 'Graph') {'InstitutionalGateRequired'}
                elseif ($surface -cin @('OutlookEmail','OutlookAgenda')) {'NativeLabPending'}
                else {'NativeInterfaceUnproven'}
            $result.Add([pscustomobject]@{Surface=$surface;SelectedMode=$route.SelectedMode
                ConfigurationState=$route.State;Qualification=$qualification;Authorization='NotEstablished'
                Availability='NotProbed';Coverage='Unknown';CanAcquire=$false;FallbackOnDenied=$false;Error=$null})
        } catch {
            $code=$_.Exception.Message
            if ($code -cnotmatch '\ATFI_LOCAL_[A-Z_]+\z') {$code='TFI_ACQ_SOURCE_INVALID'}
            $result.Add([pscustomobject]@{Surface=$surface;SelectedMode=$null;ConfigurationState='Invalid'
                Qualification='Unknown';Authorization='NotEstablished';Availability='NotProbed'
                Coverage='Unknown';CanAcquire=$false;FallbackOnDenied=$false;Error=$code})
        }
    }
    $report=[pscustomobject]@{Schema='TFI.Acquisition.Inspection/1.0'
        ConfigurationValid=(@($result | Where-Object {$null -ne $_.Error}).Count -eq 0)
        OperationalReady=$false;Sources=$result.ToArray();Error=$null}
    if ($null -ne $selection) {
        $report.Schema='TFI.Acquisition.Inspection/1.1'
        $report | Add-Member -NotePropertyName OutlookClient -NotePropertyValue $selection
        foreach ($row in $report.Sources) {
            if ($row.Surface -cin @('OutlookEmail','OutlookAgenda') -and $row.SelectedMode -ceq 'Local') {
                $row.Qualification=$selection.Qualification
                $row | Add-Member -NotePropertyName SelectedClient -NotePropertyValue $selection.SelectedClient
                $row | Add-Member -NotePropertyName ClientSelectionState -NotePropertyValue $selection.State
            }
        }
    }
    if ($IncludeEvidence) {
        $sha=[Security.Cryptography.SHA256]::Create()
        try {
            $configHash=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()
            $policyHash=[BitConverter]::ToString($sha.ComputeHash($policyBytes)).Replace('-','').ToLowerInvariant()
        } finally {$sha.Dispose()}
        $report.Schema='TFI.Acquisition.Inspection/1.2'
        $report | Add-Member -NotePropertyName InputFingerprint -NotePropertyValue ([pscustomobject]@{ConfigurationSha256=$configHash;OutlookPolicySha256=$policyHash})
        $report | Add-Member -NotePropertyName OutlookInventory -NotePropertyValue $inventory
        $report | Add-Member -NotePropertyName ObservedUtc -NotePropertyValue ([datetime]::UtcNow.ToString('o'))
    }
    $report
} catch {
    $code=$_.Exception.Message
    if ($code -cnotmatch '\ATFI_ACQ_[A-Z_]+\z') {$code='TFI_ACQ_CONFIG_INVALID'}
    [pscustomobject]@{Schema='TFI.Acquisition.Inspection/1.0';ConfigurationValid=$false
        OperationalReady=$false;Sources=@();Error=$code}
}
