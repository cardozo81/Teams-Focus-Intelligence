#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$paths = @('src/modules/TFI.Contracts/TFI.Contracts.psd1','src/modules/TFI.Contracts/TFI.Contracts.psm1','src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1','src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1','tests/synthetic/Test-TfiSynthetic.ps1')
foreach ($p in $paths) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $p),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Sintaxe reprovada: ' + $p + ' — ' + (($errors | ForEach-Object { $_.ErrorId + ':' + $_.Extent.StartLineNumber }) -join ';')) }
}
Write-Host ('APROVADO: sintaxe — ' + $paths.Count)
$module = Import-Module (Join-Path $root $paths[2]) -Force -PassThru
Import-Module (Join-Path $root $paths[0]) -Force
$script:passed=0
function Assert-Case([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('REPROVADO: ' + $Name) }
    $script:passed++
    Write-Host ('APROVADO: ' + $Name)
}
function New-Config([string[]]$Ids) {
    [pscustomobject]@{CatalogVersion='1.0';InstanceId='demo-01';Seed=17;StartUtc='2026-12-02T12:00:00Z';IntervalSeconds=1;Cycles=1;BurstCount=10;ScenarioIds=$Ids}
}
function Get-Json($Value) { ConvertTo-Json -InputObject $Value -Depth 16 -Compress }
function Read-Sequence($Config,[int]$Size) {
    $list=[Collections.Generic.List[object]]::new()
    $cursor=''
    $outages=0
    for ($i=0;$i -lt 100;$i++) {
        $b=Get-TfiSyntheticBatch -Configuration $Config -Cursor $cursor -BatchSize $Size
        if ($null -ne $b.Error) { throw ('Erro de fonte: ' + $b.Error.Code) }
        if (-not (Test-TfiContract -Contract SourceCapabilities -Value $b.Capabilities).IsValid) { throw 'Capacidade inválida.' }
        if ($b.State -ceq 'Unavailable') {
            if ($b.Events.Count -ne 0 -or $b.Capabilities.Availability -cne 'Unavailable') { throw 'Indisponibilidade inválida.' }
            $outages++
        }
        foreach ($e in $b.Events) {
            if (-not (Test-TfiContract -Contract SourceEvent -Value $e).IsValid) { throw 'Evento inválido.' }
            $list.Add($e)
        }
        if ($b.IsComplete) { return [pscustomobject]@{Events=$list.ToArray();Outages=$outages;Cursor=$b.NextCursor} }
        if ($cursor -ceq $b.NextCursor) { throw 'Cursor não avançou.' }
        $cursor=$b.NextCursor
    }
    throw 'Limite de chamadas excedido.'
}
try {
    Assert-Case 'Exportação explícita' ($module.ExportedFunctions.Count -eq 1 -and $module.ExportedFunctions.ContainsKey('Get-TfiSyntheticBatch'))
    $ids=@(1..25 | ForEach-Object { 'SIM-{0:000}' -f $_ })
    $results=@{}
    foreach ($id in $ids) {
        $s=Read-Sequence (New-Config @($id)) 100
        $expected=1
        if ($id -cin @('SIM-016','SIM-017','SIM-018','SIM-019')) {$expected=2}
        if ($id -ceq 'SIM-022') {$expected=0}
        if ($id -ceq 'SIM-024') {$expected=10}
        $expectedOutages=0
        if ($id -cin @('SIM-022','SIM-023')) {$expectedOutages=1}
        Assert-Case $id ($s.Events.Count -eq $expected -and $s.Outages -eq $expectedOutages)
        $results[$id]=$s
    }
    Assert-Case 'Direção recebida/enviada' ($results['SIM-001'].Events[0].Direction -ceq 'Received' -and $results['SIM-002'].Events[0].Direction -ceq 'Sent')
    Assert-Case 'Conversas grupo/canal' ($results['SIM-003'].Events[0].ConversationKind -ceq 'Group' -and $results['SIM-004'].Events[0].ConversationKind -ceq 'Channel')
    Assert-Case 'Menção formal versus textual' ($results['SIM-005'].Events[0].FormalMention -ceq 'Yes' -and $results['SIM-006'].Events[0].FormalMention -ceq 'No')
    $e=$results['SIM-016'].Events
    Assert-Case 'Edição: identidade, revisão e entrega' ($e[0].EventId -ceq $e[1].EventId -and $e[1].EventRevision -eq 2 -and $e[1].EventKind -ceq 'Edited' -and $e[0].DeliveryId -cne $e[1].DeliveryId)
    $e=$results['SIM-017'].Events
    Assert-Case 'Exclusão sem texto' ($e[0].EventId -ceq $e[1].EventId -and $e[1].EventKind -ceq 'Deleted' -and $null -eq $e[1].Text)
    $e=$results['SIM-018'].Events
    Assert-Case 'Duplicata integral' ((Get-Json $e[0]) -ceq (Get-Json $e[1]))
    $e=$results['SIM-019'].Events
    Assert-Case 'Ordem de entrega diferente da original' ($e[0].OccurredAtUtc -cgt $e[1].OccurredAtUtc -and $e[0].ObservedAtUtc -clt $e[1].ObservedAtUtc)
    Assert-Case 'Horário original desconhecido' ($null -eq $results['SIM-020'].Events[0].OccurredAtUtc)
    Assert-Case 'Conteúdo indisponível' ($null -eq $results['SIM-021'].Events[0].Text -and $results['SIM-021'].Events[0].TextStatus -ceq 'Unavailable')
    Assert-Case 'Rajada simultânea' (@($results['SIM-024'].Events.ObservedAtUtc | Select-Object -Unique).Count -eq 1)
    $u='Gest' + [char]0x00E3 + 'o, aten' + [char]0x00E7 + [char]0x00E3 + 'o, classifica' + [char]0x00E7 + [char]0x00E3 + 'o, a' + [char]0x00E7 + [char]0x00E3 + 'o, ' + [char]0x20AC + ' ' + [char]0x2014 + ' ' + [char]0x6F22 + [char]0x5B57 + ' ' + [char]::ConvertFromUtf32(0x1F600) + '.'
    Assert-Case 'Unicode ordinal' ([string]::Equals($results['SIM-025'].Events[0].Text,$u,[StringComparison]::Ordinal))
    $c=New-Config $ids
    $a=Read-Sequence $c 100
    $b=Read-Sequence $c 1
    Assert-Case 'Determinismo entre tamanhos de lote' ((Get-Json $a) -ceq (Get-Json $b))
    $c.Seed=18
    $b=Read-Sequence $c 100
    Assert-Case 'Semente altera identidade' ($a.Events[0].EventId -cne $b.Events[0].EventId)
    Assert-Case 'Relógio explícito' ($b.Events[0].ObservedAtUtc -ceq $c.StartUtc)
    $c.StartUtc='2026-12-03T12:00:00Z'
    $b=Read-Sequence $c 100
    Assert-Case 'Relógio configurável' ($b.Events[0].ObservedAtUtc -ceq $c.StartUtc)
    $c=New-Config @('SIM-023')
    $a=Get-TfiSyntheticBatch -Configuration $c
    $b=Get-TfiSyntheticBatch -Configuration $c -Cursor $a.NextCursor
    Assert-Case 'Retomada após falha' ($a.State -ceq 'Unavailable' -and $b.State -ceq 'Completed' -and $b.Events.Count -eq 1)
    $end=Get-TfiSyntheticBatch -Configuration $c -Cursor $b.NextCursor
    Assert-Case 'Fim idempotente' ($end.IsComplete -and $end.Events.Count -eq 0 -and $end.NextCursor -ceq $b.NextCursor)
    $c.Seed=19
    $bad=Get-TfiSyntheticBatch -Configuration $c -Cursor $a.NextCursor
    Assert-Case 'Cursor de outra execução rejeitado' ($bad.Error.Code -ceq 'TFI_SYN_CURSOR')
    $bad=Get-TfiSyntheticBatch -Configuration $c -Cursor 'invalid'
    Assert-Case 'Cursor inválido e erro estruturado' ($bad.Error.Code -ceq 'TFI_SYN_CURSOR' -and (Test-TfiContract -Contract ContractError -Value $bad.Error).IsValid)
    $bad=Get-TfiSyntheticBatch -Configuration $c -BatchSize 101
    Assert-Case 'Limite de lote' ($bad.Error.Code -ceq 'TFI_SYN_BATCH')
    $c=New-Config @('SIM-024','SIM-024')
    $c.Cycles=100; $c.BurstCount=100
    $bad=Get-TfiSyntheticBatch -Configuration $c
    Assert-Case 'Limite de volume' ($bad.Error.Code -ceq 'TFI_SYN_VOLUME')
    $c=New-Config @('SIM-999')
    $bad=Get-TfiSyntheticBatch -Configuration $c
    Assert-Case 'Configuração inválida' ($bad.Error.Code -ceq 'TFI_SYN_CONFIG')
    $c=New-Config @('SIM-001')
    $before=Get-Json $c
    $a=Get-TfiSyntheticBatch -Configuration $c
    $a.Events[0].Text='Mutação externa'
    $b=Get-TfiSyntheticBatch -Configuration $c
    Assert-Case 'Sem estado compartilhado ou mutação da configuração' ((Get-Json $c) -ceq $before -and $b.Events[0].Text -cne 'Mutação externa')
    $default=Get-TfiSyntheticBatch -BatchSize 1
    Assert-Case 'Configuração padrão e lote unitário' ($null -eq $default.Error -and $default.Events.Count -eq 1 -and -not $default.IsComplete)
    Write-Host ('STATUS: SIMULADOR APROVADO — ' + $script:passed + ' casos.')
}
finally {
    Remove-Module TFI.Source.Synthetic,TFI.Contracts -ErrorAction SilentlyContinue
}
