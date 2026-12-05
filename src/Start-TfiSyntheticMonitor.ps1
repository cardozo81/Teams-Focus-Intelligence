#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\Am8-[A-Za-z0-9][A-Za-z0-9_-]{0,59}\z')][string]$Name,
    [string]$FromUtc,[switch]$AcknowledgeSyntheticGap,
    [ValidateRange(0,10000)][int]$MaxPolls=0,[ValidateRange(32,1024)][int]$MaxDiskMiB=512
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
# Capturar os argumentos antes de executar scripts no mesmo escopo.
$hasFromUtc=$PSBoundParameters.ContainsKey('FromUtc')
$requestedFromUtc=$FromUtc
$hasGapOverride=$PSBoundParameters.ContainsKey('AcknowledgeSyntheticGap')
$requestedGap=[bool]$AcknowledgeSyntheticGap.IsPresent
if ($MaxPolls -eq 0 -and ([Console]::IsInputRedirected -or $Host.Name -ne 'ConsoleHost')) { throw 'TFI_MON_INTERACTIVE_REQUIRED' }
. (Join-Path $PSScriptRoot 'PersistentSynthetic.ps1')
. (Join-Path $PSScriptRoot 'MonitorPersonalization.ps1')
. (Join-Path $PSScriptRoot 'MonitorTelemetry.ps1')
. (Join-Path $PSScriptRoot 'FollowupSynthetic.ps1')
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Monitoring/TFI.Monitoring.psd1') -ErrorAction Stop
$store=Open-TfiPersistence -Name $Name -Create -MaxDiskMiB $MaxDiskMiB
try {
    $template=Join-Path (Split-Path $PSScriptRoot -Parent) 'config/monitor.synthetic.example.json'
    $settingsFile=& (Get-Module TFI.Persistence) {
        param($lab,$expected,$templatePath)
        $directory=Get-TfiDbRoot $lab $false
        if ($directory -ine $expected) { throw 'TFI_MON_ROOT' }
        $path=Join-Path $directory 'monitor.json'
        Assert-TfiDbFiles $path
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $bytes=[IO.File]::ReadAllBytes($templatePath)
            $stream=[IO.File]::Open($path,'CreateNew','Write','None')
            try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        }
        Assert-TfiDbFiles $path
        $path
    } $Name $store.Directory $template
    $length=(Get-Item -LiteralPath $settingsFile -Force).Length
    if ($length -le 0 -or $length -gt 16384) { throw 'TFI_MON_SETTINGS' }
    $stage='READ'
    try {
        $text=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes([string]$settingsFile))
        # BOM é uma propriedade dos bytes/caracteres, não uma comparação linguística.
        if ($text.Length -eq 0 -or $text[0] -eq [char]0xfeff) { throw 'TFI_MON_SETTINGS' }
        $stage='JSON'
        $raw=ConvertFrom-Json -InputObject $text -ErrorAction Stop
        $stage='FILE_SCHEMA'
        $null=ConvertTo-TfiMonitorSettings -Value $raw
        $stage='CLI_OVERRIDE'
        if ($hasFromUtc) { $raw.FromUtc=$requestedFromUtc }
        if ($hasGapOverride) { $raw.AcknowledgeSyntheticGap=$requestedGap }
        $stage='EFFECTIVE_SCHEMA'
        $settings=ConvertTo-TfiMonitorSettings -Value $raw
    } catch {
        # Não expor conteúdo do arquivo, argumentos pessoais ou caminhos na falha.
        $code=$_.Exception.GetBaseException().Message
        if ($code -cnotin @('TFI_MON_SETTINGS','TFI_MON_FROM_UTC')) { $code='INTERNAL' }
        throw ('TFI_MON_SETTINGS_INVALID_'+$stage+'_'+$code)
    }

    $followupPolicy=$null
    try { $followupPolicy=Get-TfiFollowupPolicy $store $Name -Create } catch { Write-Host 'TFI_FOLLOWUP_INVALID: preferências e som desabilitados nesta sessão.' }
    $source=Read-TfiSyntheticFixture 'config/synthetic.example.json'
    $instance=$source.InstanceId
    $prior=Get-TfiPersistenceState $store $instance
    if ($null -ne $prior -and $null -ne $settings.FromUtc -and $settings.FromUtc -cne $prior.initial_utc) {
        throw 'TFI_MON_INITIAL_BOUNDARY_IMMUTABLE'
    }
    $dictionaries=Get-TfiMonitorDictionaries $store $Name (Split-Path $PSScriptRoot -Parent)
    # Resolver as duas camadas em um único snapshot antes de coletar ou alterar cursor.
    $asOf=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
    $session=New-TfiSyntheticPersistenceSession -Store $store -SourceConfiguration $source -InitialUtc $settings.FromUtc -UserGeneral $dictionaries.General -UserChannel $dictionaries.Teams -AsOfUtc $asOf -ProductProfile $settings.ProductProfile
    $configurationVersion=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    $productProfile=$session.Snapshot.LayerVersions.ProductDefault
    $durable=Get-TfiPersistenceState $store $instance
    # Fixar CommandInfo no escopo de composição, como nas portas do C1.
    $stateCommand=Get-Command 'TFI.Persistence\Get-TfiPersistenceState'
    $diagnosticCommand=Get-Command 'TFI.Persistence\Get-TfiPersistenceDiagnostics'
    $projectionCommand=Get-Command 'TFI.Persistence\Invoke-TfiPersistenceProjection'
    $batchCommand=Get-Command 'TFI.PersistentPipeline\Invoke-TfiPersistentBatch'
    $readStatus={
        $d=& $stateCommand $store $instance
        $capacity=(& $diagnosticCommand $store).Capacity
        [pscustomobject]@{Critical=[long]$d.confirmed;Analytical=[long]$d.projected;Generation=[long]$d.generation
            AdmissionBlocked=[bool]$capacity.AdmissionBlocked;RecoveryBlocked=[bool]$capacity.RecoveryBlocked
            Availability=$d.availability}
    }.GetNewClosure()
    $drain={ & $projectionCommand $store $instance -Limit $settings.BatchSize }.GetNewClosure()
    $collect={
        # O ENG-03 aceita DateTime UTC ou texto ISO-8601 com Z, não DateTimeOffset.
        $processedUtc=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        & $batchCommand $session -ProcessedAtUtc $processedUtc -BatchSize $settings.BatchSize -AcknowledgeSyntheticGap:$settings.AcknowledgeSyntheticGap
    }.GetNewClosure()
    $reportScript=Join-Path $PSScriptRoot 'New-TfiSyntheticReport.ps1'
    $reportPath=Join-Path $store.Directory 'reports/report.html'
    $reportClock=[Diagnostics.Stopwatch]::StartNew()
    $reportDue=$true
    $reportState='Pending'
    $complete=$false; $failures=0; $polls=0; $stop=$false
    Write-Host ('TFI | Teams sintético | IA desabilitada | instância '+$instance)
    Write-Host ('Início por observação UTC: '+$(if ($durable.initial_utc) {$durable.initial_utc} else {'todo o catálogo sintético'}))
    Write-Host ('Parâmetros: '+$settingsFile)
    Write-Host ('Dicionários: '+$dictionaries.Directory)
    Write-Host ('Perfil de produto: '+$productProfile)
    Write-Host ('Configuração vigente: '+$configurationVersion)
    Write-Host ('Relatório: '+$reportPath)
    Write-Host ('Acompanhamento e som: '+(Join-Path $store.Directory 'followup.json')+' | editar com TFI encerrado.')
    Write-Host 'H localizar dashboard | R relatórios | C parâmetros | D dicionários | A ajuda/status | S sair'
    if ($settings.AcknowledgeSyntheticGap) { Write-Host 'Atenção: reconhecimento de lacunas sintéticas autorizado nesta sessão.' }
    $last=$null
    $previousResourceSample=$null
    while (-not $stop) {
        $audioBefore=$null
        if ($null -ne $followupPolicy -and $followupPolicy.Sound.Enabled) { $audioBefore=[long](Get-TfiPersistenceState $store $instance).confirmed }
        $stepClock=[Diagnostics.Stopwatch]::StartNew()
        $last=Invoke-TfiMonitorStep -ReadStatus $readStatus -Drain $drain -Collect $collect -Completed $complete -PreviousFailures $failures -PollSeconds $settings.PollSeconds -MaxBackoffSeconds $settings.MaxBackoffSeconds
        $stepClock.Stop()
        if ($null -ne $audioBefore -and $last.State -cin @('Available','Completed') -and $last.Critical -gt $audioBefore) {
            try {
                $audioState=Invoke-TfiConfirmedAudio $store $Name $followupPolicy $audioBefore ([long]$last.Critical) ([datetime]::UtcNow) { Invoke-TfiLocalAudio }
                Write-Host ('TFI_AUDIO '+$audioState)
            } catch { Write-Host 'TFI_AUDIO_UNAVAILABLE: saída acessória recusada; coleta e classificação preservadas.' }
        }
        $polls++; $complete=$last.Completed; $failures=$last.Failures
        $telemetry=$null; $currentResourceSample=$null
        try {
            $currentResourceSample=Get-TfiMonitorResourceSample
            $telemetry=New-TfiMonitorTelemetry -Previous $previousResourceSample -Current $currentResourceSample -StepMs $stepClock.Elapsed.TotalMilliseconds -Poll $polls -StepState $last.State
        } catch {
            # A observabilidade é acessória: jamais falhar ou alterar o cursor por esta causa.
            $currentResourceSample=$null
            $telemetry=$null
        }
        $previousResourceSample=$currentResourceSample
        if ($reportDue -or $reportClock.Elapsed.TotalSeconds -ge $settings.ReportSeconds -or ($MaxPolls -gt 0 -and $polls -ge $MaxPolls)) {
            try {
                # Mesma composição C1; lease interno referenciado no mesmo processo e conexão de consulta somente leitura.
                $report=& $reportScript -Name $Name -Instance $instance -MaxDiskMiB $MaxDiskMiB -RefreshSeconds $settings.ReportSeconds -MonitorTelemetry $telemetry -FollowupPolicy $followupPolicy -UseFollowupSnapshot
                $reportState=$report.State
            } catch {
                $reportState='Failed'
                $code=$_.Exception.GetBaseException().Message
                if ($code -cnotmatch '\A(?:TFI_DB|TFI_SQLITE|TFI_REPORT|TFI_INSIGHT)_[A-Z0-9_]+\z') { $code='INTERNAL' }
                Write-Host ('TFI_MON_REPORT_FAILED_'+$code+': versão anterior preservada quando existente.')
            }
            $reportClock.Restart(); $reportDue=$false
        }
        Write-Host ("TFI_MON_POLL {0} estado={1} crítica={2} analítica={3} fila={4} relatório={5} próximo_s={6}" -f
            $polls,$last.State,$last.Critical,$last.Analytical,$last.Backlog,$reportState,$last.DelaySeconds)
        if ($MaxPolls -gt 0 -and $polls -ge $MaxPolls) { break }
        $wait=[Diagnostics.Stopwatch]::StartNew()
        while ($wait.Elapsed.TotalSeconds -lt $last.DelaySeconds -and -not $stop) {
            if ($MaxPolls -eq 0 -and [Console]::KeyAvailable) {
                $key=[Console]::ReadKey($true).Key
                switch ($key) {
                    'S' { $stop=$true }
                    { $_ -in @('H','R','C','D') } {
                        try { Open-TfiMonitorShortcut $store $Name ([string]$key) }
                        catch { Write-Host 'TFI_MON_SHORTCUT_FAILED: alvo próprio indisponível ou validação de segurança recusada.' }
                        if ($key -in @('C','D')) { Write-Host 'Editar somente com TFI encerrado; nova leitura e validação na próxima sessão.' }
                    }
                    'A' {
                        Write-Host ('Perfil de produto: '+$productProfile)
                        Write-Host ('Configuração vigente: '+$configurationVersion)
                        Write-Host ("Estado={0}; crítica={1}; analítica={2}; relatório={3}" -f $last.State,$last.Critical,$last.Analytical,$reportState)
                        Write-Host 'Laboratório sintético finito; cursor persistido; S encerra sem interromper transação. H seleciona o HTML no Explorer. Sem coleta real.'
                    }
                }
            }
            if (-not $stop) { Start-Sleep -Milliseconds 100 }
        }
    }
    [pscustomobject]@{State=$last.State;Completed=$complete;Polls=$polls;Critical=$last.Critical;Analytical=$last.Analytical
        Backlog=$last.Backlog;ReportState=$reportState;ReportPath=$reportPath;SettingsPath=$settingsFile
        DictionaryPath=$dictionaries.Directory;ProductProfile=$productProfile;ConfigurationVersion=$configurationVersion;StopReason=if ($stop) {'Requested'} else {'PollLimit'}}
} finally { Close-TfiPersistence $store }
