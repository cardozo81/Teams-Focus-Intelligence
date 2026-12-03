#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
Import-Module (Join-Path $root 'src/modules/TFI.Monitoring/TFI.Monitoring.psd1')
$count=0
function Assert-Case([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw ('TFI_M8_CASE '+$Label) }
    $script:count++
    Write-Host ('APROVADO: '+$Label)
}
$raw=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root 'config/monitor.synthetic.example.json')))
$settings=ConvertTo-TfiMonitorSettings $raw
Assert-Case ($settings.PollSeconds -eq 2 -and -not $settings.AcknowledgeSyntheticGap -and $null -eq $settings.FromUtc) 'padrão seguro'
$raw.FromUtc='2026-12-02T12:00:01Z'
$settings=ConvertTo-TfiMonitorSettings $raw
Assert-Case ($settings.FromUtc -ceq '2026-12-02T12:00:01.0000000Z') 'início UTC canônico'
$raw.FromUtc='2026-12-02T09:00:01'
$rejected=$false
try { $null=ConvertTo-TfiMonitorSettings $raw } catch { $rejected=$true }
Assert-Case $rejected 'início ambíguo recusado'
$raw.FromUtc=$null
$raw.PollSeconds=0
$rejected=$false
try { $null=ConvertTo-TfiMonitorSettings $raw } catch { $rejected=$true }
Assert-Case $rejected 'poll sem espera recusado'
$fixture=[pscustomobject]@{Critical=7L;Analytical=0L;Generation=1L;AdmissionBlocked=$false;RecoveryBlocked=$false;Availability='Available'
    Reads=0;Drains=0;BatchState='Available';Complete=$false;Fault=''}
$read={ [pscustomobject]@{Critical=$fixture.Critical;Analytical=$fixture.Analytical;Generation=$fixture.Generation
    AdmissionBlocked=$fixture.AdmissionBlocked;RecoveryBlocked=$fixture.RecoveryBlocked;Availability=$fixture.Availability} }.GetNewClosure()
$drain={ $fixture.Drains++; $fixture.Analytical=[Math]::Min($fixture.Critical,$fixture.Analytical+3) }.GetNewClosure()
$collect={
    $fixture.Reads++
    if ($fixture.Fault) { throw $fixture.Fault }
    if ($fixture.BatchState -ceq 'Available') { $fixture.Critical++; $fixture.Generation++ }
    [pscustomobject]@{State=$fixture.BatchState;Complete=$fixture.Complete}
}.GetNewClosure()
$ports=@{ReadStatus=$read;Drain=$drain;Collect=$collect}
$r=Invoke-TfiMonitorStep @ports
Assert-Case ($r.State -ceq 'Draining' -and $fixture.Reads -eq 0 -and $r.Backlog -eq 4) 'fila anterior tem prioridade'
$r=Invoke-TfiMonitorStep @ports
Assert-Case ($fixture.Reads -eq 0 -and $r.Backlog -eq 1) 'drenagem limitada por rodada'
$r=Invoke-TfiMonitorStep @ports
Assert-Case ($fixture.Reads -eq 1 -and $r.Critical -eq 8 -and $r.Backlog -eq 0) 'coleta após drenagem e projeção'
$fixture.AdmissionBlocked=$true
$r=Invoke-TfiMonitorStep @ports
Assert-Case ($r.State -ceq 'AdmissionBlocked' -and $fixture.Reads -eq 1 -and $r.DelaySeconds -eq 4) 'contrapressão impede nova leitura'
$fixture.Critical=9
$r=Invoke-TfiMonitorStep @ports -PreviousFailures 1
Assert-Case ($r.Backlog -eq 0 -and $fixture.Reads -eq 1 -and $r.DelaySeconds -eq 8) 'contrapressão permite drenar'
$fixture.RecoveryBlocked=$true
$fixture.Critical=10
$priorDrains=$fixture.Drains
$r=Invoke-TfiMonitorStep @ports
Assert-Case ($r.State -ceq 'RecoveryBlocked' -and $fixture.Drains -eq $priorDrains -and $fixture.Reads -eq 1) 'recuperação bloqueada falha fechada'
$fixture.RecoveryBlocked=$false; $fixture.AdmissionBlocked=$false; $fixture.Analytical=$fixture.Critical
$fixture.BatchState='Unavailable'
$r=Invoke-TfiMonitorStep @ports -PreviousFailures 10 -MaxBackoffSeconds 30
Assert-Case ($r.State -ceq 'Unavailable' -and $r.DelaySeconds -eq 30) 'backoff limitado'
$fixture.BatchState='Completed'; $fixture.Complete=$true
$r=Invoke-TfiMonitorStep @ports -PreviousFailures $r.Failures
Assert-Case ($r.Completed -and $r.Failures -eq 0 -and $r.DelaySeconds -eq 2) 'recuperação e conclusão'
$priorReads=$fixture.Reads
$r=Invoke-TfiMonitorStep @ports -Completed $true
Assert-Case ($r.State -ceq 'Completed' -and $fixture.Reads -eq $priorReads) 'catálogo concluído não recapturado'
$fixture.Fault='TFI_DB_DISK_PRESSURE'
$r=Invoke-TfiMonitorStep @ports
Assert-Case ($r.State -ceq 'AdmissionBlocked') 'pressão entre diagnóstico e commit'
$fixture.Fault='TFI_DB_CURSOR_CHANGED'
$rejected=$false
try { $null=Invoke-TfiMonitorStep @ports } catch { $rejected=$true }
Assert-Case $rejected 'falha de integridade não é retentativa silenciosa'
Write-Host "TFI_M8_MONITOR_OK casos=$count"
