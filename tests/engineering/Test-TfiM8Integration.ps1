#requires -Version 5.1
[CmdletBinding()]
param([ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run=[guid]::NewGuid().ToString('N').Substring(0,16))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$name='m8-'+$Run
$start=Join-Path $root 'Start-TFI.ps1'
Import-Module (Join-Path $root 'src/modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
$count=0
function Assert-Case([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw ('TFI_M8_INTEGRATION '+$Label) }
    $script:count++; Write-Host ('APROVADO: '+$Label)
}
$before=[datetime]::UtcNow
$first=& $start -Name $name -FromUtc '2026-12-02T12:00:01Z' -MaxPolls 1
$after=[datetime]::UtcNow
Assert-Case ($first.Polls -eq 1 -and $first.Critical -gt 0 -and $first.Analytical -eq $first.Critical -and $first.Backlog -eq 0) 'primeira rodada com projeção'
Assert-Case ($first.ReportState -cin @('Available','Partial') -and (Test-Path -LiteralPath $first.ReportPath -PathType Leaf)) 'HTML gerado pela composição C1'
$settingsHash=(Get-FileHash -LiteralPath $first.SettingsPath -Algorithm SHA256).Hash
$settingsBytes=[IO.File]::ReadAllBytes($first.SettingsPath)
$templateBytes=[IO.File]::ReadAllBytes((Join-Path $root 'config/monitor.synthetic.example.json'))
Assert-Case ([Convert]::ToBase64String($settingsBytes) -ceq [Convert]::ToBase64String($templateBytes)) 'arquivo UTF-8 sem BOM copiado byte a byte'
$read=Open-TfiPersistence -Name $name -ReadOnly
try {
    $initial=Get-TfiPersistenceState $read 'demo-01'
    Assert-Case ($initial.initial_utc -ceq '2026-12-02T12:00:01.0000000Z') 'CLI chega à configuração efetiva antes da coleta'
    $page=Get-TfiPersistenceIndicators -Store $read -Instance 'demo-01' -SnapshotSummary -PageSize 1
    $stamp=[string]$page.Summary.LastProcessedUtc
    $processed=[datetimeoffset]::ParseExact($stamp,"yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
    Assert-Case ($stamp -cmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{7}Z\z' -and $processed -ge $before -and $processed -le $after) 'processamento persistido em UTC canônico no intervalo da execução'
} finally { Close-TfiPersistence $read }
$firstHash=(Get-FileHash -LiteralPath $first.ReportPath -Algorithm SHA256).Hash
$second=& $start -Name $name -MaxPolls 1 -AcknowledgeSyntheticGap
Assert-Case ($second.Critical -ge $first.Critical -and $second.Analytical -eq $second.Critical) 'retomada no mesmo laboratório'
Assert-Case ((Get-FileHash -LiteralPath $second.SettingsPath -Algorithm SHA256).Hash -ceq $settingsHash) 'parâmetros locais preservados'
$refused=$false
try { $null=& $start -Name $name -FromUtc '2026-12-02T12:00:02Z' -MaxPolls 1 } catch {
    $refused=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_INITIAL_BOUNDARY_IMMUTABLE'
}
Assert-Case $refused 'mudança de início na mesma instância recusada'
# Retomada completa do catálogo em rodadas limitadas, sem usuário/navegador.
$final=& $start -Name $name -MaxPolls 20 -AcknowledgeSyntheticGap
Assert-Case ($final.Completed -and $final.Backlog -eq 0 -and $final.Critical -eq $final.Analytical) 'catálogo finito concluído'
Assert-Case ($final.Critical -eq 36) 'observação anterior ao limite excluída; 36 observações restantes'
Assert-Case ($final.ReportState -ceq 'Available' -and (Get-FileHash -LiteralPath $final.ReportPath -Algorithm SHA256).Hash -cne $firstHash) 'HTML atualizado sem navegador'
$again=& $start -Name $name -MaxPolls 1 -AcknowledgeSyntheticGap
Assert-Case ($again.Completed -and $again.Critical -eq $final.Critical -and $again.Analytical -eq $final.Analytical) 'reinício após conclusão não duplica'
$store=Open-TfiPersistence -Name $name -ReadOnly
try {
    $state=Get-TfiPersistenceState $store 'demo-01'
    Assert-Case ($state.initial_utc -ceq '2026-12-02T12:00:01.0000000Z') 'limite inicial preservado na base'
} finally { Close-TfiPersistence $store }
# Prova negativa exclusivamente no arquivo próprio do laboratório novo, sem alterar o template.
$rejectedBom=$false
try {
    [IO.File]::WriteAllBytes($first.SettingsPath,[byte[]](@(239,187,191)+$settingsBytes))
    try { $null=& $start -Name $name -MaxPolls 1 } catch {
        $rejectedBom=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_SETTINGS_INVALID_READ_TFI_MON_SETTINGS'
    }
} finally {
    [IO.File]::WriteAllBytes($first.SettingsPath,$settingsBytes)
}
Assert-Case ($rejectedBom -and (Get-FileHash -LiteralPath $first.SettingsPath -Algorithm SHA256).Hash -ceq $settingsHash) 'BOM real recusado e configuração original restaurada'
Write-Host "TFI_M8_INTEGRATION_OK casos=$count laboratório=$name"
