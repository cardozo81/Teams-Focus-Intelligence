#requires -Version 5.1
[CmdletBinding()]
param([ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$Lab,
      [ValidatePattern('\A[a-f0-9]{32}\z')][string]$DatabaseId,
      [ValidatePattern('\A[A-Fa-f0-9]{64}\z')][string]$ReportHash,
      [string]$Chrome=(Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'),
      [switch]$RecoveryChild,[string]$EvidenceDir,[switch]$NativeOnly)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_7C_ENV'}
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
. (Join-Path $root 'src/MultichannelReporting.ps1')
. (Join-Path $root 'src/DemandIntelligence.ps1')
$cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
$cfg.Outlook.Enabled=$true;$cfg.Calendar.Enabled=$true;$cfg.Ai.Enabled=$false
$cfg.BatchSize=7;$cfg.MaxBacklog=14;$cfg.PollMilliseconds=50;$cfg.Workers=1
$settings=ConvertTo-TfiMultichannelSettings $cfg
$profileSource=Read-TfiSyntheticFixture 'config/demand.synthetic.v1.json'
$profile=ConvertTo-TfiDemandProfile $profileSource
$fixture=ConvertTo-TfiDemandEvidence (Read-TfiSyntheticFixture 'synthetic-data/demand/evidence.v1.json')
$script:count7c=0
function Assert-7C($Value,[string]$Label) {
    if (-not $Value) {throw "TFI_7C_FAIL $Label"}
    $script:count7c++
    Write-Host "TFI_7C_CHECK $Label"
}
function Write-7CJson($Value,[string]$File) {
    $data=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $Value -Depth 14 -Compress))
    $stream=[IO.File]::Open($File,'CreateNew','Write','None')
    try {$stream.Write($data,0,$data.Length);$stream.Flush($true)} finally {$stream.Dispose()}
}
function Open-7CRead([string]$Name,[string]$Id) {
    $open=@{Name=$Name;ReadOnly=$true;Multichannel=$true;OutlookSemantic=$true;Calendar=$true;Ai=$true}
    if ($Id) {$open.ExpectedDatabaseId=$Id}
    Open-TfiPersistence @open
}
function Get-7CSnapshotHash($Snapshot) {
    $fields=@('Channel','Scope','Item','Revision','Fingerprint','Kind','AtUtc','Role','Priority','Context','TextStatus',
        'Deadline','Precision','Parent','ParentRevision','ResponseSeconds','Conflict','Partition','GroupKey')
    $canonical=@(foreach ($r in $Snapshot.Rows) {
        [pscustomobject]([ordered]@{Key=(Get-TfiDemandKey $r);Values=@(foreach ($f in $fields) {$r[$f]})})
    })
    $boundaries=@(foreach ($state in $Snapshot.Coverage) {
        [pscustomobject][ordered]@{Channel=$state.Channel;Availability=$state.Availability;Coverage=$state.Coverage
            Frontier=$state.Frontier;Observations=$state.Observations}
    })
    Get-TfiOutlookHash (ConvertTo-Json -InputObject ([ordered]@{Rows=$canonical;Coverage=$boundaries}) -Depth 6 -Compress)
}
if ($RecoveryChild) {
    if (-not ($Lab -and $DatabaseId -and $EvidenceDir) -or $ReportHash -or $NativeOnly) {throw 'TFI_7C_CHILD_OPTIONS'}
    $dir=Get-Item -LiteralPath $EvidenceDir
    $temp=(Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
    if (-not $dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $dir.Name -cnotmatch '\Atfi-wave07c-[a-f0-9]{32}\z' -or $dir.Parent.FullName.TrimEnd('\') -ine $temp) {throw 'TFI_7C_CHILD_PATH'}
    $store=Open-7CRead $Lab $DatabaseId
    try {
        $digest=Get-7CSnapshotHash (Read-TfiDemandSnapshot $store $settings)
        $tmp=Join-Path $dir.FullName 'recovery-pending.json'
        Write-7CJson ([pscustomobject]@{Pid=$PID;DatabaseId=$DatabaseId;Digest=$digest}) $tmp
        [IO.File]::Move($tmp,(Join-Path $dir.FullName 'recovery-ready.json'))
        Start-Sleep -Seconds 120
        throw 'TFI_7C_CHILD_NOT_INTERRUPTED'
    } finally {Close-TfiPersistence $store}
}
if (($Lab -or $DatabaseId -or $ReportHash) -and -not ($Lab -and $DatabaseId -and $ReportHash)) {throw 'TFI_7C_REUSE_OPTIONS'}
Push-Location $root
try {
    if ((git branch --show-current) -cne 'main' -or @(git status --porcelain -uall).Count) {throw 'TFI_7C_CHECKOUT'}
    $sha=git rev-parse HEAD;$tree=git rev-parse 'HEAD^{tree}'
    $base='02d91d80852435db35748115f9bf05097f87b6de'
    git merge-base --is-ancestor $base HEAD
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7C_BASE'}
    $delta=@(git diff --name-only $base HEAD)
    if (-not $delta.Count -or @($delta | Where-Object {$_ -match '^src/modules/TFI.Persistence/|^tests/engineering/Test-TfiWave07[AB]|^src/operational/'}).Count) {throw 'TFI_7C_DELTA'}
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    foreach ($file in $delta) {
        $filePath=Join-Path $root $file
        $bytes=[IO.File]::ReadAllBytes($filePath);$null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and ($bytes[0..2] -join ',') -ceq '239,187,191'
        if ($bom -ne ($file -match '\.ps(m)?1$')) {throw "TFI_7C_ENCODING $file"}
        if ($file -match '\.ps(m)?1$') {
            $tokens=$null;$errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($filePath,[ref]$tokens,[ref]$errors)
            if ($errors.Count) {$errors | Out-Host;throw "TFI_7C_PARSER $file"}
        } elseif ($file -clike '*.js') {
            & node --check $filePath
            if ($LASTEXITCODE) {throw "TFI_7C_JS $file"}
        }
    }
    Write-Host "TFI_7C_ENV SHA=$sha TREE=$tree PS=$($PSVersionTable.PSVersion) x64"
    $evidence=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07c-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($evidence)
    Write-Host "TFI_7C_EVIDENCE $evidence"
    . (Join-Path $PSScriptRoot 'Test-TfiWave07CDemand.ps1')
    Invoke-7CDemandContrasts $profile
    $bench=Measure-7CDemandNative $profile
    Write-7CJson $bench (Join-Path $evidence 'benchmark.json')
    Write-Host ('TFI_7C_BENCH '+(ConvertTo-Json -InputObject $bench -Depth 5 -Compress))

    if (-not $Lab) {
        $Lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
        Write-Host "TFI_7C_LAB $Lab"
        $run=& (Join-Path $root 'src/Start-TfiMultichannelMonitor.ps1') -Name $Lab -Configuration $cfg -MaxPolls 180 -DemandProfile $profileSource
        Assert-7C ($run.TeamsComplete -and $run.OutlookComplete -and $run.CalendarComplete -and $run.ReportFailures -eq 0) 'entrada normal com três domínios concluídos'
        $ReportHash=(Get-FileHash -LiteralPath $run.ReportPath -Algorithm SHA256).Hash
    }
    $s=Open-7CRead $Lab $DatabaseId
    try {
        $DatabaseId=& (Get-Module TFI.Persistence) {param($store) Invoke-TfiSql $store.Connection 'SELECT database_id FROM database_identity' @{} Scalar } $s
        $report=Join-Path $s.Directory 'reports/multichannel.html'
        if ((Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash -ine $ReportHash) {throw 'TFI_7C_REPORT_PIN'}
        $snapshot=Read-TfiDemandSnapshot $s $settings
        $before=Get-7CSnapshotHash $snapshot
        $html=[IO.File]::ReadAllText($report,$utf8)
        $match=[regex]::Match($html,'<script type="application/json" id="demand-projection">([^<]*)</script>')
        Assert-7C $match.Success 'HTML da entrada normal contém a projeção'
        $actual=ConvertFrom-Json -InputObject $match.Groups[1].Value
        $at=[datetimeoffset]::Parse($actual.AsOf,[Globalization.CultureInfo]::InvariantCulture).UtcDateTime
        $calendar=Get-TfiCalendarInsights $s $settings.Calendar
        $mail=Get-TfiOutlookInsights ([pscustomobject]@{Store=$s;Instance=$settings.Outlook.InstanceId;Variant='2.0'})
        $fresh=New-TfiDemandProjection $snapshot $profile $fixture $calendar $mail $at
        $expected=[regex]::Match((ConvertTo-TfiDemandSection $fresh),'<script type="application/json" id="demand-projection">([^<]*)</script>')
        Assert-7C ($expected.Success -and $match.Groups[1].Value -ceq $expected.Groups[1].Value) 'HTML reconciliado byte a byte com o snapshot e perfil'
        $roots=@($fresh.Entities | Where-Object {$_.Channels.Count -eq 2 -and $_.Response -and $_.Recurring -and $_.LinkedOccurrences -eq 1})
        Assert-7C ($fresh.Entities.Count -eq 8 -and $roots.Count -eq 1 -and -not $roots[0].Completion) 'identidade multicanal, resposta e agenda preservam unidades próprias'
        Assert-7C (@($fresh.Topics | Where-Object {$_.Channel -ceq 'TeamsMessage' -and $_.Topic -ceq 'Ambiguous'}).Count -eq 1 -and
            @($fresh.Topics | Where-Object {$_.Channel -ceq 'OutlookEmail' -and $_.Topic -ceq 'Reports'}).Count -gt 0) 'temas de ambos os canais e abstenção Teams'
        Assert-7C (@($fresh.Relations | Where-Object State -CEQ 'Multiple').Count -eq 1 -and
            @($fresh.Relations | Where-Object State -CEQ 'Contradictory').Count -eq 1) 'múltiplas relações e contradição no relatório'
        Assert-7C ($before -ceq (Get-7CSnapshotHash (Read-TfiDemandSnapshot $s $settings))) 'projeção não altera as fronteiras'
        Write-7CJson ([pscustomobject]@{Sha=$sha;Tree=$tree;Projection=$fresh;Snapshot=$before;ReportSha256=$ReportHash}) (Join-Path $evidence 'evidence.json')
    } finally {Close-TfiPersistence $s}
    Write-Host "TFI_7C_REPORT $report DATABASE=$DatabaseId SHA256=$ReportHash"
    $psi=[Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=Join-Path $PSHOME 'powershell.exe'
    $psi.Arguments='-NoProfile -NonInteractive -File "'+$PSCommandPath+'" -RecoveryChild -Lab '+$Lab+' -DatabaseId '+$DatabaseId+' -EvidenceDir "'+$evidence+'"'
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=$root
    $child=[Diagnostics.Process]::Start($psi)
    if ($null -eq $child) {throw 'TFI_7C_CHILD_START'}
    try {
        $marker=Join-Path $evidence 'recovery-ready.json'
        $watch=[Diagnostics.Stopwatch]::StartNew()
        while (-not [IO.File]::Exists($marker) -and -not $child.HasExited -and $watch.Elapsed.TotalSeconds -lt 60) {Start-Sleep -Milliseconds 100}
        if ($child.HasExited -or -not [IO.File]::Exists($marker)) {throw 'TFI_7C_CHILD_READY'}
        $r=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($marker,$utf8))
        Assert-7C ($r.Pid -eq $child.Id -and $r.DatabaseId -ceq $DatabaseId -and $r.Digest -ceq $before) 'filho próprio leu o mesmo snapshot sob lease'
        $child.Kill()
        Assert-7C ($child.WaitForExit(10000) -and $child.ExitCode -ne 0) 'filho próprio interrompido'
    } finally {
        try {if (-not $child.HasExited) {$child.Kill();$null=$child.WaitForExit(10000)}} finally {$child.Dispose()}
    }
    $s=Open-7CRead $Lab $DatabaseId
    try {
        & (Get-Module TFI.Persistence) {param($store) Assert-TfiIntegrity $store.Connection} $s
        Assert-7C ((Get-7CSnapshotHash (Read-TfiDemandSnapshot $s $settings)) -ceq $before) 'lease, integridade, fronteiras e ausência de duplicação após interrupção da leitura'
    } finally {Close-TfiPersistence $s}
    Write-Host "TFI_7C_RECOVERY_OK SHA256=$before"
    Write-Host "TFI_7C_NATIVE_OK checks=$script:count7c"
    if (-not $NativeOnly) {
        $copy=Join-Path $evidence 'multichannel-7c.html'
        [IO.File]::Copy($report,$copy,$false)
        if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ine $ReportHash) {throw 'TFI_7C_COPY'}
        & node (Join-Path $PSScriptRoot 'Test-TfiWave07CChrome.js') $copy $Chrome $evidence
        if ($LASTEXITCODE) {throw 'TFI_7C_BROWSER'}
        if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ine $ReportHash) {throw 'TFI_7C_COPY_PRESERVATION'}
    }
    if ((Get-FileHash -LiteralPath $report -Algorithm SHA256).Hash -ine $ReportHash -or
        (git rev-parse HEAD) -cne $sha -or @(git status --porcelain -uall).Count) {throw 'TFI_7C_PRESERVATION'}
    if (-not $NativeOnly) {Write-Host "TFI_7C_GATE_OK SHA=$sha TREE=$tree"}
} finally {Pop-Location}
