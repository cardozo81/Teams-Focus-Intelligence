#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
      [string]$LabPstPath='',[switch]$AuthorizedFictionalLab,[switch]$ReadLabBody)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$checks=0
function Assert-Alt02([bool]$Pass,[string]$Name) {
    if (-not $Pass) {throw "TFI_ALT02_FAIL $Name"}
    $script:checks++
    Write-Host "TFI_ALT02_CHECK $Name"
}
function Assert-Identity {
    if ((git rev-parse HEAD) -cne $ExpectedSha -or $LASTEXITCODE -ne 0 -or
        (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or $LASTEXITCODE -ne 0 -or
        @(git status --porcelain -uall).Count -ne 0 -or $LASTEXITCODE -ne 0) {throw 'TFI_ALT02_IDENTITY'}
}
function New-LabSnapshot([object[]]$Rows,[string]$Binding=('a'*64),[string]$State='Available') {
    [pscustomobject]@{Schema='TFI.OutlookClassicLab.Snapshot/1.0';SourceMode='LocalLab';Surface='OutlookEmail'
        Binding=$Binding;State=$State;Coverage='Unknown';Error=$null;Records=$Rows}
}
Push-Location $root
try {
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        [Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA -or
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_ALT02_ENV'}
    Assert-Identity
    Write-Host "TFI_ALT02_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion)"
    $module='src/adapters/input/TFI.Source.OutlookClassicLab/TFI.Source.OutlookClassicLab'
    foreach ($rel in @("$module.psm1","$module.psd1",'tests/engineering/Test-TfiOutlookClassicLab.ps1')) {
        $file=Join-Path $root $rel
        $bytes=[IO.File]::ReadAllBytes($file)
        $null=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
        Assert-Alt02 ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) "BOM $rel"
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
        Assert-Alt02 (@($errors).Count -eq 0) "parser $rel"
    }
    Import-Module (Join-Path $root "$module.psd1") -ErrorAction Stop
    $a=[pscustomobject]@{Id=('1'*64);Fingerprint=('2'*64)}
    $b=[pscustomobject]@{Id=('3'*64);Fingerprint=('4'*64)}
    $c=[pscustomobject]@{Id=('1'*64);Fingerprint=('5'*64)}
    $initial=New-LabSnapshot @($a)
    $same=Compare-TfiOutlookClassicLabSnapshot $initial $initial
    Assert-Alt02 ($same.State -ceq 'Compared' -and $same.Changes.Count -eq 0) 'idempotent comparison'
    $changed=Compare-TfiOutlookClassicLabSnapshot $initial (New-LabSnapshot @($c,$b))
    Assert-Alt02 ($changed.State -ceq 'Compared' -and $changed.Changes.Count -eq 2 -and
        @($changed.Changes | Where-Object Kind -ceq 'ObservedNew').Count -eq 1 -and
        @($changed.Changes | Where-Object Kind -ceq 'ObservedChanged').Count -eq 1) 'new and changed'
    $missing=Compare-TfiOutlookClassicLabSnapshot $initial (New-LabSnapshot @() -State Idle)
    Assert-Alt02 ($missing.State -ceq 'Compared' -and $missing.Changes.Count -eq 1 -and $missing.Changes[0].Kind -ceq 'NotObserved') 'absence not deletion'
    $bad=Compare-TfiOutlookClassicLabSnapshot $initial (New-LabSnapshot @($a) -Binding ('b'*64))
    Assert-Alt02 ($bad.State -ceq 'Unavailable' -and $bad.Changes.Count -eq 0) 'binding isolation'
    $bad=Compare-TfiOutlookClassicLabSnapshot $initial (New-LabSnapshot @($a,$a))
    Assert-Alt02 ($bad.State -ceq 'Unavailable' -and $bad.Changes.Count -eq 0) 'duplicate rejected'
    $bad=Compare-TfiOutlookClassicLabSnapshot $initial (New-LabSnapshot @() -State Unavailable)
    Assert-Alt02 ($bad.State -ceq 'Unavailable' -and $bad.Changes.Count -eq 0) 'failure no delta'
    $bad=Get-TfiOutlookClassicLabSnapshot -LabPstPath 'invalid' -Surface OutlookEmail
    Assert-Alt02 ($bad.Error -ceq 'TFI_OOM_AUTHORIZATION' -and $bad.Records.Count -eq 0) 'authorization before COM'
    $bad=Get-TfiOutlookClassicLabSnapshot -LabPstPath 'invalid' -Surface OutlookAgenda -AuthorizedFictionalLab
    Assert-Alt02 ($bad.Error -ceq 'TFI_OOM_SCOPE' -and $bad.Records.Count -eq 0) 'path before COM'
    if ($ReadLabBody -and -not $LabPstPath.Length) {throw 'TFI_ALT02_AUTHORIZATION'}
    if ($LabPstPath.Length) {
        if (-not $AuthorizedFictionalLab) {throw 'TFI_ALT02_AUTHORIZATION'}
        foreach ($surface in @('OutlookEmail','OutlookAgenda')) {
            $folder=if ($surface -ceq 'OutlookEmail') {'TFI-LAB-MAIL'} else {'TFI-LAB-CALENDAR'}
            Write-Host "Selecione manualmente a pasta $folder no Outlook clássico de laboratório."
            if ((Read-Host 'Confirme LAB ou digite outra coisa para interromper') -cne 'LAB') {throw 'TFI_ALT02_STOP'}
            $readBody=($ReadLabBody -and $surface -ceq 'OutlookEmail')
            $one=Get-TfiOutlookClassicLabSnapshot -LabPstPath $LabPstPath -Surface $surface -AuthorizedFictionalLab -ReadLabBody:$readBody
            if ($one.State -cne 'Available') {throw "TFI_ALT02_NATIVE $surface $($one.Error)"}
            Assert-Alt02 ($one.Records.Count -ge 1 -and $one.Coverage -ceq 'Unknown') "native $surface"
            if ($readBody) {
                Assert-Alt02 (@($one.Records | Where-Object {$null -ne $_.Data.Body -and $_.Data.Body.Contains('TFI-LAB-BODY')}).Count -ge 1) 'native fictional body marker'
            }
            if ($surface -ceq 'OutlookAgenda') {
                Assert-Alt02 (@($one.Records | Where-Object {$_.Data.DurationMinutes -gt 0 -and $_.Data.StartUtc -lt $_.Data.EndUtc}).Count -ge 1) 'native calendar positive interval'
            }
            $two=Get-TfiOutlookClassicLabSnapshot -LabPstPath $LabPstPath -Surface $surface -AuthorizedFictionalLab -ReadLabBody:$readBody
            $diff=Compare-TfiOutlookClassicLabSnapshot $one $two
            Assert-Alt02 ($diff.State -ceq 'Compared' -and $diff.Changes.Count -eq 0) "stable native $surface"
            Write-Host "TFI_ALT02_NATIVE surface=$surface count=$($two.Records.Count) elapsedMs=$($two.ElapsedMs) coverage=Unknown body=$readBody"
            # Nenhum assunto, corpo, caminho, ID ou hash de registro em stdout.
        }
    } else {Write-Host 'TFI_ALT02_NATIVE_NOT_RUN'}
    Assert-Identity
    Write-Host "TFI_ALT02_GATE_OK checks=$checks"
} finally {Pop-Location}
