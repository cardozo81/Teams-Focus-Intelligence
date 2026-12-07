# Teste seletivo do caminho governado em laboratório novo.
function Read-7DRecoveryState($Lab,$Id,$OwnDeliveries=@()) {
    $store=Open-TfiPersistence -Name $Lab -ReadOnly -Multichannel -OutlookSemantic -Calendar -Ai -ExpectedDatabaseId $Id
    try {
        & (Get-Module TFI.Persistence) {
            param($s,$expected)
            $db=$s.Connection
            Assert-TfiIntegrity $db
            $tx=Begin-TfiDbTransaction $db $false
            try {
                $sql=[ordered]@{
                    Team='SELECT instance,initial_cursor,cursor,generation,confirmed,projected,coverage,availability FROM channel_instance ORDER BY instance'
                    TeamRevisions='SELECT * FROM revision ORDER BY instance,event,revision'
                    TeamDeliveries='SELECT * FROM delivery ORDER BY instance,delivery'
                    TeamObservations='SELECT instance,seq,delivery,event,revision,configuration,coverage,observed_utc,decision,reason FROM observation ORDER BY instance,seq'
                    Queue='SELECT instance,seq FROM projection_work ORDER BY instance,seq'
                    Projection='SELECT * FROM accumulator ORDER BY instance,bucket'
                    Outlook='SELECT * FROM outlook_instance ORDER BY instance'
                    OutlookRevisions='SELECT * FROM outlook_revision ORDER BY instance,message,revision'
                    OutlookDeliveries='SELECT * FROM outlook_delivery ORDER BY instance,delivery'
                    OutlookObservations='SELECT * FROM outlook_observation ORDER BY instance,seq'
                    Calendar='SELECT * FROM cal_source ORDER BY source'
                    CalendarRevisions='SELECT * FROM cal_revision ORDER BY calendar_key,occurrence,revision'
                    CalendarDeliveries='SELECT * FROM cal_delivery ORDER BY source,delivery'
                    CalendarObservations='SELECT * FROM cal_observation ORDER BY source,seq'
                    Ledger='SELECT state,domain,count(*) AS Count FROM ai_work GROUP BY state,domain ORDER BY state,domain'
                }
                $rows=[ordered]@{}
                foreach ($key in $sql.Keys) {$rows[$key]=Invoke-TfiSql $db $sql[$key] @{} Rows $tx}
                $delivered=@(foreach ($delivery in $expected) {
                    [int](Invoke-TfiSql $db 'SELECT count(*) FROM outlook_delivery WHERE delivery=@delivery' @{delivery=$delivery} Scalar $tx)
                })
                $tx.Commit()
                [pscustomobject]@{Canonical=(ConvertTo-Json -InputObject $rows -Depth 10 -Compress);Rows=$rows;Delivered=$delivered}
            } finally {$tx.Dispose()}
        } $store $OwnDeliveries
    } finally {Close-TfiPersistence $store}
}
function Invoke-7DRecovery([string]$Root,[string]$EvidenceDir,$Continuation=$null) {
    $bundle=Read-TfiSyntheticFixture 'config/operational.bundle.synthetic.example.json'
    $bundle.Revision='wave07d-recovery-1'
    $bundle.Configuration.Outlook.Enabled=$true;$bundle.Configuration.Calendar.Enabled=$true;$bundle.Configuration.Ai.Enabled=$false
    $bundle.Configuration.BatchSize=7;$bundle.Configuration.MaxBacklog=14;$bundle.Configuration.PollMilliseconds=50;$bundle.Configuration.Workers=1
    $bundlePath=Join-Path $EvidenceDir 'recovery-bundle.json'
    Write-7DJson $bundle $bundlePath
    $pin=(Get-FileHash -LiteralPath $bundlePath).Hash.ToLowerInvariant()
    $profilePath=Join-Path $Root 'config/demand.synthetic.v1.json'
    $profile=(Read-TfiDemandProfile $profilePath '').Profile
    $command=Join-Path $Root 'src/Invoke-TfiOperationalConfiguration.ps1'
    $options=@{Path=$bundlePath;ExpectedFingerprint=$pin;DemandProfilePath=$profilePath;ExpectedDemandProfileHash=$profile.Fingerprint}
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $continuousMs=$null
    $stageSources=$null;$stageResources=$null
    if ($null -eq $Continuation) {
        $continuous=& $command -Action Run @options -MaxPolls 180
        $continuousMs=[math]::Round($sw.Elapsed.TotalMilliseconds,2)
        $stageSources=$continuous.Result.Sources;$stageResources=$continuous.Result.Resources
        Assert-7D ($continuous.Result.TeamsComplete -and $continuous.Result.OutlookComplete -and $continuous.Result.CalendarComplete -and
            $continuous.Result.ReportFailures -eq 0) 'execução contínua do bundle governado'
        $first=& $command -Action Run @options -MaxPolls 1
    } else {
        $first=$Continuation.First;$continuous=$Continuation.Control
        foreach ($lab in @($first,$continuous)) {Assert-TfiOperationalBinding $lab.Name $pin $lab.DatabaseId}
        $controlState=Read-7DRecoveryState $continuous.Name $continuous.DatabaseId
        Assert-7D ($controlState.Rows.Team[0].projected -eq 8 -and $controlState.Rows.Outlook[0].position -eq 58 -and
            ($controlState.Rows.Calendar | ForEach-Object {$_.position} | Measure-Object -Sum).Sum -eq 34) 'referência contínua preservada por identidade'
    }
    $before=Read-7DRecoveryState $first.Name $first.DatabaseId
    Assert-7D ($before.Rows.Team[0].confirmed -gt 0 -and $before.Rows.Outlook[0].position -eq 7 -and $before.Rows.Calendar.Count -eq 2 -and
        $before.Rows.Calendar[0].position -gt 0 -and $before.Rows.Calendar[1].position -gt 0) 'quatro fronteiras confirmadas antes da queda'
    $psi=[Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=Join-Path $PSHOME 'powershell.exe'
    $childFile=Join-Path $PSScriptRoot 'Test-TfiWave07DRecoveryChild.ps1'
    $psi.Arguments='-NoProfile -NonInteractive -File "'+$childFile+'" -Lab '+$first.Name+' -DatabaseId '+$first.DatabaseId+
        ' -Configuration '+$pin+' -Evidence "'+$EvidenceDir+'"'
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=$Root;$psi.RedirectStandardError=$true
    $child=[Diagnostics.Process]::Start($psi)
    try {
        $file=Join-Path $EvidenceDir 'transaction-ready.json'
        $sw.Restart()
        while (-not [IO.File]::Exists($file) -and -not $child.HasExited -and $sw.Elapsed.TotalSeconds -lt 75) {Start-Sleep -Milliseconds 75}
        if ($child.HasExited -or -not [IO.File]::Exists($file)) {
            if ($child.HasExited) {Write-Host ($child.StandardError.ReadToEnd())}
            throw 'TFI_7D_CHILD_READY'
        }
        $proof=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file))
        Assert-7D ($proof.Pid -eq $child.Id -and $proof.DatabaseId -ceq $first.DatabaseId -and $proof.TransactionOpen -and
            $proof.Before -eq 7 -and $proof.Inside -eq 14 -and $proof.ConfirmedInside-$proof.ConfirmedBefore -eq 7 -and $proof.Deliveries.Count -eq 7) 'escrita aberta, visor externo no prefixo e filho próprio'
        $child.Kill()
        Assert-7D ($child.WaitForExit(10000) -and $child.ExitCode -ne 0) 'interrupção real antes do commit'
    } finally {
        try {if (-not $child.HasExited) {$child.Kill();$null=$child.WaitForExit(10000)}} finally {$child.Dispose()}
    }
    $reopened=Read-7DRecoveryState $first.Name $first.DatabaseId
    Assert-7D ($before.Canonical -ceq $reopened.Canonical) 'rollback preserva quatro fronteiras, observações, fila e revisões'
    $sw.Restart()
    $options.Remove('Path')
    $resumed=& $command -Action Resume -Lab $first.Name -ExpectedDatabaseId $first.DatabaseId @options -MaxPolls 180
    $resumeMs=$sw.Elapsed.TotalMilliseconds
    Assert-7D ($resumed.Result.TeamsComplete -and $resumed.Result.OutlookComplete -and $resumed.Result.CalendarComplete -and
        $resumed.Result.ReportFailures -eq 0) 'retomada pelo vínculo original'
    $end=Read-7DRecoveryState $resumed.Name $resumed.DatabaseId $proof.Deliveries
    $control=Read-7DRecoveryState $continuous.Name $continuous.DatabaseId
    Assert-7D ($end.Canonical -ceq $control.Canonical -and @($end.Delivered | Where-Object {$_ -ne 1}).Count -eq 0) 'reentrega única e equivalência com execução contínua'
    Assert-7D ($end.Rows.Queue.Count -eq 0 -and $end.Rows.Ledger.Count -eq 0 -and
        $end.Rows.Team[0].projected -eq 8 -and $end.Rows.Outlook[0].position -eq 58 -and
        ($end.Rows.Calendar | ForEach-Object {$_.position} | Measure-Object -Sum).Sum -eq 34) '8 Teams, 58 Outlook, 34 agenda e nenhuma execução IA'
    [pscustomobject]@{Configuration=$pin;DatabaseId=$resumed.DatabaseId;Lab=$resumed.Name;ControlLab=$continuous.Name
        ContinuousMs=$continuousMs;ResumeMs=[math]::Round($resumeMs,2)
        Report=$resumed.Result.ReportPath;ReportSha256=(Get-FileHash -LiteralPath $resumed.Result.ReportPath).Hash
        CanonicalSha256=(Get-TfiOutlookHash $end.Canonical);NativeProfile=$profile.Fingerprint
        Sources=$stageSources;Resources=$stageResources}
}
