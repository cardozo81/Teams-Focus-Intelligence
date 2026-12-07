#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$mod=Join-Path $root 'src/adapters/input/TFI.Source.OutlookClient/TFI.Source.OutlookClient.psd1'
Import-Module $mod -ErrorAction Stop
$checks=0
function Assert-Client([bool]$ok,[string]$name) {
    if (-not $ok) {throw "TFI_OUTLOOK_CLIENT_FAIL $name"}
    $script:checks++
}
foreach ($n in @('Present','NotDetected','Unknown')) {
    foreach ($c in @('Present','NotDetected','Unknown')) {
        foreach ($p in @('Auto','New','Classic')) {
            $i=[pscustomobject]@{Schema='TFI.OutlookClient.Inventory/1.0';New=$n;Classic=$c;NewRunning=$null;ClassicRunning=$null}
            $r=Resolve-TfiOutlookClient -Preference $p -Inventory $i
            $expected=if ($p -cne 'Auto') {$p} elseif ($n -ceq 'Present') {'New'}
                elseif ($n -ceq 'NotDetected' -and $c -ceq 'Present') {'Classic'} else {$null}
            Assert-Client ($r.SelectedClient -ceq $expected -and -not $r.CanAcquire -and -not $r.FallbackOnFailure -and $r.Coverage -ceq 'Unknown') "$n/$c/$p"
            if ($null -ne $expected) {
                $presence=$i.PSObject.Properties[$expected].Value
                $state=if ($presence -ceq 'Present') {'Selected'} elseif ($presence -ceq 'Unknown') {'InventoryIncomplete'} else {'SelectedClientNotDetected'}
                Assert-Client ($r.State -ceq $state) "state $n/$c/$p"
            }
        }
    }
}
$i=[pscustomobject]@{Schema='TFI.OutlookClient.Inventory/1.0';New='Present';Classic='Present';NewRunning=$false;ClassicRunning=$true}
Assert-Client ((Resolve-TfiOutlookClient -Inventory $i).SelectedClient -ceq 'New') 'classic running does not override new preference'
$inspect=Join-Path $root 'src/operational/Inspect-TfiAcquisition.ps1'
$config=Join-Path $root 'config/acquisition.example.json'
$policy=Join-Path $root 'config/outlook-client.example.json'
$old=& $inspect -ConfigurationPath $config
Assert-Client ($old.Schema -ceq 'TFI.Acquisition.Inspection/1.0' -and $old.ConfigurationValid) 'old output retained'
$new=& $inspect -ConfigurationPath $config -OutlookPolicyPath $policy
Assert-Client ($new.Schema -ceq 'TFI.Acquisition.Inspection/1.1' -and $new.ConfigurationValid -and $new.OutlookClient.State -ceq 'InventoryIncomplete' -and -not $new.OperationalReady) 'explicit policy no probe'
Assert-Client (@($new.Sources | Where-Object {$_.Surface -cin @('OutlookEmail','OutlookAgenda') -and $_.ClientSelectionState -ceq 'InventoryIncomplete'}).Count -eq 2) 'shared selection'
Write-Host "TFI_OUTLOOK_CLIENT_GATE_OK checks=$checks"
