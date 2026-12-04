#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedTree
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$watch=[Diagnostics.Stopwatch]::StartNew()
trap {
    Write-Host ('FALHA SEM-03H1 linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
    exit 1
}
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess) { throw 'Exige Windows PowerShell Desktop 5.1 x64.' }
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Não executar com elevação.' }
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if ([IO.Path]::GetFullPath((Get-Location).Path) -ine $root) { throw 'Executar na raiz TFI.' }
$git=(Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
function Invoke-SemGit([string[]]$Arguments) {
    $output=@(& $git --no-optional-locks -c core.fsmonitor=false @Arguments)
    if ($LASTEXITCODE -ne 0) { throw 'Conferência Git reprovada.' }
    $output
}
function Assert-Physical([string]$Path) {
    $item=Get-Item -LiteralPath $Path -Force
    while ($null -ne $item) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Caminho redirecionado.' }
        # Get-Item acrescenta PSIsContainer; Parent/Directory podem devolver objetos .NET sem esse membro.
        if ($item -is [IO.DirectoryInfo]) { $item=$item.Parent }
        elseif ($item -is [IO.FileInfo]) { $item=$item.Directory }
        else { throw 'Tipo de caminho físico inesperado.' }
    }
}
function Assert-Workspace {
    if ([string](Invoke-SemGit @('rev-parse','HEAD')) -cne $ExpectedCommit -or
        [string](Invoke-SemGit @('rev-parse','origin/main')) -cne $ExpectedCommit -or
        [string](Invoke-SemGit @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        @(Invoke-SemGit @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0) { throw 'SHA, árvore ou workspace divergente.' }
}
Assert-Physical $root
Assert-Physical (Join-Path $root '.git')
if (-not (Test-Path -LiteralPath (Join-Path $root '.git') -PathType Container) -or
    [IO.Path]::GetFullPath([string](Invoke-SemGit @('rev-parse','--show-toplevel'))) -ine $root -or
    [string](Invoke-SemGit @('symbolic-ref','--short','HEAD')) -cne 'main') { throw 'Checkout inesperado.' }
$origins=@(Invoke-SemGit @('remote','get-url','--all','origin'))
if ($origins.Count -ne 1 -or $origins[0] -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git') { throw 'Origem inesperada.' }
Assert-Workspace
$base='2bf1eeaa153993978afaa0192e8cc11542764a01'
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne 'aada8b5e238cb87642656446eb47e4a4a7715225') { throw 'Árvore base divergente.' }
$allowed=@(
    'CHANGELOG.md',
    'config/dictionaries/product.sem03h1.synthetic.json',
    'docs/engineering/TEST-PLAN.md',
    'docs/engineering/TFI-SEM-03.md',
    'docs/engineering/TFI-SEM-03H1-IMPLEMENTACAO.md',
    'docs/project/PROJECT-STATUS.md',
    'docs/project/ROADMAP.md',
    'src/PersistentSynthetic.ps1',
    'src/modules/TFI.Attention/TFI.Attention.psm1',
    'src/modules/TFI.Classification/TFI.Classification.psm1',
    'src/modules/TFI.Configuration/TFI.Configuration.psm1',
    'src/modules/TFI.Consolidation/TFI.Consolidation.psm1',
    'src/modules/TFI.Insights/TFI.Insights.psm1',
    'src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psm1',
    'src/modules/TFI.Metrics/TFI.Metrics.psm1',
    'src/modules/TFI.Monitoring/TFI.Monitoring.psm1',
    'src/modules/TFI.Persistence/Journal.ps1',
    'src/modules/TFI.Persistence/Projection.ps1',
    'src/modules/TFI.PersistentPipeline/TFI.PersistentPipeline.psm1',
    'src/modules/TFI.Reporting/TFI.Reporting.psm1',
    'src/modules/TFI.Reporting/assets/components.js',
    'src/modules/TFI.Reporting/assets/navigation.js',
    'src/modules/TFI.Reporting/assets/refresh.js',
    'src/modules/TFI.Reporting/assets/shell.html',
    'src/modules/TFI.Reporting/assets/views.js',
    'tests/engineering/Test-TfiSem03H1.ps1',
    'tests/engineering/Test-TfiSem03H1Report.js'
)
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$runner='tests/engineering/Test-TfiSem03H1.ps1'
$corpusPath='tests/fixtures/semantic/protocol-h1.v1.json'
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','Start-TFI.ps1','src','config','contracts','synthetic-data'))+@($runner,$corpusPath,'tests/engineering/Test-TfiSem03H1Report.js','tests/fixtures/semantic/operational.v1.json','tests/fixtures/semantic/imperative.v1.json')
foreach ($relative in $files) {
    $full=Join-Path $root $relative
    Assert-Physical $full
    if ([string](Invoke-SemGit @('hash-object','--no-filters','--',$relative)) -cne [string](Invoke-SemGit @('rev-parse',($ExpectedCommit+':'+$relative)))) { throw ('Bytes divergentes: '+$relative) }
    $bytes=[IO.File]::ReadAllBytes($full)
    $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
    if ($bom -ne ($relative -match '\.ps(1|m1|d1)$')) { throw ('BOM divergente: '+$relative) }
    $offset=if ($bom) { 3 } else { 0 }
    $null=$strictUtf8.GetString($bytes,$offset,$bytes.Length-$offset)
}
$parsers=@($delta | Where-Object { $_ -match '\.ps(1|m1|d1)$' })
foreach ($path in $parsers) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -ne 0) { throw ('Parser focal reprovado: '+$path+' '+$errors[0].Message) }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal={1}' -f $files.Count,$parsers.Count)
function Read-SemJson([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),$strictUtf8))
}
$script:checks=0
function Check([bool]$Ok,[string]$Label) {
    if (-not $Ok) { throw ('TFI_H1_ASSERT '+$Label) }
    $script:checks++
    Write-Host ('APROVADO: '+$Label)
}
foreach ($name in 'Contracts','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention','Metrics','Consolidation','Monitoring','Reporting') {
    Import-Module (Join-Path $root "src/modules/TFI.$name/TFI.$name.psd1") -ErrorAction Stop
}
Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
$sourceConfig=Read-SemJson 'config/synthetic.example.json'
$probe=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration $sourceConfig -BatchSize 1
if ($probe.Error -or $probe.Capabilities.Availability -cne 'Available') { throw 'Fonte sintética indisponível.' }
$cap=$probe.Capabilities
$portCap=ConvertFrom-Json -InputObject (ConvertTo-Json $cap -Depth 8)
$portCap.Availability='Unknown'; $portCap.CoverageStatus='Unknown'; $portCap.LimitationCodes=@()
$port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$portCap}
$sourceTemplate=(Read-SemJson 'contracts/v1/examples/synthetic-contracts.json').SourceEvent
$processed='2026-12-02T13:00:00Z'
function New-H1Fixture([string]$Name,$UserGeneral=$null,$UserChannel=$null,$Product=$null) {
    if ($null -eq $UserGeneral) { $UserGeneral=Read-SemJson 'config/dictionaries/personal.general.example.json' }
    if ($null -eq $UserChannel) { $UserChannel=Read-SemJson 'config/dictionaries/personal.teams.example.json' }
    if ($null -eq $Product) {
        $path=switch -CaseSensitive ($Name) {
            'H1' {'config/dictionaries/product.sem03h1.synthetic.json'}
            'SEM03' {'config/dictionaries/product.sem03.synthetic.json'}
            'SEM02' {'config/dictionaries/product.sem02.synthetic.json'}
            'Default' {'config/dictionaries/product.default.json'}
            default {throw 'Perfil desconhecido.'}
        }
        $Product=Read-SemJson $path
    }
    $settings=@{ApplicationConfiguration=(Read-SemJson 'config/application.example.json')
        ChannelProfile=(Read-SemJson 'config/channel-profiles/teams.synthetic.json')
        ProductDefaults=$Product;ChannelDefaults=(Read-SemJson 'config/dictionaries/teams.default.json')
        UserGeneral=$UserGeneral;UserChannel=$UserChannel;SourcePort=$port;AsOfUtc='2026-12-02T12:00:00Z'}
    $result=Resolve-TfiConfiguration @settings
    if ($result.Error) { throw $result.Error.Code }
    $snap=ConvertFrom-Json -InputObject $result.SnapshotJson
    if ($snap.EffectiveConfiguration.AiEnabled -or $snap.EffectiveConfiguration.RealCollectionEnabled) { throw 'Modo não autorizado.' }
    [pscustomobject]@{Snapshot=$result.SnapshotJson;Configuration=$snap.EffectiveConfiguration.ConfigurationVersion;Product=$Product.Version}
}
function Invoke-H1Case($Case,$Fixture,[string]$Suffix='') {
    $source=$sourceTemplate.PSObject.Copy()
    $source.EventId=$Case.Id+$Suffix; $source.DeliveryId='delivery-'+$source.EventId
    foreach ($field in 'Text','TextStatus','Direction','ConversationKind','FormalMention') { $source.$field=$Case.$field }
    $norm=ConvertTo-TfiCanonicalBatch -SourceEvents @($source) -SourceCapabilities $cap -SnapshotJson $Fixture.Snapshot -ProcessedAtUtc $processed
    if ($norm.Error -or @($norm.Events).Count -ne 1) { throw ('Normalização: '+$Case.Id) }
    $event=$norm.Events[0]
    $integrity=Resolve-TfiIntegrityBatch -CanonicalEvents @($event) -StateJson $null
    if ($integrity.Error -or $integrity.Decisions[0].Decision.Decision -cne 'Accepted') { throw ('Integridade: '+$Case.Id) }
    $i=$integrity.Decisions[0]
    $analysis=Get-TfiMessageAnalysis $event $i $Fixture.Snapshot
    if ($analysis.Error -or $analysis.State -cne 'Available') { throw ('Análise: '+$Case.Id) }
    $a=$analysis.Analysis
    $classified=Get-TfiMessageClassification $a $event $Fixture.Snapshot
    if ($classified.Error -or $classified.State -cne 'Available') { throw ('Classificação: '+$Case.Id) }
    $c=$classified.Classification
    $context=[pscustomobject]@{FocusState=$Case.FocusState;EpisodeId=$null}
    $attention=Get-TfiAttentionDecision $event $i $c $Fixture.Snapshot $context
    if ($attention.Error -or $attention.State -cne 'Available') { throw ('Atenção: '+$Case.Id) }
    $n=$attention.Attention
    $metric=Get-TfiMetricContributions $event $i $a $c $n $Fixture.Snapshot
    if ($metric.Error -or $metric.State -cne 'Available') { throw ('Métricas: '+$Case.Id+' '+$metric.Error.Code) }
    if ($c.AiStatus -cne 'Disabled' -or $c.Responsibility -cne 'Unknown' -or $c.Priority -ceq 'P0' -or
        ($n.Decision -ceq 'Alert' -and ($event.Direction -cne 'Received' -or $event.TextStatus -cne 'Known'))) { throw ('Invariante: '+$Case.Id) }
    [pscustomobject]@{Event=$event;Integrity=$i;Analysis=$a;Classification=$c;Attention=$n;Metric=$metric;Context=$context}
}
$corpus=Read-SemJson $corpusPath
Check ($corpus.Version -ceq 'sem03h1-protocol-1.0' -and $corpus.Cases.Count -eq 44 -and @($corpus.Cases.Id | Sort-Object -Unique).Count -eq 44) 'identidade do corpus fixado'
$profiles=@{H1=(New-H1Fixture H1);SEM03=(New-H1Fixture SEM03);SEM02=(New-H1Fixture SEM02);Default=(New-H1Fixture Default)}
Check ($profiles.Default.Configuration -ceq 'cfg-6fae402c12ea40cbcba5306812601e07e7938cd5154a3941c2bcf1eb38f136f0' -and
    $profiles.SEM02.Configuration -ceq 'cfg-23e8fc515932ba93dcd2f2d8159cfcc93c10fc1e5ed4f740bd31f47141582471' -and
    @($profiles.Values.Configuration | Sort-Object -Unique).Count -eq 4) 'snapshots legados e H1 distintos'
$settings=Read-SemJson 'config/monitor.synthetic.example.json'
Check ((ConvertTo-TfiMonitorSettings $settings).ProductProfile -ceq 'product-01') 'padrão preservado'
$settings.ProductProfile='sem03h1-product-1.0'
Check ((ConvertTo-TfiMonitorSettings $settings).ProductProfile -ceq 'sem03h1-product-1.0') 'perfil opt-in'
$settings.ProductProfile='sem03h1-product-9.9'
$rejected=$false
try { $null=ConvertTo-TfiMonitorSettings $settings } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_SETTINGS' }
Check $rejected 'perfil desconhecido recusado'
$results=@{}; $cost=[Collections.Generic.List[double]]::new(); $pairedH1=@{}; $pairedLegacy=@{}
foreach ($case in $corpus.Cases) {
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $result=Invoke-H1Case $case $profiles.H1
    $sw.Stop(); $cost.Add($sw.Elapsed.TotalMilliseconds)
    if ($case.Id -cin @('H1-001','H1-005','H1-007','H1-012')) { $pairedH1[$case.Id]=$sw.Elapsed.TotalMilliseconds }
    $c=$result.Classification; $a=$result.Analysis; $n=$result.Attention; $m=$result.Metric
    Check ($c.PrimaryCategory -ceq $case.ExpectedCategory -and $c.Priority -ceq $case.ExpectedPriority -and $c.ActionRequired -ceq $case.ExpectedAction -and
        $c.ClassificationVersion -ceq $case.ExpectedVersion -and $a.DemandSignal -ceq $case.ExpectedDemandSignal -and
        $n.Decision -ceq $case.ExpectedDecision -and $n.ReasonCode -ceq $case.ExpectedReason -and
        $m.ClassificationVersion -ceq '1.1' -and $m.PrimaryCategory -ceq $c.PrimaryCategory) $case.Id
    $results[$case.Id]=$result
    Write-Output ('SEM03H1_CASE '+(ConvertTo-Json -Compress ([ordered]@{Id=$case.Id;Category=$c.PrimaryCategory;Priority=$c.Priority;Decision=$n.Decision;Reason=$n.ReasonCode;Method=$c.ClassificationVersion})))
}
# Apenas controles de perfis históricos e dos contrastes SEM03G mais relevantes ao delta.
foreach ($profile in 'Default','SEM02','SEM03') {
    foreach ($id in 'H1-001','H1-005','H1-007','H1-012') {
        $case=$corpus.Cases | Where-Object Id -CEQ $id
        $sw=[Diagnostics.Stopwatch]::StartNew()
        $old=Invoke-H1Case $case $profiles[$profile] ('-'+$profile)
        $sw.Stop()
        if ($profile -ceq 'SEM03') { $pairedLegacy[$id]=$sw.Elapsed.TotalMilliseconds }
        $expected=if ($id -ceq 'H1-012') {'OperationalDemand'} else {'Inconclusive'}
        Check ($old.Classification.ClassificationVersion -ceq '1.0' -and $old.Classification.PrimaryCategory -ceq $expected -and
            $null -eq $old.Metric.PSObject.Properties['ClassificationVersion']) ('compatibilidade '+$profile+' '+$id)
        if ($profile -ceq 'SEM03' -and $id -ceq 'H1-012') { $legacyEnvelope=$old.Metric }
    }
}
$archived=Read-SemJson 'tests/fixtures/semantic/imperative.v1.json'
foreach ($id in 'IMP-001','IMP-008','IMP-009','IMP-011','IMP-013','IMP-014') {
    $case=$archived.Cases | Where-Object Id -CEQ $id
    $new=Invoke-H1Case $case $profiles.H1
    Check ($new.Classification.PrimaryCategory -ceq $case.ExpectedCategory -and $new.Classification.Priority -ceq $case.ExpectedPriority -and
        $new.Attention.Decision -ceq $case.ExpectedDecision) ('regressão focal SEM03G '+$id)
}
$general=Read-SemJson 'config/dictionaries/personal.general.example.json'
$teams=Read-SemJson 'config/dictionaries/personal.teams.example.json'
$general.Version='h1-general-test'
$general.Terms+=@([pscustomobject]@{Id='thanks-obrigado';Category='Thanks';Mode='Phrase';Pattern='valeu';IgnoreCase=$true;IgnoreAccents=$false;IgnorePunctuation=$true;Enabled=$true})
$teams.Version='h1-teams-test'
$teams.RemoveTermIds+=@('thanks-obrigado')
$teams.Terms+=@([pscustomobject]@{Id='h1-ack-entendido';Category='Acknowledgment';Mode='Phrase';Pattern='entendido';IgnoreCase=$true;IgnoreAccents=$false;IgnorePunctuation=$true;Enabled=$false})
$teams.Terms+=@([pscustomobject]@{Id='h1-thanks-channel';Category='Thanks';Mode='Phrase';Pattern='grato';IgnoreCase=$true;IgnoreAccents=$false;IgnorePunctuation=$true;Enabled=$true})
$personal=New-H1Fixture H1 $general $teams
$case=($corpus.Cases | Where-Object Id -CEQ 'H1-001').PSObject.Copy()
foreach ($pair in @(@('Obrigado!','Inconclusive'),@('Valeu!','Inconclusive'),@('Grato!','ExclusiveThanks'),@('Entendido.','Inconclusive'))) {
    $case.Text=$pair[0]
    $x=Invoke-H1Case $case $personal '-personal'
    Check ($x.Classification.PrimaryCategory -ceq $pair[1]) ('personalização '+$pair[1])
}
$bad=Read-SemJson 'config/dictionaries/product.sem03h1.synthetic.json'
$bad.Rules[-1].AllOf=@('AcknowledgmentDetected')
$rejected=$false
try { $null=New-H1Fixture H1 -Product $bad } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_CFG_LAYER' }
Check $rejected 'regra protocolar sem prova recusada'
$sample=$results['H1-001']
$badClass=$sample.Classification.PSObject.Copy(); $badClass.ClassificationVersion='1.0'
Check ($null -ne (Get-TfiAttentionDecision $sample.Event $sample.Integrity $badClass $profiles.H1.Snapshot $sample.Context).Error) 'atenção recusa método incompatível'
Check ($null -ne (Get-TfiMetricContributions $sample.Event $sample.Integrity $sample.Analysis $badClass $sample.Attention $profiles.H1.Snapshot).Error) 'métricas recusam método incompatível'
$catalog=Get-TfiMetricCatalog
Check ($catalog.CatalogVersion -ceq '1.0' -and $catalog.Definitions.Count -eq 76) 'catálogo preservado'
$initial=Resolve-TfiConsolidationBatch -MetricResults @($legacyEnvelope) -GeneratedAtUtc $processed
Check ($null -eq $initial.Error -and (ConvertFrom-Json $initial.NextStateJson).StateVersion -ceq '1.0') 'estado convencional legado'
$items=@($results['H1-001'].Metric,$results['H1-005'].Metric,$results['H1-007'].Metric,$results['H1-012'].Metric,$results['H1-020'].Metric)
$con=Resolve-TfiConsolidationBatch -MetricResults $items -StateJson $initial.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $con.Error -and (ConvertFrom-Json $con.NextStateJson).StateVersion -ceq '1.1') 'estado convencional misto'
Check (@($con.Metrics | Where-Object {$_.ConfigurationVersion -ceq $profiles.H1.Configuration -and $_.ClassificationVersion -cne '1.1'}).Count -eq 0 -and
    @($con.Metrics | Where-Object {$_.ConfigurationVersion -ceq $profiles.SEM03.Configuration -and $_.ClassificationVersion -cne '1.0'}).Count -eq 0) 'linhagem consolidada por configuração'
$tot=@($con.Metrics | Where-Object {$_.ConfigurationVersion -ceq $profiles.H1.Configuration -and $_.MetricId -ceq 'REV_CLASSIFIED_COUNT'})
Check ($tot.Count -eq 1 -and $tot[0].MetricValue -eq 5) 'população classificada convencional'
$replay=Resolve-TfiConsolidationBatch -MetricResults @($items[0]) -StateJson $con.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $replay.Error -and $replay.ReplayCount -eq 1 -and $replay.NextStateJson -ceq $con.NextStateJson) 'replay convencional idempotente'
Remove-Module TFI.Consolidation -ErrorAction Stop
Import-Module (Join-Path $root 'src/modules/TFI.Consolidation/TFI.Consolidation.psd1') -ErrorAction Stop
$cold=Get-TfiConsolidatedMetrics -StateJson $con.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $cold.Error -and (ConvertTo-Json -InputObject $cold.Metrics -Depth 12 -Compress) -ceq (ConvertTo-Json -InputObject $con.Metrics -Depth 12 -Compress)) 'reidratação fria equivalente'
$badEnvelope=$items[0].PSObject.Copy();$badEnvelope.ClassificationVersion='1.2'
Check ($null -ne (Resolve-TfiConsolidationBatch -MetricResults @($badEnvelope) -GeneratedAtUtc $processed).Error) 'versão de envelope desconhecida recusada'
# Laboratório novo, eventos exclusivamente fictícios, cursor real da porta sintética injetada.
. (Join-Path $root 'src/PersistentSynthetic.ps1')
. (Join-Path $root 'src/ReportingSynthetic.ps1')
function New-H1Source([string]$Id,[int]$Revision,[string]$Kind,$Text,[int]$Second) {
    $e=$sourceTemplate.PSObject.Copy()
    $e.EventId=$Id; $e.EventRevision=$Revision; $e.DeliveryId='delivery-'+$Id+'-'+$Revision
    $e.EventKind=$Kind; $e.Text=$Text; $e.TextStatus=if ($null -eq $Text) {'Unavailable'} else {'Known'}
    $e.ObservedAtUtc=('2026-12-02T12:00:{0:00}Z' -f $Second)
    $e.OccurredAtUtc=$e.ObservedAtUtc
    return $e
}
$events=@(
    (New-H1Source 'h1-lab-old' 1 Created 'Bom dia!' 1),
    (New-H1Source 'h1-lab-thanks' 1 Created 'Obrigado!' 2),
    (New-H1Source 'h1-lab-farewell' 1 Created 'Até amanhã!' 3),
    (New-H1Source 'h1-lab-ack' 1 Created 'Entendido.' 4),
    (New-H1Source 'h1-lab-thanks' 2 Edited 'Entendido.' 5),
    (New-H1Source 'h1-lab-farewell' 2 Deleted $null 6),
    (New-H1Source 'h1-lab-rollback' 1 Created 'Obrigado!' 7)
)
$reader={
    param($cursor,$size)
    $at=if ($cursor -eq '') {0} else {[int]$cursor.Substring(10)}
    $n=[Math]::Min($size,$events.Count-$at)
    $batch=@(for ($i=0;$i -lt $n;$i++) { $events[$at+$i].PSObject.Copy() })
    $next=$at+$n; $done=$next -eq $events.Count
    [pscustomobject]@{State=if ($done) {'Completed'} else {'Available'};Capabilities=$cap;Events=$batch;NextCursor=('h1-cursor-'+$next);IsComplete=$done;Error=$null}
}.GetNewClosure()
$lab='sem03h1-'+[guid]::NewGuid().ToString('N').Substring(0,16)
function Sql-H1($Store,[string]$Sql,[string]$Mode='Scalar',[hashtable]$Params=@{}) { $Store.Connection.Execute($Sql,$Params,$Mode,$null) }
function Count-H1($Store,[string]$Version,[string]$Metric,[string]$Category='') {
    $query=@{Store=$Store;Instance='demo-01';Metric=$Metric;Configuration=$Version;PageSize=500}
    if ($Category) { $query.Category=$Category }
    $page=Get-TfiPersistenceIndicators @query
    if ($page.NextPage -or @($page.Rows | Where-Object value_status -CNE 'Observed').Count -gt 0) { throw 'Indicador indisponível.' }
    $sum=0L; foreach ($r in $page.Rows) { $sum+=[long]$r.metric_numerator }
    return $sum
}
$store=Open-TfiPersistence -Name $lab -Create
try {
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader
    $first=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 1
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    $oldVersion=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    Check ($first.Confirmed -eq 1 -and (Count-H1 $store $oldVersion 'REV_CLASSIFIED_COUNT' 'ExclusiveGreeting') -eq 1) 'prefixo legado durável'
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h1-product-1.0'
    $newVersion=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    $second=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 3
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    Check ($second.Confirmed -eq 4 -and $newVersion -cne $oldVersion -and (Count-H1 $store $newVersion 'REV_CLASSIFIED_COUNT') -eq 3) 'três protocolos persistidos'
    foreach ($category in 'ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment') {
        Check ((Count-H1 $store $newVersion 'REV_CLASSIFIED_COUNT' $category) -eq 1 -and (Count-H1 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' $category) -eq 1) ('revisão e estoque '+$category)
    }
} finally { Close-TfiPersistence $store }
$store=Open-TfiPersistence -Name $lab
try {
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h1-product-1.0'
    $third=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 2
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    Check ($third.Confirmed -eq 6 -and (Count-H1 $store $newVersion 'REV_CLASSIFIED_COUNT') -eq 4 -and
        (Count-H1 $store $newVersion 'CURRENT_CLASSIFIED_COUNT') -eq 2 -and
        (Count-H1 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' 'ExclusiveThanks') -eq 0 -and
        (Count-H1 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' 'ExclusiveFarewell') -eq 0 -and
        (Count-H1 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' 'SimpleAcknowledgment') -eq 2) 'retomada, edição e exclusão preservam história e estoque'
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader
    $fourth=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 1
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    Check ($fourth.Complete -and $fourth.Confirmed -eq 7 -and (Count-H1 $store $oldVersion 'REV_CLASSIFIED_COUNT' 'ExclusiveGreeting') -eq 1 -and
        (Count-H1 $store $oldVersion 'REV_CLASSIFIED_COUNT' 'Inconclusive') -eq 1 -and (Count-H1 $store $newVersion 'REV_CLASSIFIED_COUNT') -eq 4) 'rollback prospectivo e histórico H1 preservado'
    $front=Get-TfiPersistenceState $store 'demo-01'
    Check ($front.confirmed -eq 7 -and $front.projected -eq 7 -and (Sql-H1 $store 'PRAGMA integrity_check') -ceq 'ok') 'integridade e fila zero'
    Check ((Sql-H1 $store "SELECT count(*) FROM derived WHERE classification_version='1.1'") -eq 4 -and
        (Sql-H1 $store "SELECT count(*) FROM derived WHERE classification_version='1.0'") -eq 2) 'linhagem das revisões duráveis'
    $insights=Get-TfiSyntheticInsights $store 'demo-01'
    Check ($insights.State -ceq 'Available' -and $insights.ClassificationVersions.Count -eq 2 -and
        @($insights.ClassificationVersions | Where-Object {$_.Configuration -ceq $newVersion -and $_.ClassificationVersion -ceq '1.1'}).Count -eq 1) 'linhagem disponível para HTML'
    $html=ConvertTo-TfiReportHtml $insights -RefreshSeconds 10
    Check ($html.Contains('Agradecimento exclusivo') -and $html.Contains('Despedida exclusiva') -and $html.Contains('Confirmação simples') -and $html.Contains('id="cfg"')) 'HTML integrado com composição e filtro'
    $payload=[regex]::Match($html,'(?s)<script[^>]+id="model"[^>]*>(.*?)</script>')
    Check $payload.Success 'modelo JSON presente no relatório'
    $model=ConvertFrom-Json -InputObject $payload.Groups[1].Value
    Check (@($model.ClassificationVersions).Count -eq 2 -and @($model.Detail | Where-Object {$_.Metric -ceq 'REV_CLASSIFIED_COUNT' -and $_.Category -ceq 'ExclusiveThanks' -and $_.Numerator -eq 1}).Count -eq 1) 'modelo preserva dimensão primária sem texto'
} finally { Close-TfiPersistence $store }
foreach ($id in @('H1-001','H1-005','H1-007','H1-012')) {
    Write-Output ('SEM03H1_COST_PAIR id={0}; H1_ms={1}; SEM03_ms={2}' -f $id,$pairedH1[$id],$pairedLegacy[$id])
}
Write-Output ('SEM03H1_COST_DB legado_ms={0}; H1_tres_ms={1}; H1_correcoes_ms={2}; rollback_ms={3}' -f $first.CriticalMs,$second.CriticalMs,$third.CriticalMs,$fourth.CriticalMs)
$sorted=@($cost | Sort-Object)
Write-Output ('SEM03H1_COST amostras={0}; P95_ms={1}; max_ms={2}' -f $sorted.Count,$sorted[[Math]::Ceiling($sorted.Count*0.95)-1],$sorted[-1])
$node=Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($node) {
    & $node.Source (Join-Path $root 'tests/engineering/Test-TfiSem03H1Report.js')
    if ($LASTEXITCODE -ne 0) { throw 'Teste JS reprovado.' }
} else { Write-Output 'SEM03H1_JS_NAO_EXECUTADO node.exe indisponível; evidência JS separada requerida' }
Assert-Workspace
Write-Output ('SEM03H1_OK corpus=44; integracao=7; checks='+$script:checks+'; duracao_ms='+$watch.ElapsedMilliseconds+'; workspace=preservado; laboratório sintético='+$lab)
