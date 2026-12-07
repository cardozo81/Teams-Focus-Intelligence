#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$utf8=[Text.UTF8Encoding]::new($false,$true)
$checks=0
function Assert-Alt([bool]$Pass,[string]$Name) {
    if (-not $Pass) {throw "TFI_ALT_FAIL $Name"}
    $script:checks++
    Write-Host "TFI_ALT_CHECK $Name"
}
function Assert-AltIdentity {
    if ((git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or
        @(git status --porcelain -uall).Count) {throw 'TFI_ALT_IDENTITY'}
}
function New-AltLab {
    $path=Join-Path ([IO.Path]::GetTempPath()) ('tfi-local-alt-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($path)
    $path
}
function Write-AltFeed([string]$Directory,[string]$Surface,[string]$Instance,[object[]]$Events) {
    $lines=[Collections.Generic.List[string]]::new()
    $lines.Add((ConvertTo-Json -Compress -InputObject ([ordered]@{Schema='TFI.LocalFeed/1.0';Mode='SyntheticLab';Surface=$Surface;InstanceId=$Instance})))
    for ($i=0;$i -lt $Events.Count;$i++) {
        $lines.Add((ConvertTo-Json -Depth 20 -Compress -InputObject ([ordered]@{Sequence=$i+1;Payload=$Events[$i]})))
    }
    [IO.File]::WriteAllText((Join-Path $Directory 'tfi-feed.jsonl'),(($lines.ToArray() -join "`n")+"`n"),$utf8)
}
function Get-AltJson($Value) {ConvertTo-Json -InputObject $Value -Depth 20 -Compress}
Push-Location $root
try {
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
        $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'TFI_ALT_ENV'}
    Assert-AltIdentity
    $base='a2b6e80eae842645ae0cc12a7b4b337228f7558c'
    $allow=@('src/adapters/input/TFI.Source.Local/TFI.Source.Local.psm1','src/adapters/input/TFI.Source.Local/TFI.Source.Local.psd1',
        'config/acquisition.example.json','docs/engineering/TFI-REAL-ALT-001.md','tests/engineering/Test-TfiLocalAcquisition.ps1')
    $delta=@(git diff --name-only $base HEAD)
    Assert-Alt ($LASTEXITCODE -eq 0 -and (git rev-parse 'HEAD^') -ceq $base -and $delta.Count -eq $allow.Count -and @($delta|Where-Object {$_ -cnotin $allow}).Count -eq 0) 'isolated delta'
    foreach ($rel in $delta) {
        $path=Join-Path $root $rel;$bytes=[IO.File]::ReadAllBytes($path);$null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
        Assert-Alt ($bom -eq ($rel -match '\.ps[md]?1$')) "encoding $rel"
        if ($bom) {
            $tokens=$null;$errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
            Assert-Alt (@($errors).Count -eq 0) "parser $rel"
        }
    }
    Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Local/TFI.Source.Local.psd1') -ErrorAction Stop
    $config=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root 'config/acquisition.example.json'),$utf8))
    Assert-Alt ($config.Schema -ceq 'TFI.Acquisition.Config/1.0' -and $config.Sources.Count -eq 4) 'four routes'
    foreach ($source in $config.Sources) {
        $route=Resolve-TfiAcquisitionRoute $source
        Assert-Alt ($route.SelectedMode -ceq 'Local' -and $route.State -ceq 'Disabled' -and -not $route.CanAcquire -and -not $route.FallbackOnDenied) "local default disabled $($source.Surface)"
        $source.Enabled=$true
        Assert-Alt ((Resolve-TfiAcquisitionRoute $source).State -ceq 'NeedsConfiguration') 'local requires configuration'
        $source.LocalDirectory='C:\fictional-approved';$source.LocalFormat='NativePending'
        Assert-Alt ((Resolve-TfiAcquisitionRoute $source).State -ceq 'NativeDecoderUnqualified') 'native unsupported'
        $source.LocalFormat='ApprovedFeed'
        Assert-Alt ((Resolve-TfiAcquisitionRoute $source).State -ceq 'LocalApprovalRequired') 'local approval separate'
        $source.TenantId='11111111-1111-4111-8111-111111111111'
        $rejected=$false
        try {$null=Resolve-TfiAcquisitionRoute $source} catch {if ($_.Exception.Message -ceq 'TFI_LOCAL_GRAPH_CONFIG') {$rejected=$true} else {throw}}
        Assert-Alt $rejected 'partial tenant rejected'
        $source.ClientId='22222222-2222-4222-8222-222222222222'
        $route=Resolve-TfiAcquisitionRoute $source
        Assert-Alt ($route.SelectedMode -ceq 'Graph' -and $route.State -ceq 'GraphApprovalRequired' -and -not $route.FallbackOnDenied) 'graph no silent fallback'
        $source.Mode='Local'
        Assert-Alt ((Resolve-TfiAcquisitionRoute $source).SelectedMode -ceq 'Local') 'explicit local override'
    }
    $source=$config.Sources[0]
    $dir=New-AltLab
    Write-Host "TFI_ALT_EVIDENCE $dir"
    $one=[pscustomobject]@{Id='ficticio-1';Revision=1;Kind='Created'}
    $two=[pscustomobject]@{Id='ficticio-1';Revision=2;Kind='Edited'}
    $three=[pscustomobject]@{Id='ficticio-1';Revision=3;Kind='Deleted'}
    $p=@{Directory=$dir;Surface='TeamsMessages';InstanceId='local-lab';BatchSize=1;SyntheticLab=$true}
    Write-AltFeed $dir 'TeamsMessages' 'local-lab' @($one,$two)
    $a=Get-TfiLocalLabBatch @p
    Assert-Alt ($a.State -ceq 'Available' -and $a.Records.Count -eq 1 -and $a.Records[0].Revision -eq 1) 'initial record'
    $retry=Get-TfiLocalLabBatch @p
    Assert-Alt ($retry.NextCursor -ceq $a.NextCursor -and (Get-AltJson $retry.Records) -ceq (Get-AltJson $a.Records)) 'retry unconfirmed'
    $b=Get-TfiLocalLabBatch @p -Cursor $a.NextCursor
    Assert-Alt ($b.Records.Count -eq 1 -and $b.Records[0].Kind -ceq 'Edited') 'explicit revision'
    $idle=Get-TfiLocalLabBatch @p -Cursor $b.NextCursor
    Assert-Alt ($idle.State -ceq 'Idle' -and $idle.Records.Count -eq 0 -and $idle.NextCursor -ceq $b.NextCursor -and $idle.Coverage -ceq 'Unknown') 'idle is not complete'
    Write-AltFeed $dir 'TeamsMessages' 'local-lab' @($one,$two,$three)
    $c=Get-TfiLocalLabBatch @p -Cursor $b.NextCursor
    Assert-Alt ($c.Records.Count -eq 1 -and $c.Records[0].Kind -ceq 'Deleted') 'append tombstone'
    Write-AltFeed $dir 'TeamsMessages' 'local-lab' @($one)
    $bad=Get-TfiLocalLabBatch @p -Cursor $c.NextCursor
    Assert-Alt ($bad.State -ceq 'Unavailable' -and $bad.NextCursor -ceq $c.NextCursor -and $bad.Records.Count -eq 0) 'truncation no advance'
    Write-AltFeed $dir 'TeamsMessages' 'local-lab' @($two,$one,$three)
    $bad=Get-TfiLocalLabBatch @p -Cursor $a.NextCursor
    Assert-Alt ($bad.State -ceq 'Unavailable' -and $bad.NextCursor -ceq $a.NextCursor) 'rewritten prefix no advance'
    Write-AltFeed $dir 'TeamsMessages' 'local-lab' @($one,$two,$three)
    $file=Join-Path $dir 'tfi-feed.jsonl'
    $raw=[IO.File]::ReadAllText($file,$utf8)
    [IO.File]::WriteAllText($file,$raw.Substring(0,$raw.Length-1),$utf8)
    $bad=Get-TfiLocalLabBatch @p -Cursor $a.NextCursor
    Assert-Alt ($bad.State -ceq 'Unavailable' -and $bad.NextCursor -ceq $a.NextCursor) 'partial write no advance'
    [IO.File]::WriteAllText($file,$raw,$utf8)
    $handle=[IO.File]::Open($file,'Open','ReadWrite','None')
    try {$bad=Get-TfiLocalLabBatch @p -Cursor $a.NextCursor}
    finally {$handle.Dispose()}
    Assert-Alt ($bad.State -ceq 'Unavailable' -and $bad.NextCursor -ceq $a.NextCursor) 'locked no advance'
    $bad=Get-TfiLocalLabBatch -Directory $dir -Surface OutlookEmail -InstanceId local-lab -SyntheticLab
    Assert-Alt ($bad.State -ceq 'Unavailable' -and $bad.Records.Count -eq 0) 'surface isolation'
    $bad=Get-TfiLocalLabBatch -Directory $dir -Surface TeamsMessages -InstanceId local-lab
    Assert-Alt ($bad.State -ceq 'Unavailable' -and $bad.Error -ceq 'TFI_LOCAL_SCOPE') 'explicit lab only'
    # Exercitar fronteira real de Collection, mas exclusivamente com eventos do simulador.
    Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
    Import-Module (Join-Path $root 'src/modules/TFI.Collection/TFI.Collection.psd1') -ErrorAction Stop
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    $cfg=Read-TfiSyntheticFixture 'config/synthetic.example.json'
    $cfg.InstanceId='alt-lab-teams';$cfg.ScenarioIds=@('SIM-024');$cfg.BurstCount=7;$cfg.Cycles=1
    $reference=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $cfg -BatchSize 7
    Assert-Alt ($null -eq $reference.Error -and $reference.Events.Count -eq 7 -and $reference.IsComplete) 'synthetic fixture'
    $teamDir=New-AltLab
    Write-AltFeed $teamDir 'TeamsMessages' $cfg.InstanceId $reference.Events
    $caps=$reference.Capabilities
    $instance=$cfg.InstanceId
    $reader={
        param($cursor,$size)
        $local=TFI.Source.Local\Get-TfiLocalLabBatch -Directory $teamDir -Surface TeamsMessages -InstanceId $instance -Cursor $cursor -BatchSize $size -SyntheticLab
        if ($local.State -cne 'Available' -or $local.Records.Count -ne 7) {throw 'TFI_ALT_FIXTURE'}
        # Apenas o corpus finito já conhecido; não usar para produção nem ociosidade real.
        [pscustomobject]@{State='Completed';Capabilities=$caps;Events=$local.Records;NextCursor=$local.NextCursor;IsComplete=$true;Error=$null}
    }.GetNewClosure()
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$caps}
    $col=TFI.Collection\Get-TfiCollectionBatch -ApplicationConfiguration (Read-TfiSyntheticFixture 'config/application.example.json') -ChannelProfile (Read-TfiSyntheticFixture 'config/channel-profiles/teams.synthetic.json') -SourcePort $port -ReadBatch $reader -RequestedBatchSize 7
    Assert-Alt ($null -eq $col.Error -and $col.State -ceq 'Completed' -and (Get-AltJson $col.Events) -ceq (Get-AltJson $reference.Events)) 'existing Collection boundary canonical parity'
    $mail=Get-TfiOutlookCorpus
    $mailDir=New-AltLab
    Write-AltFeed $mailDir 'OutlookEmail' 'alt-lab-mail' @($mail.Events[0])
    $m=Get-TfiLocalLabBatch -Directory $mailDir -Surface OutlookEmail -InstanceId alt-lab-mail -SyntheticLab
    Assert-Alt ($m.State -ceq 'Available' -and $m.Records.Count -eq 1) 'outlook local fixture'
    Assert-TfiOutlookEvent $m.Records[0]
    Assert-Alt ((Get-AltJson $m.Records[0]) -ceq (Get-AltJson $mail.Events[0])) 'outlook existing contract parity'
    $calendar=Get-TfiCalendarCorpus 'cal-shared'
    foreach ($surface in @('TeamsAgenda','OutlookAgenda')) {
        $event=@($calendar.Events | Where-Object {$_.Surface -ceq $surface -and $_.Kind -ceq 'Event'} | Select-Object -First 1)
        Assert-Alt ($event.Count -eq 1) "calendar fixture $surface"
        $calDir=New-AltLab
        Write-AltFeed $calDir $surface 'alt-lab-cal' $event
        $result=Get-TfiLocalLabBatch -Directory $calDir -Surface $surface -InstanceId alt-lab-cal -SyntheticLab
        Assert-Alt ($result.State -ceq 'Available' -and $result.Records.Count -eq 1) "calendar local $surface"
        Assert-TfiCalendarEvent $result.Records[0] $calendar.Calendar 'cal-shared'
        Assert-Alt ((Get-AltJson $result.Records[0]) -ceq (Get-AltJson $event[0])) "calendar existing contract $surface"
    }
    Assert-AltIdentity
    Write-Host "TFI_ALT_GATE_OK checks=$checks; SyntheticLab only; native decoders pending"
} finally {Pop-Location}
