#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $root 'tests/engineering/Perf02.Corpus.ps1')
$engines=Import-PerfEngines
$oracle=$engines.Oracle
$subject=$engines.Candidate
$when='2026-12-04T12:00:00Z'
$script:passed=0
function Check([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('FALHA incremental: '+$Name) }
    $script:passed++
    Write-Host ('CASO {0} aprovado: {1}' -f $script:passed,$Name)
}
function Compare-Batch([object[]]$Items,$State,[int]$Max=512,[string]$Code='') {
    $argsMap=@{MetricResults=$Items;StateJson=$State;GeneratedAtUtc=$when;MaxEnvelopes=$Max}
    $expected=& $oracle @argsMap
    $sample=$null
    $actual=& $subject @argsMap -Telemetry ([ref]$sample)
    Assert-PerfEqual $expected $actual
    if ($Code) {
        if ($actual.State -cne 'Error' -or $actual.Error.Code -cne $Code -or $null -ne $sample.StateBytes) { throw ('Erro esperado: '+$Code) }
    } elseif ($actual.State -cne 'Available') { throw ('Lote válido rejeitado: '+$actual.Error.Code) }
    return [pscustomobject]@{Result=$actual;Sample=$sample}
}
function Copy-Envelope($Value) { ConvertFrom-Json (ConvertTo-Json -InputObject $Value -Depth 16 -Compress) }

$corpus=New-PerfCorpus 37
$items=$corpus.Items
$a=$items[0]; $b=$items[1]
$one=Compare-Batch @($a) $null
$json=$one.Result.NextStateJson
Check 'Inicialização fria e bytes do estado' (-not $one.Sample.Warm -and $one.Sample.StateBytes -eq [Text.Encoding]::UTF8.GetByteCount($json))
$view=Compare-Batch @() $json
Check 'Consulta quente sem reconstrução' ($view.Sample.Warm -and $view.Sample.RebuiltEnvelopes -eq 0 -and $view.Result.AcceptedCount -eq 0)
$view.Result.Metrics[0].SourceLineage[0].AdapterId='mutacao'
$view.Result.Metrics[0].ClassificationMethodBreakdown.RulesOnly=999
$view.Result.Metrics[0].LimitationCodes[0]='mutacao'
$immutable=Compare-Batch @() $json
Check 'Mutação de objetos retornados isolada' ($immutable.Sample.Warm -and $immutable.Result.Metrics[0].SourceLineage[0].AdapterId -cne 'mutacao')
$inputCopy=Copy-Envelope $b
$two=Compare-Batch @($inputCopy) $json
$inputCopy.Contributions[0].MetricId='mutacao'
$stable=Compare-Batch @() $two.Result.NextStateJson
Check 'Mutação posterior do envelope de entrada' ($stable.Sample.Warm -and $stable.Result.CurrentMessageCount -eq 2)
$fork=Compare-Batch @() $json
Check 'Retomada de estado anterior reconstrói seus índices' (-not $fork.Sample.Warm -and $fork.Sample.RebuiltEnvelopes -eq 1)
$bad=Copy-Envelope $items[2]
$bad.Contributions[0].ContributionId='id-invalido'
$failed=Compare-Batch @($b,$bad) $json 512 'TFI_CON_CONTRIBUTION'
Check 'Falha tardia após aplicação quente não confirma métricas' ($failed.Sample.Warm -and $null -eq $failed.Result.NextStateJson -and $failed.Result.Metrics.Count -eq 0)
$retry=Compare-Batch @($b) $json
Check 'Recuperação e retentativa do mesmo estado' (-not $retry.Sample.Warm -and $retry.Result.NextStateJson -ceq $two.Result.NextStateJson)
$replay=Compare-Batch @($a,$b) $retry.Result.NextStateJson
Check 'Reenvio integral não acrescenta contribuições' ($replay.Sample.Warm -and $replay.Result.ReplayCount -eq 2 -and $replay.Result.AcceptedCount -eq 0)
$limit=Compare-Batch @() $replay.Result.NextStateJson 1 'TFI_CON_CAPACITY'
Check 'Redução de capacidade também vale no caminho quente' ($limit.Sample.Warm)
$limit=Compare-Batch @($a,$b) $null 1 'TFI_CON_CAPACITY'
Check 'Capacidade após admissão parcial' ($limit.Result.AcceptedCount -eq 0)
$limit=Compare-Batch (@($a)*101) $null 512 'TFI_CON_CAPACITY'
Check 'Limite por chamada' ($limit.Result.Metrics.Count -eq 0)
$altered=$json.Replace('"StateVersion":"1.0"','"StateVersion":"2.0"')
$mut=Compare-Batch @() $altered 512 'TFI_CON_STATE'
Check 'Adulteração de mesmo comprimento' (-not $mut.Sample.Warm -and $altered.Length -eq $json.Length)
$formatted=Compare-Batch @() (' '+$json)
Check 'Estado equivalente em outra representação exige validação integral' (-not $formatted.Sample.Warm -and $formatted.Result.NextStateJson -ceq $json)
$changed=Copy-Envelope $a
$changed.Contributions[0].MetricValue=99
$conflict=Compare-Batch @($changed) $json 512 'TFI_CON_ENVELOPE'
Check 'Identidade de entrega contraditória' ($conflict.Sample.Warm)
$decimal=Copy-Envelope $a
$row=@($decimal.Contributions | Where-Object Unit -ceq 'Ratio')[0]
$row.MetricValue=[decimal]::Parse(([string][int]$row.MetricValue+'.000'),[Globalization.CultureInfo]::InvariantCulture)
$decimalFirst=Compare-Batch @($decimal) $null
$decimalView=Compare-Batch @() $decimalFirst.Result.NextStateJson
Check 'Round-trip de número público aceito pelo contrato' ($decimalView.Result.CurrentMessageCount -eq 1)
$full=Compare-Batch $items $null
Check 'Edições, exclusões, revisões e replay do corpus' ($full.Result.CurrentMessageCount -eq 33 -and $full.Result.DistinctRevisionCount -eq 36 -and $full.Result.ReplayCount -eq 1)
$ratios=@($full.Result.Metrics | Where-Object MetricId -ceq 'REV_EXCLUSIVE_GREETING_RATE')
Check 'Numeradores e denominadores acumulados' (($ratios | Measure-Object MetricNumerator -Sum).Sum -eq 1 -and ($ratios | Measure-Object MetricDenominator -Sum).Sum -eq 35)
Check 'Privacidade e cobertura' ($full.Result.NextStateJson -cnotmatch '"(Text|SnapshotJson|Pattern)":' -and @($full.Result.Metrics | Where-Object { $_.CoverageStatus -cne 'Unknown' -or $_.AiStatus -cne 'Disabled' }).Count -eq 0)

# A correção cruza o dia civil e a configuração. Gerar os IDs da mesma forma
# documentada pelo produtor, sem usar auxiliares privados do ENG-09.
$edit=@($items | Where-Object { $_.StockAction -ceq 'Replace' -and $null -ne $_.PreviousRevision })[0]
$initial=@($items | Where-Object { $_.State -ceq 'Available' -and $_.Contributions[0].EventId -ceq $edit.Contributions[0].EventId -and $_.Contributions[0].EventRevision -eq 1 })[0]
$cross=Copy-Envelope $edit
$catalogModule=Import-Module (Join-Path $root 'src/modules/TFI.Metrics/TFI.Metrics.psd1') -PassThru
$scopes=@{}
foreach ($d in (TFI.Metrics\Get-TfiMetricCatalog).Definitions) { $scopes[$d.Id]=$d.Scope }
$sha=[Security.Cryptography.SHA256]::Create()
try {
    foreach ($r in $cross.Contributions) {
        $r.ConfigurationVersion='cfg-'+('b'*64)
        $r.PeriodStartUtc='2026-12-03T03:00:00.0000000Z'
        $r.PeriodEndUtc='2026-12-04T03:00:00.0000000Z'
        $parts=@($r.CommunicationChannel,$r.SourceMode,$r.InstanceId,$r.SourceAdapterId,$r.SourceAdapterVersion,$r.ClientSurface,
            $r.PolicyVersion,$r.ConfigurationVersion,$r.ChannelProfileVersion,$r.EventId,[string]$r.EventRevision,$scopes[$r.MetricId],$r.MetricId,$r.MetricVersion,$r.PeriodStartUtc,$r.PeriodEndUtc,$r.BusinessTimeZone)
        if ($scopes[$r.MetricId] -ceq 'DeliveryHistory') { $parts+=@($cross.DeliveryId) }
        $encoded=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $parts -Compress))
        $r.ContributionId='mc-'+([BitConverter]::ToString($sha.ComputeHash($encoded))).Replace('-','').ToLowerInvariant()
    }
} finally { $sha.Dispose() }
$before=Compare-Batch @($initial) $null
$moved=Compare-Batch @($cross) $before.Result.NextStateJson
$old=@($moved.Result.Metrics | Where-Object { $_.MetricId -ceq 'CURRENT_EXCLUSIVE_GREETING_RATE' -and $_.ConfigurationVersion -cne $cross.Contributions[0].ConfigurationVersion })
Check 'Correção entre janelas e configurações e grupo retraído' ($moved.Sample.Warm -and $old.Count -eq 1 -and $old[0].Revision -eq 2 -and $old[0].ValueStatus -ceq 'NotApplicable' -and $null -eq $old[0].MetricDenominator)
$delete=@($items | Where-Object StockAction -ceq 'Retract')[0]
$creation=@($items | Where-Object { $_.State -ceq 'Available' -and $_.Contributions[0].EventId -ceq $delete.Contributions[0].EventId -and $_.Contributions[0].EventRevision -eq 1 })[0]
$live=Compare-Batch @($creation) $null
$tomb=Compare-Batch @($delete) $live.Result.NextStateJson
$ancient=Compare-Batch @($creation) $tomb.Result.NextStateJson
Check 'Replay antigo após tombstone' ($ancient.Sample.Warm -and $ancient.Result.CurrentMessageCount -eq 0 -and $ancient.Result.ReplayCount -eq 1)
$many=Compare-Batch (@($creation)*100) $ancient.Result.NextStateJson
Check 'Cem envelopes de replay sem ampliar o estoque' ($many.Sample.Warm -and $many.Result.ReplayCount -eq 100)
$oversize=Compare-Batch @() (' ' * 33554433) 512 'TFI_CON_CAPACITY'
Check 'Estado acima de 32 MiB' ($oversize.Result.Metrics.Count -eq 0)
$tooMany='{"StateVersion":"1.0","CatalogVersion":"1.0","Envelopes":['+(('0,'*512)+'0]}')
$over=Compare-Batch @() $tooMany 512 'TFI_CON_CAPACITY'
Check 'Estado com 513 envelopes é recusado antes da reidratação dos índices' ($over.Sample.RebuiltEnvelopes -eq 0)

# Uma segunda instância física com registro próprio permite variar as dependências
# sem editar arquivos rastreados. A limpeza alcança apenas os arquivos criados aqui.
$tempRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$lab=Join-Path $tempRoot ('TFI-Perf02-'+[guid]::NewGuid().ToString('N'))
function Assert-PerfDirectory([string]$Path) {
    $dir=[IO.DirectoryInfo]::new($Path)
    while ($null -ne $dir) {
        if (-not $dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Raiz temporária indisponível ou redirecionada.' }
        $dir=$dir.Parent
    }
}
Assert-PerfDirectory $tempRoot
$copies=[Collections.Generic.List[string]]::new()
$dirs=[Collections.Generic.List[string]]::new()
try {
    foreach ($relative in '.','src','src/modules','src/modules/TFI.Contracts','src/modules/TFI.Metrics','src/modules/TFI.Consolidation','contracts','contracts/v1') {
        $dir=[IO.Path]::GetFullPath((Join-Path $lab $relative))
        if (Test-Path -LiteralPath $dir) { throw 'Diretório de ensaio preexistente.' }
        $null=[IO.Directory]::CreateDirectory($dir)
        $dirs.Add($dir)
        Assert-PerfDirectory $dir
    }
    $files=@('contracts/v1/registry.json')
    foreach ($name in 'Contracts','Metrics','Consolidation') {
        foreach ($ext in 'psm1','psd1') { $files+="src/modules/TFI.$name/TFI.$name.$ext" }
    }
    foreach ($relative in $files) {
        $dest=Join-Path $lab $relative
        [IO.File]::Copy((Join-Path $root $relative),$dest)
        $copies.Add($dest)
    }
    $second=Import-Module (Join-Path $lab 'src/modules/TFI.Consolidation/TFI.Consolidation.psd1') -PassThru -Force -Scope Local
    $resolve=$second.ExportedCommands['Resolve-TfiConsolidationBatch']
    $sample=$null
    $result=& $resolve -StateJson $full.Result.NextStateJson -GeneratedAtUtc $when -Telemetry ([ref]$sample)
    $baseline=& $oracle -StateJson $full.Result.NextStateJson -GeneratedAtUtc $when
    Assert-PerfEqual $baseline $result
    Check 'Segunda instância inicializa fria' (-not $sample.Warm -and $sample.RebuiltEnvelopes -eq 36)
    $result=& $resolve -StateJson $full.Result.NextStateJson -GeneratedAtUtc $when -Telemetry ([ref]$sample)
    Assert-PerfEqual $baseline $result
    Check 'Segunda instância reutiliza apenas o próprio contexto' $sample.Warm
    $registry=Join-Path $lab 'contracts/v1/registry.json'
    $original=[IO.File]::ReadAllBytes($registry)
    $stamp=[IO.File]::GetLastWriteTimeUtc($registry)
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    $changed=$utf8.GetString($original).Replace('"const": "1.0"','"const": "2.0"')
    if ($utf8.GetByteCount($changed) -ne $original.Length -or $changed -ceq $utf8.GetString($original)) { throw 'Fixture de catálogo divergente.' }
    [IO.File]::WriteAllText($registry,$changed,$utf8)
    [IO.File]::SetLastWriteTimeUtc($registry,$stamp)
    $result=& $resolve -StateJson $full.Result.NextStateJson -GeneratedAtUtc $when -Telemetry ([ref]$sample)
    Check 'Catálogo alterado com tamanho e data preservados' (-not $sample.Warm -and $result.Error.Code -ceq 'TFI_CON_STATE' -and $null -eq $result.NextStateJson)
    [IO.File]::Delete($registry)
    $result=& $resolve -StateJson $json -GeneratedAtUtc $when -Telemetry ([ref]$sample)
    Check 'Catálogo ausente rejeita o estado' (-not $sample.Warm -and $result.Error.Code -ceq 'TFI_CON_STATE')
    [IO.File]::WriteAllBytes($registry,$original)
    $result=& $resolve -StateJson $json -GeneratedAtUtc $when -Telemetry ([ref]$sample)
    Assert-PerfEqual $immutable.Result $result
    Check 'Reconstrução após restaurar dependência' (-not $sample.Warm -and $sample.RebuiltEnvelopes -eq 1)
} finally {
    foreach ($dir in $dirs) { Assert-PerfDirectory $dir }
    foreach ($path in $copies) { [IO.File]::Delete($path) }
    for ($i=$dirs.Count-1;$i -ge 0;$i--) { [IO.Directory]::Delete($dirs[$i],$false) }
}
if ($script:passed -ne 28) { throw 'Contagem incremental divergente.' }
Write-Output ('STATUS: INCREMENTAL APROVADO — {0} casos.' -f $script:passed)
