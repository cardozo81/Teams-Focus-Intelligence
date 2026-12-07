Set-StrictMode -Version Latest
function Get-TfiOutlookClientInventory {
    [CmdletBinding()]
    param()
    $new='Unknown';$classic='Unknown'
    $newRun=$false;$classicRun=$false;$processKnown=$false
    try {
        $session=[Diagnostics.Process]::GetCurrentProcess().SessionId
        $processes=@(Get-Process -ErrorAction Stop)
        $newRun=@($processes | Where-Object {$_.ProcessName -ieq 'olk' -and $_.SessionId -eq $session}).Count -gt 0
        $classicRun=@($processes | Where-Object {$_.ProcessName -ieq 'OUTLOOK' -and $_.SessionId -eq $session}).Count -gt 0
        $processKnown=$true
    } catch {}
    try {
        $packages=@(Get-AppxPackage -Name Microsoft.OutlookForWindows -ErrorAction Stop)
        $new=if ($packages.Count -gt 0) {'Present'} else {'NotDetected'}
    } catch {}
    # App Paths: metadados de instalação, não consultar perfil/conta ou conteúdo.
    $registrationKnown=$true
    $classicFound=$false
    foreach ($hive in @([Microsoft.Win32.RegistryHive]::CurrentUser,[Microsoft.Win32.RegistryHive]::LocalMachine)) {
        foreach ($view in @([Microsoft.Win32.RegistryView]::Registry64,[Microsoft.Win32.RegistryView]::Registry32)) {
            $root=$key=$null
            try {
                $root=[Microsoft.Win32.RegistryKey]::OpenBaseKey($hive,$view)
                $key=$root.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\OUTLOOK.EXE',$false)
                if ($null -ne $key) {
                    $value=$key.GetValue('', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    if ($value -is [string]) {
                        $candidate=[Environment]::ExpandEnvironmentVariables($value.Trim('"'))
                        # Não seguir caminhos UNC, perfis de dados ou executar o binário.
                        if ($candidate -match '\A[A-Za-z]:\\' -and [IO.Path]::GetFileName($candidate) -ieq 'OUTLOOK.EXE' -and
                            [IO.DriveInfo]::new([IO.Path]::GetPathRoot($candidate)).DriveType -eq [IO.DriveType]::Fixed -and
                            [IO.File]::Exists($candidate)) {$classicFound=$true}
                    }
                }
            } catch {$registrationKnown=$false}
            finally {if ($null -ne $key) {$key.Dispose()};if ($null -ne $root) {$root.Dispose()}}
        }
    }
    if ($classicFound) {$classic='Present'} elseif ($registrationKnown) {$classic='NotDetected'}
    if ($newRun) {$new='Present'};if ($classicRun) {$classic='Present'}
    [pscustomobject]@{Schema='TFI.OutlookClient.Inventory/1.0';New=$new;Classic=$classic
        NewRunning=if ($processKnown) {$newRun} else {$null}
        ClassicRunning=if ($processKnown) {$classicRun} else {$null}}
}
function Resolve-TfiOutlookClient {
    [CmdletBinding()]
    param([ValidateSet('Auto','New','Classic')][string]$Preference='Auto',[Parameter(Mandatory)]$Inventory)
    $ErrorActionPreference='Stop'
    if ($Inventory.Schema -cne 'TFI.OutlookClient.Inventory/1.0' -or
        $Inventory.New -cnotin @('Present','NotDetected','Unknown') -or
        $Inventory.Classic -cnotin @('Present','NotDetected','Unknown')) {throw 'TFI_OUTLOOK_INVENTORY'}
    foreach ($pair in @('New','Classic')) {
        $running=$Inventory.PSObject.Properties[($pair+'Running')].Value
        if ($null -ne $running -and $running -isnot [bool]) {throw 'TFI_OUTLOOK_INVENTORY'}
        if ($running -eq $true -and $Inventory.PSObject.Properties[$pair].Value -cne 'Present') {throw 'TFI_OUTLOOK_INVENTORY'}
    }
    $selected=$null
    if ($Preference -ieq 'Auto') {
        if ($Inventory.New -ceq 'Present') {$selected='New'}
        elseif ($Inventory.New -ceq 'NotDetected' -and $Inventory.Classic -ceq 'Present') {$selected='Classic'}
    } elseif ($Preference -ieq 'New') {$selected='New'} else {$selected='Classic'}
    $status=if ($null -eq $selected) {
        if ($Inventory.New -ceq 'Unknown' -or $Inventory.Classic -ceq 'Unknown') {'InventoryIncomplete'}
        else {'NoClientDetected'}
    } else {
        $presence=$Inventory.PSObject.Properties[$selected].Value
        if ($presence -ceq 'Present') {'Selected'}
        elseif ($presence -ceq 'Unknown') {'InventoryIncomplete'}
        else {'SelectedClientNotDetected'}
    }
    $qualification=if ($selected -ceq 'New') {'NativeInterfaceUnproven'}
        elseif ($selected -ceq 'Classic') {'NativeLabPending'} else {'Unknown'}
    [pscustomobject]@{Schema='TFI.OutlookClient.Selection/1.0';Preference=$Preference;SelectedClient=$selected;State=$status
        Qualification=$qualification;Authorization='NotEstablished';Coverage='Unknown';CanAcquire=$false;FallbackOnFailure=$false
        SharedOutlookSelection=$true}
}
Export-ModuleMember -Function Get-TfiOutlookClientInventory,Resolve-TfiOutlookClient
