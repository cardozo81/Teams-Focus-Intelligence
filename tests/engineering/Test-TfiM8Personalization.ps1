#requires -Version 5.1
[CmdletBinding()]
param([ValidatePattern('\A[a-f0-9]{16}\z')][string]$Run=[guid]::NewGuid().ToString('N').Substring(0,16))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$name='m8-'+$Run
$start=Join-Path $root 'Start-TFI.ps1'
. (Join-Path $root 'src/PersistentSynthetic.ps1')
. (Join-Path $root 'src/MonitorPersonalization.ps1')
$count=0
function Check([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw ('TFI_M8_PERSONALIZATION '+$Label) }
    $script:count++; Write-Host ('APROVADO: '+$Label)
}
function Read-State {
    $read=Open-TfiPersistence -Name $name -ReadOnly
    try { Get-TfiPersistenceState $read 'demo-01' } finally { Close-TfiPersistence $read }
}
function Read-History([string]$Version) {
    $read=Open-TfiPersistence -Name $name -ReadOnly
    try {
        $page=Get-TfiPersistenceIndicators $read 'demo-01' -Metric REV_CLASSIFIED_COUNT -Configuration $Version -PageSize 500
        if ($null -ne $page.NextPage) { throw 'TFI_M8_TEST_PAGE' }
        ConvertTo-Json -InputObject @($page.Rows) -Depth 8 -Compress
    } finally { Close-TfiPersistence $read }
}
$first=& $start -Name $name -MaxPolls 1
Check ($first.Critical -eq 7 -and $first.Analytical -eq 7 -and $first.ReportState -ceq 'Available' -and $first.StopReason -ceq 'PollLimit') 'início e encerramento limitado com relatório'
$general=Join-Path $first.DictionaryPath 'personal.general.json'
$teams=Join-Path $first.DictionaryPath 'personal.teams.json'
$generalTemplate=Join-Path $root 'config/dictionaries/personal.general.example.json'
$teamsTemplate=Join-Path $root 'config/dictionaries/personal.teams.example.json'
Check ((Get-FileHash -LiteralPath $general).Hash -ceq (Get-FileHash -LiteralPath $generalTemplate).Hash -and
    (Get-FileHash -LiteralPath $teams).Hash -ceq (Get-FileHash -LiteralPath $teamsTemplate).Hash) 'camadas pessoais copiadas sem alteração'
$old=$first.ConfigurationVersion
Check ($old -cmatch '\Acfg-[a-f0-9]{64}\z') 'versão efetiva exibida e retornada'
$history=Read-History $old
Check ($history -cne '[]') 'histórico inicial identificado por versão'
$encoding=[Text.UTF8Encoding]::new($false,$true)
$raw=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($general,$encoding))
$raw.Version='personal-m8-test-02'
$raw.Terms[2].Pattern='Projeto Sintético Beta'
[IO.File]::WriteAllText($general,(ConvertTo-Json -InputObject $raw -Depth 8),$encoding)
$edited=[IO.File]::ReadAllBytes($general)
$editedHash=(Get-FileHash -LiteralPath $general).Hash
$second=& $start -Name $name -MaxPolls 1
Check ($second.Critical -eq 14 -and $second.Analytical -eq 14 -and $second.ConfigurationVersion -cne $old -and $second.ReportState -ceq 'Available') 'nova versão aplicada apenas às novas chegadas'
Check ((Get-FileHash -LiteralPath $general).Hash -ceq $editedHash) 'personalização não sobrescrita no reinício'
Check ((Read-History $old) -ceq $history -and (Read-History $second.ConfigurationVersion) -cne '[]') 'histórico antigo preservado e nova versão materializada'
$before=Read-State
$raw.Scope='ProductDefault'
[IO.File]::WriteAllText($general,(ConvertTo-Json -InputObject $raw -Depth 8),$encoding)
$invalidHash=(Get-FileHash -LiteralPath $general).Hash
$rejected=$false
try { $null=& $start -Name $name -MaxPolls 1 } catch {
    $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_CFG_LAYER'
}
$after=Read-State
Check ($rejected -and $before.cursor -ceq $after.cursor -and $before.generation -eq $after.generation -and
    $before.confirmed -eq $after.confirmed -and $before.projected -eq $after.projected) 'camada inválida falha fechada antes de avançar cursor'
Check ((Get-FileHash -LiteralPath $general).Hash -ceq $invalidHash) 'entrada inválida preservada para correção humana'
[IO.File]::WriteAllBytes($general,$edited)
# Exercitar a fronteira já suportada pelo pipeline sem adicionar um modo de falha ao executável de usuário.
$store=Open-TfiPersistence -Name $name
try {
    $layers=Get-TfiMonitorDictionaries $store $name $root
    $now=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
    $session=New-TfiSyntheticPersistenceSession $store -UserGeneral $layers.General -UserChannel $layers.Teams -AsOfUtc $now
    Check ($session.Snapshot.EffectiveConfiguration.ConfigurationVersion -ceq $second.ConfigurationVersion) 'mesma configuração produz mesma versão'
    $fault=$false
    try { $null=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $now -BatchSize 7 -Fault AfterCommit } catch {
        $fault=$_.Exception.GetBaseException().Message -ceq 'TFI_DB_CRITICAL_AFTER_COMMIT'
    }
    $pending=Get-TfiPersistenceState $store 'demo-01'
    Check ($fault -and $pending.confirmed -eq 21 -and $pending.projected -eq 14) 'interrupção após confirmação deixa fila durável'
} finally { Close-TfiPersistence $store }
$recovered=& $start -Name $name -MaxPolls 1
Check ($recovered.Critical -eq 25 -and $recovered.Analytical -eq 25 -and $recovered.Backlog -eq 0 -and
    $recovered.ConfigurationVersion -ceq $second.ConfigurationVersion) 'retomada drena fila e continua sem duplicar'
$store=Open-TfiPersistence -Name $name -ReadOnly
try {
    $c=Get-TfiMonitorShortcut $store $name C
    $d=Get-TfiMonitorShortcut $store $name D
    $r=Get-TfiMonitorShortcut $store $name R
    $h=Get-TfiMonitorShortcut $store $name H
    Check ($c.Directory -ceq $store.Directory -and $d.Directory -ceq $first.DictionaryPath -and
        $h.File -ceq $recovered.ReportPath -and $h.Directory -ceq $r.Directory) 'atalhos resolvem exclusivamente alvos próprios'
} finally { Close-TfiPersistence $store }
Check ($recovered.ReportState -ceq 'Available' -and (Get-FileHash -LiteralPath $general).Hash -ceq $editedHash) 'HTML e personalização preservados após recuperação'
Write-Host "TFI_M8_PERSONALIZATION_OK casos=$count laboratório=$name"
