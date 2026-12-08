Set-StrictMode -Version Latest

function Select-TfiReportFields($Object,[string[]]$Fields) {
    $copy=[ordered]@{}
    foreach ($name in $Fields) {
        $value=$Object.$name
        if ($null -ne $value -and $value -isnot [bool] -and $value -isnot [long] -and $value -isnot [int] -and
            ($value -isnot [double] -or [double]::IsNaN($value) -or [double]::IsInfinity($value)) -and
            ($value -isnot [string] -or $value.Length -gt 4096)) { throw 'TFI_REPORT_FIELD' }
        $copy[$name]=$value
    }
    [pscustomobject]$copy
}

# Porta acessória, restrita a valores escalares. Dado ausente/inválido não invalida o relatório.
function Test-TfiTelemetryNumber($Value,[double]$Maximum=[double]::MaxValue) {
    if ($Value -isnot [int] -and $Value -isnot [long] -and $Value -isnot [double]) { return $false }
    $n=[double]$Value
    return (-not [double]::IsNaN($n) -and -not [double]::IsInfinity($n) -and $n -ge 0 -and $n -le $Maximum)
}

function Select-TfiReportTelemetry($Telemetry) {
    if ($null -eq $Telemetry) { return $null }
    try {
        $fields=@('Schema','SampleUtc','Poll','StepState','StepMs','CpuPercent','CpuWindowMs','WorkingSetMiB','LogicalProcessors')
        if ($Telemetry -isnot [pscustomobject] -or @($Telemetry.PSObject.Properties).Count -ne $fields.Count -or
            @($Telemetry.PSObject.Properties.Name | Where-Object { $_ -cnotin $fields }).Count -ne 0 -or
            $Telemetry.Schema -cne 'TFI.MonitorTelemetry/1.0' -or
            $Telemetry.SampleUtc -isnot [string] -or $Telemetry.SampleUtc -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{7}Z\z' -or
            ($Telemetry.Poll -isnot [int] -and $Telemetry.Poll -isnot [long]) -or $Telemetry.Poll -lt 1 -or
            $Telemetry.StepState -isnot [string] -or $Telemetry.StepState -cnotin @('Available','Completed','Unavailable','GapAcknowledged','Idle','Draining','AdmissionBlocked','RecoveryBlocked')) { return $null }
        $date=[datetime]::MinValue
        if (-not [datetime]::TryParseExact($Telemetry.SampleUtc,"yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal,[ref]$date)) { return $null }
        $cpu=$null; $window=$null; $logical=$null; $memory=$null; $step=$null
        if (($Telemetry.LogicalProcessors -is [int] -or $Telemetry.LogicalProcessors -is [long]) -and $Telemetry.LogicalProcessors -gt 0 -and $Telemetry.LogicalProcessors -le [int]::MaxValue) {
            $logical=[int]$Telemetry.LogicalProcessors
        }
        if ($null -ne $logical -and (Test-TfiTelemetryNumber $Telemetry.CpuPercent 100) -and
            (Test-TfiTelemetryNumber $Telemetry.CpuWindowMs) -and $Telemetry.CpuWindowMs -gt 0) {
            $cpu=[double]$Telemetry.CpuPercent
            $window=[double]$Telemetry.CpuWindowMs
        }
        if (Test-TfiTelemetryNumber $Telemetry.WorkingSetMiB) { $memory=[double]$Telemetry.WorkingSetMiB }
        if (Test-TfiTelemetryNumber $Telemetry.StepMs) { $step=[double]$Telemetry.StepMs }
        [pscustomobject]@{Schema='TFI.MonitorTelemetry/1.0';SampleUtc=$Telemetry.SampleUtc;Poll=[long]$Telemetry.Poll
            StepState=$Telemetry.StepState;StepMs=$step;CpuPercent=$cpu;CpuWindowMs=$window;WorkingSetMiB=$memory;LogicalProcessors=$logical}
    } catch { return $null }
}

function Select-TfiReportFollowup($Value) {
    if ($null -eq $Value) { return $null }
    try {
        if ($Value.Schema -cne 'TFI.FollowupPresentation/1.0' -or $Value.Version -isnot [string] -or $Value.AsOfUtc -isnot [string] -or $Value.Version -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}\z' -or
            $Value.AsOfUtc -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z' -or
            $Value.Groups -isnot [array] -or $Value.Groups.Count -gt 256 -or $Value.SoundEnabled -isnot [bool] -or
            $Value.SoundQuiet -isnot [bool] -or $Value.SoundFocus -cnotin @('Inactive','Active','Unknown')) { return $null }
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $groups=@(foreach ($g in $Value.Groups) {
            if ($g.Group -isnot [string] -or $g.Group -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
                -not $seen.Add($g.Group) -or $g.Preference -cnotin @('Follow','DoNotFollow') -or
                $g.FromUtc -isnot [string] -or ($null -ne $g.UntilUtc -and $g.UntilUtc -isnot [string]) -or $g.FromUtc -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z' -or
                ($null -ne $g.UntilUtc -and $g.UntilUtc -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z')) { throw 'TFI_REPORT_FOLLOWUP' }
            Select-TfiReportFields $g @('Group','Preference','FromUtc','UntilUtc')
        })
        $audit=$null
        if ($null -ne $Value.AudioAudit) {
            $a=$Value.AudioAudit
            foreach ($name in @('Eligible','Suppressed','Attempts','Requested','Failed')) { if (-not (Test-TfiTelemetryNumber $a.$name 9007199254740991) -or $a.$name -ne [Math]::Floor($a.$name)) { throw 'TFI_REPORT_FOLLOWUP' } }
            if ($a.Attempts+$a.Suppressed -ne $a.Eligible -or $a.Requested+$a.Failed -gt $a.Attempts) { throw 'TFI_REPORT_FOLLOWUP' }
            $audit=Select-TfiReportFields $a @('Eligible','Suppressed','Attempts','Requested','Failed')
        }
        [pscustomobject]@{Version=$Value.Version;AsOfUtc=$Value.AsOfUtc;Groups=$groups;SoundEnabled=$Value.SoundEnabled;SoundQuiet=$Value.SoundQuiet;SoundFocus=$Value.SoundFocus;AudioAudit=$audit}
    } catch { return $null }
}
function New-TfiPresentationModel($Insights,$MonitorTelemetry) {
    if ($Insights.Schema -cne 'TFI.Insights/1.0' -or $Insights.State -cnotin @('Available','Empty','Partial','Unavailable')) {
        throw 'TFI_REPORT_CONTRACT'
    }
    if ($Insights.State -ceq 'Unavailable') {
        return [pscustomobject]@{Schema='TFI.Reporting/1.0';State='Unavailable'}
    }
    if ($Insights.Origin.Mode -cne 'Synthetic') { throw 'TFI_REPORT_SCOPE' }
    $header=Select-TfiReportFields $Insights @('State','SnapshotUtc','CatalogVersion')
    $fields=@('Metric','MetricVersion','Scope','Unit','Basis','StartUtc','EndUtc','Day','Zone','Configuration','Policy','Profile','Catalog',
        'Status','Completeness','Value','Numerator','Denominator','Population','Observed','Unknown','Unavailable','Revision',
        'RulesOnly','Inconclusive','Category','Priority','Group','Method')
    $versions=@()
    if ($null -ne $Insights.PSObject.Properties['ClassificationVersions']) {
        $versions=@(foreach ($v in $Insights.ClassificationVersions) {
            if ($v.ClassificationVersion -cnotin @('1.0','1.1','1.2','1.3')) { throw 'TFI_REPORT_CONTRACT' }
            Select-TfiReportFields $v @('Configuration','ClassificationVersion')
        })
    }
    [pscustomobject]@{
        ClassificationVersions=$versions
        Schema='TFI.Reporting/1.0';State=$header.State;SnapshotUtc=$header.SnapshotUtc;CatalogVersion=$header.CatalogVersion
        Origin=(Select-TfiReportFields $Insights.Origin @('Channel','Mode','Adapter','AdapterVersion','Instance'))
        Frontier=(Select-TfiReportFields $Insights.Frontier @('Generation','Critical','Analytical','Backlog','DelayMs'))
        Summary=(Select-TfiReportFields $Insights.Summary @('Observations','Deliveries','Identities','Revisions','SimulatedIntents'))
        Quality=(Select-TfiReportFields $Insights.Quality @('Availability','SourceCoverage','Coverage','AcknowledgedGaps','Ai','AiQuality','ComparisonAllowed'))
        Diagnostics=(Select-TfiReportFields $Insights.Diagnostics @('Provider','Version','Journal','Schema','DatabaseBytes','WalBytes','AdmissionBlocked','RecoveryBlocked'))
        Times=(Select-TfiReportFields $Insights.Times @('LastKnownOccurredUtc','LastObservedUtc','LastProcessedUtc','LastTransitionUtc'))
        MonitorTelemetry=(Select-TfiReportTelemetry $MonitorTelemetry)
        Catalog=@(foreach ($record in $Insights.Catalog) {
            Select-TfiReportFields $record @('Metric','Version','Unit','Scope','Method','Label','Population','Basis')
        })
        Rows=@(foreach ($record in $Insights.Rows) { Select-TfiReportFields $record $fields })
        Detail=@(foreach ($record in $Insights.Detail) { Select-TfiReportFields $record $fields })
    }
}

function Get-TfiReportAsset([string]$Name) {
    [IO.File]::ReadAllText((Join-Path $PSScriptRoot "assets/$Name"),[Text.UTF8Encoding]::new($false,$true)).Replace(([string][char]13+[char]10),[string][char]10)
}
function Get-TfiReportCspHash([string]$Source) {
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try { [Convert]::ToBase64String($algorithm.ComputeHash([Text.Encoding]::UTF8.GetBytes($Source))) }
    finally { $algorithm.Dispose() }
}
function ConvertTo-TfiReportHtml {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Insights,[ValidateRange(0,600)][int]$RefreshSeconds=0,$MonitorTelemetry=$null,$Followup=$null,[string]$ChannelContent,[string]$WorkspaceOverview,[string]$ChannelStatus,[string]$TeamsChannelStatus,[switch]$ConfigurationCenterAvailable)
    $ErrorActionPreference='Stop'
    if ($RefreshSeconds -ne 0 -and $RefreshSeconds -lt 5) { throw 'TFI_REPORT_REFRESH_INTERVAL' }
    $model=New-TfiPresentationModel $Insights $MonitorTelemetry
    if ($model.State -cne 'Unavailable') {
        $followupModel=Select-TfiReportFollowup $Followup
        if ($null -ne $followupModel) { $model | Add-Member -NotePropertyName Followup -NotePropertyValue $followupModel }
    }
    if ($RefreshSeconds -gt 0) { $model | Add-Member -NotePropertyName RefreshSeconds -NotePropertyValue $RefreshSeconds }
    $json=ConvertTo-Json -InputObject $model -Depth 9 -Compress
    $json=$json.Replace('&','\u0026').Replace('<','\u003c').Replace('>','\u003e').Replace([string][char]0x2028,'\u2028').Replace([string][char]0x2029,'\u2029')
    $agenda=$ChannelContent -cmatch 'id="agenda-projection"'
    $workstream=$WorkspaceOverview -cmatch 'id="workstream-projection"'
    $demand=$WorkspaceOverview -cmatch 'id="demand-projection"'
    $js=(@(
        Get-TfiReportAsset 'components.js'
        Get-TfiReportAsset 'views.js'
        if ($RefreshSeconds -gt 0) { 'const tfiRefreshSaved = window.history.state;' }
        if ($agenda) { Get-TfiReportAsset 'agenda-analysis.js'; Get-TfiReportAsset 'agenda-ui.js' }
        if ($ChannelContent) { Get-TfiReportAsset 'multichannel.js' }
        if ($workstream) { Get-TfiReportAsset 'workstream-analysis.js'; Get-TfiReportAsset 'workstream-ui.js' }
        if ($demand) { Get-TfiReportAsset 'demand-analysis.js'; Get-TfiReportAsset 'demand-ui.js' }
        Get-TfiReportAsset 'navigation.js'
        if ($RefreshSeconds -gt 0) { Get-TfiReportAsset 'refresh.js' }
    ) -join [char]10)
    $css=Get-TfiReportAsset 'report.css'
    if ($ChannelContent) { $css+=[char]10+(Get-TfiReportAsset 'multichannel.css') }
    if ($agenda) { $css+=[char]10+(Get-TfiReportAsset 'agenda.css') }
    if ($workstream) { $css+=[char]10+(Get-TfiReportAsset 'workstream.css') }
    if ($demand) { $css+=[char]10+(Get-TfiReportAsset 'demand.css') }
    if ($js -match '</script' -or $css -match '</style') { throw 'TFI_REPORT_TEMPLATE' }
    $template=Get-TfiReportAsset 'shell.html'
    $parts=@{
        SCRIPT_HASH=(Get-TfiReportCspHash $js); STYLE_HASH=(Get-TfiReportCspHash $css)
        STYLE=$css; SCRIPT=$js; MODEL=$json
        TITLE='TFI | Focus Intelligence'; BODY_MODE=''
        BRAND='<strong>Focus Intelligence</strong><small>Inteligência de comunicação</small>'
        SIDEBAR_FOOT='<b>TFI · C1</b><br>ENG-13 · relatório local<br>Laboratório sintético'
        WORKSPACE_STATUS='<span class="badge">America/Sao_Paulo</span>'
        CHANNEL_ID=''; TEAMS_STATUS='<span class="badge green">PoC</span>'
        OTHER_CHANNELS='<button type="button" class="ch future" disabled>Outlook · futuro</button><button type="button" class="ch future" disabled>Outras fontes · futuro</button>'
        CONFIGURATION_LINK=''; OVERVIEW=''; CHANNEL_VIEWS=''; FOOTER_NAME='TFI • Teams Focus Intelligence'
    }
    if ($ChannelContent) {
        if ($ConfigurationCenterAvailable) {$parts.CONFIGURATION_LINK='<a class="nav" href="configuration.html" aria-label="Configurações — Central offline"><span class="ico" aria-hidden="true">&#9881;</span><span class="navtext">Configurações</span></a>'}
        $parts.TITLE='Teams Focus Intelligence — TFI'
        $parts.BODY_MODE=' class="multichannel"'
        $parts.BRAND='<strong>Teams Focus Intelligence</strong>'
        $parts.SIDEBAR_FOOT='TFI · Relatório local de dados sintéticos'
        $parts.WORKSPACE_STATUS='<span class="badge">'+[Net.WebUtility]::HtmlEncode($ChannelStatus)+'</span><span class="badge">Horário de São Paulo</span>'
        $parts.CHANNEL_ID=' id="teams-channelbar"'
        $parts.TEAMS_STATUS='<span class="badge">'+[Net.WebUtility]::HtmlEncode($TeamsChannelStatus)+'</span>'
        $parts.OTHER_CHANNELS=''
        $parts.OVERVIEW=$WorkspaceOverview
        $parts.CHANNEL_VIEWS='<div id="multichannel-views" hidden>'+$ChannelContent+'</div>'+(Get-TfiReportAsset 'report-settings.html')
        $parts.FOOTER_NAME='Teams Focus Intelligence — TFI'
    }
    [regex]::Replace($template,'\{\{([A-Z_]+)\}\}',[Text.RegularExpressions.MatchEvaluator]{
        param($token)
        $parts[$token.Groups[1].Value]
    })
}
Export-ModuleMember -Function ConvertTo-TfiReportHtml
