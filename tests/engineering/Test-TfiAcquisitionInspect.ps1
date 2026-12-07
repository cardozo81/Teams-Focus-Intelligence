#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$inspector=Join-Path $root 'src/operational/Inspect-TfiAcquisition.ps1'
$example=Join-Path $root 'config/acquisition.example.json'
$tokens=$null;$errors=$null
$null=[Management.Automation.Language.Parser]::ParseFile($inspector,[ref]$tokens,[ref]$errors)
if (@($errors).Count) {throw 'TFI_ACQ_GATE_PARSER'}
function Assert-Inspect([bool]$Condition,[string]$Name) {
    if (-not $Condition) {throw "TFI_ACQ_GATE_FAIL $Name"}
    Write-Host "TFI_ACQ_CHECK $Name"
}
$first=& $inspector -ConfigurationPath $example
Assert-Inspect ($first.ConfigurationValid -and -not $first.OperationalReady -and $first.Sources.Count -eq 4) 'four routes'
Assert-Inspect (@($first.Sources | Where-Object {$_.SelectedMode -cne 'Local' -or $_.ConfigurationState -cne 'Disabled' -or $_.CanAcquire -or $_.Coverage -cne 'Unknown' -or $_.Availability -cne 'NotProbed'}).Count -eq 0) 'disabled local defaults'
$dir=Join-Path ([IO.Path]::GetTempPath()) ('tfi-acq-inspect-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($dir)
$file=Join-Path $dir 'config.json'
$config=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($example))
$config.Sources[0].Enabled=$true
$config.Sources[0].TenantId='11111111-1111-4111-8111-111111111111'
$config.Sources[1].Enabled=$true
$config.Sources[1].LocalDirectory='C:\fictional-marker'
$config.Sources[1].LocalFormat='NativePending'
$config.Sources[2].Enabled=$true
$config.Sources[2].Mode='Synthetic'
$config.Sources[3].Enabled=$true
$config.Sources[3].TenantId='11111111-1111-4111-8111-111111111111'
$config.Sources[3].ClientId='22222222-2222-4222-8222-222222222222'
$utf8=[Text.UTF8Encoding]::new($false,$true)
[IO.File]::WriteAllText($file,(ConvertTo-Json -InputObject $config -Depth 8),$utf8)
$second=& $inspector -ConfigurationPath $file
Assert-Inspect (-not $second.ConfigurationValid -and $second.Sources.Count -eq 4 -and $second.Sources[0].ConfigurationState -ceq 'Invalid') 'isolated invalid source'
Assert-Inspect ($second.Sources[1].Qualification -ceq 'NativeLabPending' -and $second.Sources[1].ConfigurationState -ceq 'NativeDecoderUnqualified') 'native pending'
Assert-Inspect ($second.Sources[2].Qualification -ceq 'LaboratoryOnly' -and -not $second.Sources[2].CanAcquire) 'synthetic distinct'
Assert-Inspect ($second.Sources[3].SelectedMode -ceq 'Graph' -and -not $second.Sources[3].FallbackOnDenied -and -not $second.Sources[3].CanAcquire) 'graph gate'
$json=ConvertTo-Json -InputObject $second -Depth 8
Assert-Inspect ($json -notmatch 'fictional-marker|11111111-1111|22222222-2222|local-[1-4]') 'redaction'
$config.Sources[1].Surface=$config.Sources[0].Surface
[IO.File]::WriteAllText($file,(ConvertTo-Json -InputObject $config -Depth 8),$utf8)
$third=& $inspector -ConfigurationPath $file
Assert-Inspect (-not $third.ConfigurationValid -and $third.Sources.Count -eq 0 -and $third.Error -ceq 'TFI_ACQ_SURFACE') 'duplicate surface'
Write-Host 'TFI_ACQ_INSPECT_GATE_OK'
