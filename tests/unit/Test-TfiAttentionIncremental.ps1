#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'tests/engineering/Perf04.Fixtures.ps1')
Import-Perf04Engines
$oracle=Import-Perf04Oracle
$module=Get-Module -Name TFI.Attention
$script:candidate=$module.ExportedCommands['Get-TfiAttentionDecision']
$script:passed=0

function Check([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('REPROVADO: '+$Name) }
    $script:passed++
    Write-Output ('APROVADO: '+$Name)
}

function Compare-Attention($InputData,$State=$null,[int]$Limit=10000) {
    $argsMap=$InputData.Arguments
    $t=$null
    $actual=& $script:candidate @argsMap -StateJson $State -MaxTrackedRevisions $Limit -Telemetry ([ref]$t)
    $expected=& $oracle @argsMap -StateJson $State -MaxTrackedRevisions $Limit
    Assert-Perf04Equal $expected $actual
    return [pscustomobject]@{Result=$actual;Sample=$t}
}

$fixture=New-Perf04Fixture
$one=New-Perf04Input (New-Perf04Event $fixture 'perf04-first') $fixture $null 'perf04-episode'
$first=Compare-Attention $one
Check 'Criação fria e alerta P2 iguais ao oráculo' (-not $first.Sample.Warm -and $first.Result.Attention.Decision -ceq 'Alert' -and $first.Result.Attention.Priority -ceq 'P2')
$state1=$first.Result.NextStateJson
# A cópia devolvida ao chamador não é o índice privado.
$first.Result.Attention.Decision='Suppress'
$first.Result.Attention.EventRevision=99
$two=New-Perf04Input (New-Perf04Event $fixture 'perf04-second') $fixture $one.Ledger 'perf04-episode'
$second=Compare-Attention $two $state1
Check 'Mutação de saída isolada e supressão de alerta P2 quente' ($second.Sample.Warm -and $second.Sample.RecordsRebuilt -eq 0 -and
    $second.Sample.ContractValidations -eq 7 -and $second.Sample.HistoricalValidationsReused -eq 1 -and $second.Sample.EarlierAlertReused -and $second.Result.Attention.ReasonCode -ceq 'RepeatedAttention')
$state2=$second.Result.NextStateJson
$three=New-Perf04Input (New-Perf04Event $fixture 'perf04-third' 1 'Created' 'Ana, favor verificar urgente o exemplo') $fixture $two.Ledger 'perf04-episode'
$third=Compare-Attention $three $state2
Check 'Escalonamento P2 para P1 permitido' ($third.Sample.Warm -and $third.Result.Attention.Decision -ceq 'Alert' -and $third.Result.Attention.Priority -ceq 'P1')
$state3=$third.Result.NextStateJson
$edit=New-Perf04Input (New-Perf04Event $fixture 'perf04-first' 3 'Edited') $fixture $three.Ledger
$edited=Compare-Attention $edit $state3
Check 'Edição com lacuna preserva alerta anterior por identidade' ($edited.Sample.Warm -and $edit.Arguments.IntegrityRecord.Decision.ReasonCode -ceq 'EditedRevisionGap' -and
    $edited.Result.Attention.ReasonCode -ceq 'RepeatedAttention' -and $edited.Sample.EarlierAlertReused)
$state4=$edited.Result.NextStateJson
$delete=New-Perf04Input (New-Perf04Event $fixture 'perf04-first' 4 'Deleted') $fixture $edit.Ledger
$deleted=Compare-Attention $delete $state4
Check 'Exclusão quente sem alerta e com tombstone' ($deleted.Sample.Warm -and $deleted.Result.State -ceq 'Deleted' -and $null -eq $deleted.Result.Attention)
$state5=$deleted.Result.NextStateJson
$replay=New-Perf04Input $one.Arguments.CanonicalEvent $fixture $delete.Ledger
$again=Compare-Attention $replay $state5
Check 'Replay antigo sem decisão nova ou reconstrução' ($again.Sample.Warm -and $again.Sample.RecordsRebuilt -eq 0 -and $again.Result.State -ceq 'Duplicate' -and $again.Result.NextStateJson -ceq $state5)
$stale=New-Perf04Input (New-Perf04Event $fixture 'perf04-first' 2 'Edited') $fixture $edit.Ledger
$outOfOrder=Compare-Attention $stale $state4
Check 'Revisão fora de ordem não cria decisão' (-not $outOfOrder.Sample.Warm -and $outOfOrder.Result.State -ceq 'Inconclusive' -and $outOfOrder.Result.NextStateJson -ceq $state4)
$after=New-Perf04Input (New-Perf04Event $fixture 'perf04-first' 5 'Edited') $fixture $delete.Ledger
$tombstoned=Compare-Attention $after $state5
Check 'Tombstone impede reaplicação' ($tombstoned.Result.State -ceq 'Rejected' -and $tombstoned.Result.NextStateJson -ceq $state5)
$later=New-Perf04Input (New-Perf04Event $fixture 'perf04-later') $fixture $delete.Ledger 'perf04-episode'
$limit=Compare-Attention $later $state5 5
Check 'Limite após leitura quente conserva a confirmação anterior' ($limit.Sample.Warm -and $limit.Result.Error.Code -ceq 'TFI_ATN_LIMIT' -and $null -eq $limit.Result.NextStateJson)
$limit=Compare-Attention $later $state5 4
Check 'Estado acima do limite reduzido falha como no oráculo' ($limit.Result.Error.Code -ceq 'TFI_ATN_STATE')
$invalid=$later.Arguments.Classification.PSObject.Copy()
$invalid.EventId='inconsistent'
$classification=$later.Arguments.Classification
$later.Arguments.Classification=$invalid
$bad=Compare-Attention $later $state5
Check 'Classificação inválida em transação quente não confirma candidato' ($bad.Sample.Warm -and $bad.Result.Error.Code -ceq 'TFI_ATN_LINEAGE' -and $null -eq $bad.Result.NextStateJson)
$later.Arguments.Classification=$classification
$retry=Compare-Attention $later $state5
Check 'Retentativa mantém índice e supressão por P1' ($retry.Sample.Warm -and $retry.Sample.RecordsRebuilt -eq 0 -and $retry.Result.Attention.ReasonCode -ceq 'RepeatedAttention')
$state6=$retry.Result.NextStateJson
$future=New-Perf04Input (New-Perf04Event $fixture 'perf04-future') $fixture $later.Ledger

$bad=Compare-Attention $future ($state6.Replace('"DemandRecommended"','"DeletedRevision"'))
Check 'Adulteração semântica usa caminho frio e falha fechada' (-not $bad.Sample.Warm -and $bad.Result.Error.Code -ceq 'TFI_ATN_STATE' -and $null -eq $bad.Result.NextStateJson)
$changed=ConvertTo-Json -InputObject (ConvertFrom-Json -InputObject $state6) -Depth 8
$formatted=Compare-Attention $future $changed
Check 'Estado externo reformatado passa por validação integral e normalização' (-not $formatted.Sample.Warm -and $formatted.Sample.RecordsRebuilt -eq 6 -and $null -eq $formatted.Result.Error)
$next=New-Perf04Input (New-Perf04Event $fixture 'perf04-after-format') $fixture $future.Ledger
$nextResult=Compare-Attention $next $formatted.Result.NextStateJson
Check 'Estado canônico recém-confirmado admite anexação quente' ($nextResult.Sample.Warm -and $nextResult.Sample.RecordsRebuilt -eq 0)
$fork=Compare-Attention $two $state1
Check 'Retorno a predecessor válido reconstrói sem misturar a cadeia' (-not $fork.Sample.Warm -and $fork.Sample.RecordsRebuilt -eq 1 -and $fork.Result.NextStateJson -ceq $state2)

$alternative=New-Perf04Fixture 'demo-01' $true
$alt=New-Perf04Input (New-Perf04Event $alternative 'perf04-new-config') $alternative $delete.Ledger 'perf04-episode'
$newConfig=Compare-Attention $alt $state5
Check 'Configuração nova revalida histórico e não herda supressão' (-not $newConfig.Sample.Warm -and $newConfig.Sample.RecordsRebuilt -eq 5 -and $newConfig.Result.Attention.Decision -ceq 'Alert')
$otherFixture=New-Perf04Fixture 'perf04-other'
$other=New-Perf04Input (New-Perf04Event $otherFixture 'perf04-first') $otherFixture
$cross=Compare-Attention $other $state1
Check 'Partição distinta não reaproveita nem admite estado cruzado' (-not $cross.Sample.Warm -and $cross.Result.Error.Code -ceq 'TFI_ATN_LINEAGE')
$own=Compare-Attention $other
Check 'Outra instância tem cadeia e alerta próprios' ($own.Result.Attention.Decision -ceq 'Alert' -and $own.Result.Attention.InstanceId -ceq 'perf04-other')

$null=Compare-Attention $one
$contracts=& $module { $script:attentionCache.ContractsModule }
$prior=& $contracts { (Get-Item -LiteralPath 'Function:Get-TfiContractCatalogText').ScriptBlock }
try {
    & $contracts {
        $script:perf04CatalogText=Get-TfiContractCatalogText
        Set-Item -LiteralPath 'Function:script:Get-TfiContractCatalogText' -Value { $script:perf04CatalogText }
    }
    $replayOne=New-Perf04Input $one.Arguments.CanonicalEvent $fixture $one.Ledger
    $newValidator=Compare-Attention $replayOne $state1
    Check 'Troca do validador efetivo refaz prova em replay' (-not $newValidator.Sample.Warm -and $newValidator.Sample.RecordsRebuilt -eq 1)
    $warmReplay=Compare-Attention $replayOne $state1
    Check 'Replay reaproveita prova da leitura fria validada' ($warmReplay.Sample.Warm -and $warmReplay.Result.State -ceq 'Duplicate')
    & $contracts {
        $catalog=ConvertFrom-Json -InputObject $script:perf04CatalogText
        $catalog.'$defs'.AttentionDecision.properties.ReasonCode.maxLength=8
        $script:perf04CatalogText=ConvertTo-Json -InputObject $catalog -Depth 35 -Compress
    }
    $invalidated=Compare-Attention $replayOne $state1
    Check 'Mudança no conteúdo efetivo do catálogo invalida estado quente' (-not $invalidated.Sample.Warm -and $invalidated.Result.Error.Code -ceq 'TFI_ATN_STATE')
} finally {
    & $contracts {
        param($Original)
        Set-Item -LiteralPath 'Function:script:Get-TfiContractCatalogText' -Value $Original
        Remove-Variable -Name perf04CatalogText -Scope Script
    } $prior
}
Remove-Module -ModuleInfo $module
$module=Import-Module (Join-Path $root 'src/modules/TFI.Attention/TFI.Attention.psd1') -PassThru
$script:candidate=$module.ExportedCommands['Get-TfiAttentionDecision']
$cold=Compare-Attention $later $state5
Check 'Reimportação fria recupera o prefixo confirmado e produz bytes idênticos' (-not $cold.Sample.Warm -and $cold.Sample.RecordsRebuilt -eq 5 -and $cold.Result.NextStateJson -ceq $state6)
if ($script:passed -ne 23) { throw ('Contagem inesperada: '+$script:passed) }
Write-Output ('STATUS: PERF04_DIFERENCIAL_OK '+$script:passed)
