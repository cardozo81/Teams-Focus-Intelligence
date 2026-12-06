# Onda 6E: validação de configuração operacional, sem abrir banco ou resolver credenciais.
function Get-TfiOperationalHash([byte[]]$Bytes) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
}
function Read-TfiOperationalBundle([string]$Path) {
    # Caminho explícito, arquivo local fixo, leitura única com limite. Nada de URI, UNC ou reparse.
    try {
        $full=[IO.Path]::GetFullPath($Path)
        & (Get-Module TFI.Persistence) {param($p) Assert-TfiLocalPath $p} $full
        $stream=[IO.File]::Open($full,'Open','Read','Read')
        try {
            if ($stream.Length -lt 2 -or $stream.Length -gt 262144) {throw 'TFI_OP_SIZE'}
            $reader=[IO.BinaryReader]::new($stream)
            $bytes=$reader.ReadBytes([int]$stream.Length)
            if ($bytes.Length -ne $stream.Length) {throw 'TFI_OP_SIZE'}
        } finally {$stream.Dispose()}
        $raw=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
        if ($raw[0] -eq [char]0xfeff) {throw 'TFI_OP_ENCODING'}
        $value=ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    } catch {
        $code=$_.Exception.GetBaseException().Message
        if ($code -cnotin @('TFI_OP_SIZE','TFI_OP_ENCODING')) {$code='TFI_OP_READ'}
        throw $code
    }
    [pscustomobject]@{Value=$value;Fingerprint=(Get-TfiOperationalHash $bytes)}
}
function Get-TfiOperationalSectionHash($Value) {
    $json=ConvertTo-Json -InputObject $Value -Depth 20 -Compress
    Get-TfiOperationalHash ([Text.UTF8Encoding]::new($false,$true).GetBytes($json))
}
function New-TfiOperationalPlan($Bundle) {
    $v=$Bundle.Value
    Assert-TfiSupervisorShape $v @('Schema','Revision','Configuration','PromptCatalog','Runtime')
    if ($v.Schema -cne 'TFI.Operational.Bundle/1.0' -or $v.Revision -isnot [string] -or $v.Revision -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}\z' -or $Bundle.Fingerprint -cnotmatch '\A[a-f0-9]{64}\z') {throw 'TFI_OP_BUNDLE'}
    Assert-TfiSupervisorShape $v.Runtime @('MaxDiskMiB','MaxPolls')
    Assert-TfiSupervisorInt $v.Runtime.MaxDiskMiB 32 1024
    Assert-TfiSupervisorInt $v.Runtime.MaxPolls 0 10000
    if ($null -eq $v.Configuration -or $v.Configuration.PSObject.Properties['Schema'] -eq $null -or $v.Configuration.Schema -cne 'TFI.Multichannel/1.4' -or $null -eq $v.PromptCatalog) {throw 'TFI_OP_SCHEMA'}
    # O validador homologado do runtime é a autoridade; a interface offline não o substitui.
    $s=ConvertTo-TfiMultichannelSettings $v.Configuration $v.PromptCatalog
    $cfg=$v.Configuration
    if ($s.Ai.Routes.Count -ne 4) {throw 'TFI_OP_ROUTES'}
    $shared=@($s.Calendar.Sources|Where-Object Id -CEQ 'cal-shared')[0]
    $independent=@($s.Calendar.Sources|Where-Object Id -CEQ 'cal-independent')[0]
    $sharedOn=$s.Calendar.Enabled -and $shared.Enabled
    $independentOn=$s.Calendar.Enabled -and $independent.Enabled
    $channels=@(
        [pscustomobject]@{Channel='TeamsMessage';Enabled=$s.TeamsEnabled;FromUtc=$cfg.Teams.FromUtc;Source='Teams';SimulatedUnavailable=$false}
        [pscustomobject]@{Channel='OutlookEmail';Enabled=$s.Outlook.Enabled;FromUtc=$cfg.Outlook.FromUtc;Source='Outlook';SimulatedUnavailable=$s.OutlookUnavailable}
        [pscustomobject]@{Channel='TeamsAgenda';Enabled=($sharedOn -or $independentOn);FromUtc=$cfg.Calendar.FromUtc;Source='SharedOrIndependent';SimulatedUnavailable=$null}
        [pscustomobject]@{Channel='OutlookAgenda';Enabled=$sharedOn;FromUtc=$cfg.Calendar.FromUtc;Source='Shared';SimulatedUnavailable=$shared.Unavailable}
    )
    $warnings=@(
        if ($s.Mode -ceq 'Sequential' -and $s.Workers -gt 1) {'SequentialIgnoresParallelWorkers'}
        if ($sharedOn) {'SharedCalendarCouplesSurfaces'}
        if ($independentOn -and $independent.Unavailable) {'IndependentSourceSimulatedUnavailable'}
        if ($sharedOn -and $shared.Unavailable) {'SharedSourceSimulatedUnavailable'}
        if ($s.Outlook.Enabled -and $s.OutlookUnavailable) {'OutlookSimulatedUnavailable'}
        if ($v.Runtime.MaxPolls -eq 0) {'InteractiveConsoleRequired'}
        if ($s.Ai.Enabled) {
            foreach ($route in $s.Ai.Routes.Values) {
                if ($route.CredentialRef -cne 'sim:present' -or $route.Scenario -cne 'Normal' -or $route.LatencyMs -gt $route.TimeoutMs) {'SimulatedRouteMayAbstain';break}
            }
        }
    )
    $sections=[ordered]@{
        Supervisor=(Get-TfiOperationalSectionHash ($cfg|Select-Object Mode,Workers,BatchSize,MaxBacklog,PollMilliseconds,TimeoutMilliseconds,TeamsDelayMilliseconds,OutlookDelayMilliseconds,OutlookUnavailable))
        Teams=(Get-TfiOperationalSectionHash $cfg.Teams)
        Outlook=(Get-TfiOperationalSectionHash $cfg.Outlook)
        CalendarCapture=(Get-TfiOperationalSectionHash ($cfg.Calendar|Select-Object Enabled,FromUtc,Sources,Classification))
        CalendarAnalysis=(Get-TfiOperationalSectionHash ($cfg.Calendar|Select-Object WindowStart,WindowEnd,Workdays,WorkIntervals,Holidays,IncludeTentative))
        Ai=(Get-TfiOperationalSectionHash $cfg.Ai)
        Prompts=(Get-TfiOperationalSectionHash $v.PromptCatalog)
        Runtime=(Get-TfiOperationalSectionHash $v.Runtime)
    }
    [pscustomobject][ordered]@{
        Schema='TFI.Operational.Plan/1.0';Revision=$v.Revision;Fingerprint=$Bundle.Fingerprint;State='ValidatedSyntheticConfiguration'
        Mode=$s.Mode;Workers=$s.Workers;EffectiveWorkers=if ($s.Mode -ceq 'Sequential') {1} else {$s.Workers}
        PhysicalSources=([int]$s.TeamsEnabled+[int]$s.Outlook.Enabled+[int]$sharedOn+[int]$independentOn)
        Channels=$channels;CalendarSources=@($s.Calendar.Sources|Select-Object Id,Enabled,Unavailable)
        CalendarEnabled=$s.Calendar.Enabled;WindowStart=$s.Calendar.WindowStart;WindowEnd=$s.Calendar.WindowEnd
        AiEnabled=$s.Ai.Enabled;AiRoutes=@($s.Ai.Public);AiLimits=$s.Ai.Limits
        MaxDiskMiB=$v.Runtime.MaxDiskMiB;MaxPolls=$v.Runtime.MaxPolls;Warnings=$warnings;Sections=[pscustomobject]$sections
        RealSources='Prohibited';Sound='Disabled';ResumePolicy='FreshLabOnly'
    }
}
function Compare-TfiOperationalPlan($Previous,$Next) {
    $changes=@(foreach ($name in @('Supervisor','Teams','Outlook','CalendarCapture','CalendarAnalysis','Ai','Prompts','Runtime')) {
        if ($Previous.Sections.$name -cne $Next.Sections.$name) {$name}
    })
    [pscustomobject]@{Schema='TFI.Operational.Delta/1.0';Previous=$Previous.Fingerprint;Next=$Next.Fingerprint;ChangedSections=$changes
        ExactBytesChanged=($Previous.Fingerprint -cne $Next.Fingerprint);RequiresNewLab=$true
        Policy='NoInPlaceApply';Rollback='SelectPreviousBundleAndInspectAgain'}
}
