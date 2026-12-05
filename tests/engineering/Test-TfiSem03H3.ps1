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
    Write-Host ('FALHA SEM-03H3 linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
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
$base='6c05a5240e28707778936b3db91fe49a2ce4ba35'
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne 'c3bec5ce58bcf4bb43097a4e9f226a3af060a55d') { throw 'Árvore base divergente.' }
$allowed=@(
    'AGENTS.md',
    'CHANGELOG.md',
    'config/dictionaries/product.sem03h3.synthetic.json',
    'docs/engineering/TEST-PLAN.md',
    'docs/engineering/TFI-SEM-03.md',
    'docs/engineering/TFI-SEM-03H3-CONTRATO.md',
    'docs/engineering/TFI-SEM-03H3-IMPLEMENTACAO.md',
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
    'tests/engineering/Test-TfiSem03H3.ps1',
    'tests/engineering/Test-TfiSem03H3Report.js',
    'tests/fixtures/semantic/residual-h3.v1.json'
)
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$runner='tests/engineering/Test-TfiSem03H3.ps1'
$corpusPath='tests/fixtures/semantic/residual-h3.v1.json'
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','Start-TFI.ps1','src','config','contracts','synthetic-data'))+@($runner,$corpusPath,'tests/engineering/Test-TfiSem03H3Report.js','tests/engineering/Test-TfiSem03H2Report.js','tests/fixtures/semantic/protocol-h1.v1.json','tests/fixtures/semantic/demand-h2.v1.json')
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
    if (-not $Ok) { throw ('TFI_H3_ASSERT '+$Label) }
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
function New-H3Fixture([string]$Name,$UserGeneral=$null,$UserChannel=$null,$Product=$null) {
    if ($null -eq $UserGeneral) { $UserGeneral=Read-SemJson 'config/dictionaries/personal.general.example.json' }
    if ($null -eq $UserChannel) { $UserChannel=Read-SemJson 'config/dictionaries/personal.teams.example.json' }
    if ($null -eq $Product) {
        $path=switch -CaseSensitive ($Name) {
            'H3' {'config/dictionaries/product.sem03h3.synthetic.json'}
            'H2' {'config/dictionaries/product.sem03h2.synthetic.json'}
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
function Invoke-H3Case($Case,$Fixture,[string]$Suffix='') {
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
Check ($corpus.Version -ceq 'sem03h3-residual-1.0' -and $corpus.Cases.Count -eq 47 -and @($corpus.Cases.Id | Sort-Object -Unique).Count -eq 47) 'identidade do corpus H3 fixado'
$profiles=@{H3=(New-H3Fixture H3);H2=(New-H3Fixture H2);H1=(New-H3Fixture H1);SEM03=(New-H3Fixture SEM03);Default=(New-H3Fixture Default)}
Check ($profiles.Default.Configuration -ceq 'cfg-6fae402c12ea40cbcba5306812601e07e7938cd5154a3941c2bcf1eb38f136f0' -and @($profiles.Values.Configuration | Sort-Object -Unique).Count -eq 5) 'snapshots distintos, padrão preservado'
$settings=Read-SemJson 'config/monitor.synthetic.example.json'
Check ((ConvertTo-TfiMonitorSettings $settings).ProductProfile -ceq 'product-01') 'padrão preservado'
$settings.ProductProfile='sem03h3-product-1.0'
Check ((ConvertTo-TfiMonitorSettings $settings).ProductProfile -ceq 'sem03h3-product-1.0') 'H3 opt-in'
$settings.ProductProfile='sem03h3-product-9.9'
$rejected=$false
try { $null=ConvertTo-TfiMonitorSettings $settings } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_SETTINGS' }
Check $rejected 'perfil desconhecido recusado'
$results=@{}; $cost=[Collections.Generic.List[double]]::new()
foreach ($case in $corpus.Cases) {
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $result=Invoke-H3Case $case $profiles.H3
    $sw.Stop(); $cost.Add($sw.Elapsed.TotalMilliseconds)
    $c=$result.Classification; $a=$result.Analysis; $n=$result.Attention; $m=$result.Metric
    Check ($c.PrimaryCategory -ceq $case.ExpectedCategory -and $c.Priority -ceq $case.ExpectedPriority -and $c.ActionRequired -ceq $case.ExpectedAction -and
        $c.ClassificationVersion -ceq $case.ExpectedVersion -and $a.DemandSignal -ceq $case.ExpectedDemandSignal -and
        $n.Decision -ceq $case.ExpectedDecision -and $n.ReasonCode -ceq $case.ExpectedReason -and
        $m.ClassificationVersion -ceq '1.3' -and $m.PrimaryCategory -ceq $c.PrimaryCategory) $case.Id
    $results[$case.Id]=$result
    Write-Output ('SEM03H3_CASE '+(ConvertTo-Json -Compress ([ordered]@{Id=$case.Id;Category=$c.PrimaryCategory;Priority=$c.Priority;Decision=$n.Decision;Reason=$n.ReasonCode;Method=$c.ClassificationVersion;Demand=$a.DemandSignal})))
    if ($c.PrimaryCategory -cin @('Informational','Mixed','Social','NonWork')) {
        Check (($c.PrimaryCategory+'Proven') -cin $a.EvidenceCodes -and ($c.PrimaryCategory+'Proven') -cin $c.ReasonCodes -and $a.DemandSignal -ceq 'Unknown') ('prova de forma '+$case.Id)
    }
}
foreach ($id in @('H3-001','H3-002','H3-003','H3-004','H3-013')) {
    Check ('IndependentDemandProven' -cin $results[$id].Analysis.EvidenceCodes -and $results[$id].Classification.Urgency -ceq 'Unknown') ('prova independente '+$id)
}
Check ('UrgencyDetected' -cin $results['H3-013'].Analysis.EvidenceCodes -and $results['H3-013'].Classification.Priority -ceq 'P2') 'urgência lexical opcional não eleva prioridade'
# Controles afetados: só contrastes selecionados de H2 e H1, sem repetição integral.
$h2=Read-SemJson 'tests/fixtures/semantic/demand-h2.v1.json'
$legacy=@{}
foreach ($id in @('H2-033','H2-022','H2-001','H2-002','H2-026','H2-030')) {
    $case=$h2.Cases | Where-Object Id -CEQ $id
    $x=Invoke-H3Case $case $profiles.H2 '-legacy'
    Check ($x.Classification.PrimaryCategory -ceq $case.ExpectedCategory -and $x.Classification.Priority -ceq $case.ExpectedPriority -and
        $x.Attention.Decision -ceq $case.ExpectedDecision -and $x.Classification.ClassificationVersion -ceq '1.2') ('H2 histórico '+$id)
    $legacy[$id]=$x
    if ($id -ceq 'H2-033') { continue }
    $y=Invoke-H3Case $case $profiles.H3 '-new'
    Check ($y.Classification.PrimaryCategory -ceq $case.ExpectedCategory -and $y.Classification.Priority -ceq $case.ExpectedPriority -and $y.Attention.Decision -ceq $case.ExpectedDecision) ('H2 focal '+$id)
}
$h1=Read-SemJson 'tests/fixtures/semantic/protocol-h1.v1.json'
foreach ($id in @('H1-005','H1-007','H1-015','H1-016','H1-017','H1-018','H1-026','H1-041')) {
    $case=$h1.Cases | Where-Object Id -CEQ $id
    $x=Invoke-H3Case $case $profiles.H3 '-h3'
    Check ($x.Classification.PrimaryCategory -ceq $case.ExpectedCategory -and $x.Classification.Priority -ceq $case.ExpectedPriority -and
        $x.Attention.Decision -ceq $case.ExpectedDecision -and $x.Classification.ClassificationVersion -ceq '1.3') ('H1 focal '+$id)
}
$case=$corpus.Cases | Where-Object Id -CEQ 'H3-037'
$older=Invoke-H3Case $case $profiles.H1 '-h1'
Check ($older.Classification.PrimaryCategory -ceq 'ExclusiveThanks' -and $older.Classification.ClassificationVersion -ceq '1.1') 'H1 envelope 1.1'
$case=$corpus.Cases | Where-Object Id -CEQ 'H3-016'
$old=Invoke-H3Case $case $profiles.SEM03 '-sem03'
Check ($old.Classification.PrimaryCategory -ceq 'OperationalDemand' -and $old.Classification.ClassificationVersion -ceq '1.0' -and $null -eq $old.Metric.PSObject.Properties['ClassificationVersion']) 'envelope legado 1.0'
$general=Read-SemJson 'config/dictionaries/personal.general.example.json'
$teams=Read-SemJson 'config/dictionaries/personal.teams.example.json'
$general.Version='h3-personal-test'
$personalTerm=[pscustomobject]@{Id='h3-personal-test-01';Category='NonWork';Mode='Exact';Pattern='assunto pessoal: almoço de família';IgnoreCase=$true;IgnoreAccents=$false;IgnorePunctuation=$false;Enabled=$true}
$general.Terms+=@($personalTerm)
$custom=New-H3Fixture H3 $general $teams
$case=$corpus.Cases | Where-Object Id -CEQ 'H3-036'
$nonwork=Invoke-H3Case $case $custom '-personal'
Check ($nonwork.Classification.PrimaryCategory -ceq 'NonWork' -and $nonwork.Classification.Priority -ceq 'PX' -and $nonwork.Analysis.DemandSignal -ceq 'Unknown' -and $nonwork.Attention.Decision -ceq 'Inconclusive' -and 'NonWorkProven' -cin $nonwork.Analysis.EvidenceCodes) 'NonWork exige declaração pessoal e não suprime'
$rejected=$false
try { $null=New-H3Fixture H2 $general $teams } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_CFG_LAYER' }
Check $rejected 'categoria de termo nova recusada no perfil legado'
$teams.Version='h3-channel-test'
$teams.RemoveTermIds+=@('h3-info-01','demand-favor','h3-personal-test-01')
$removed=New-H3Fixture H3 $general $teams
foreach ($id in @('H3-018','H3-001','H3-026','H3-036')) {
    $case=$corpus.Cases | Where-Object Id -CEQ $id
    $x=Invoke-H3Case $case $removed '-removed'
    Check ($x.Classification.PrimaryCategory -ceq 'Inconclusive') ('remoção por canal '+$id)
}
$badProduct=Read-SemJson 'config/dictionaries/product.sem03h3.synthetic.json'
$badProduct.Rules[-1].AllOf=@('ThanksDetected')
$rejected=$false
try { $null=New-H3Fixture H3 -Product $badProduct } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_CFG_LAYER' }
Check $rejected 'regra sem prova recusada'
$sample=$results['H3-018']
$badClass=$sample.Classification.PSObject.Copy(); $badClass.ClassificationVersion='1.2'
Check ($null -ne (Get-TfiAttentionDecision $sample.Event $sample.Integrity $badClass $profiles.H3.Snapshot $sample.Context).Error) 'atenção recusa versão incorreta'
Check ($null -ne (Get-TfiMetricContributions $sample.Event $sample.Integrity $sample.Analysis $badClass $sample.Attention $profiles.H3.Snapshot).Error) 'métricas recusam versão incorreta'
$badClass=$sample.Classification.PSObject.Copy(); $badClass.ReasonCodes=@($badClass.ReasonCodes | Where-Object { $_ -cne 'InformationalProven' })
Check ($null -ne (Get-TfiAttentionDecision $sample.Event $sample.Integrity $badClass $profiles.H3.Snapshot $sample.Context).Error) 'atenção recusa categoria sem prova'
Check ($null -ne (Get-TfiMetricContributions $sample.Event $sample.Integrity $sample.Analysis $badClass $sample.Attention $profiles.H3.Snapshot).Error) 'métricas recusam categoria sem prova'
$catalog=Get-TfiMetricCatalog
Check ($catalog.CatalogVersion -ceq '1.0' -and $catalog.Definitions.Count -eq 76) 'catálogo preservado'
$con0=Resolve-TfiConsolidationBatch -MetricResults @($old.Metric) -GeneratedAtUtc $processed
Check ($null -eq $con0.Error -and (ConvertFrom-Json $con0.NextStateJson).StateVersion -ceq '1.0') 'estado 1.0'
$con1=Resolve-TfiConsolidationBatch -MetricResults @($older.Metric) -StateJson $con0.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $con1.Error -and (ConvertFrom-Json $con1.NextStateJson).StateVersion -ceq '1.1') 'estado 1.1'
$con2=Resolve-TfiConsolidationBatch -MetricResults @($legacy['H2-033'].Metric) -StateJson $con1.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $con2.Error -and (ConvertFrom-Json $con2.NextStateJson).StateVersion -ceq '1.2') 'estado 1.2'
$items=@($results['H3-001'].Metric,$results['H3-018'].Metric,$results['H3-026'].Metric,$results['H3-031'].Metric,$nonwork.Metric)
$con3=Resolve-TfiConsolidationBatch -MetricResults $items -StateJson $con2.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $con3.Error -and (ConvertFrom-Json $con3.NextStateJson).StateVersion -ceq '1.3') 'estado misto 1.3'
foreach ($key in @('SEM03','H1','H2','H3')) {
    $expected=switch ($key) {'SEM03' {'1.0'} 'H1' {'1.1'} 'H2' {'1.2'} 'H3' {'1.3'}}
    $rows=@($con3.Metrics | Where-Object ConfigurationVersion -CEQ $profiles[$key].Configuration)
    Check ($rows.Count -gt 0 -and @($rows | Where-Object ClassificationVersion -CNE $expected).Count -eq 0) ('linhagem '+$key)
}
$replay=Resolve-TfiConsolidationBatch -MetricResults @($items[0]) -StateJson $con3.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $replay.Error -and $replay.ReplayCount -eq 1 -and $replay.NextStateJson -ceq $con3.NextStateJson) 'replay idempotente'
Remove-Module TFI.Consolidation -ErrorAction Stop
Import-Module (Join-Path $root 'src/modules/TFI.Consolidation/TFI.Consolidation.psd1') -ErrorAction Stop
$cold=Get-TfiConsolidatedMetrics -StateJson $con3.NextStateJson -GeneratedAtUtc $processed
Check ($null -eq $cold.Error -and (ConvertTo-Json -InputObject $cold.Metrics -Depth 12 -Compress) -ceq (ConvertTo-Json -InputObject $con3.Metrics -Depth 12 -Compress)) 'reidratação fria equivalente'
$badEnvelope=$items[1].PSObject.Copy();$badEnvelope.ClassificationVersion='1.4'
Check ($null -ne (Resolve-TfiConsolidationBatch -MetricResults @($badEnvelope) -GeneratedAtUtc $processed).Error) 'versão desconhecida recusada'
$badEnvelope=$items[1].PSObject.Copy();$badEnvelope.ClassificationVersion='1.2'
Check ($null -ne (Resolve-TfiConsolidationBatch -MetricResults @($badEnvelope) -GeneratedAtUtc $processed).Error) 'categoria nova incompatível com versão antiga'
. (Join-Path $root 'src/PersistentSynthetic.ps1')
. (Join-Path $root 'src/ReportingSynthetic.ps1')
function New-H3Source([string]$Id,[int]$Revision,[string]$Kind,$Text,[int]$Second) {
    $e=$sourceTemplate.PSObject.Copy()
    $e.EventId=$Id; $e.EventRevision=$Revision; $e.DeliveryId='delivery-'+$Id+'-'+$Revision
    $e.EventKind=$Kind; $e.Text=$Text; $e.TextStatus=if ($null -eq $Text) {'Unavailable'} else {'Known'}
    $e.ObservedAtUtc=('2026-12-02T12:00:{0:00}Z' -f $Second)
    $e.OccurredAtUtc=$e.ObservedAtUtc
    return $e
}
$events=@(
    (New-H3Source 'h3-lab-old' 1 Created 'Obrigado, pode revisar se quiser.' 1),
    (New-H3Source 'h3-lab-info' 1 Created 'O relatório está disponível.' 2),
    (New-H3Source 'h3-lab-mixed' 1 Created 'Obrigado. O relatório está disponível.' 3),
    (New-H3Source 'h3-lab-social' 1 Created 'Feliz aniversário!' 4),
    (New-H3Source 'h3-lab-personal' 1 Created 'Assunto pessoal: almoço de família.' 5),
    (New-H3Source 'h3-lab-demand' 1 Created 'Pode revisar se quiser. Favor verificar o saldo.' 6),
    (New-H3Source 'h3-lab-old' 2 Edited 'A reunião foi cancelada.' 7),
    (New-H3Source 'h3-lab-mixed' 2 Deleted $null 8),
    (New-H3Source 'h3-lab-rollback' 1 Created 'Obrigado, pode revisar se quiser.' 9)
)
$reader={
    param($cursor,$size)
    $at=if ($cursor -eq '') {0} else {[int]$cursor.Substring(10)}
    $n=[Math]::Min($size,$events.Count-$at)
    $batch=@(for ($i=0;$i -lt $n;$i++) { $events[$at+$i].PSObject.Copy() })
    $next=$at+$n; $done=$next -eq $events.Count
    [pscustomobject]@{State=if ($done) {'Completed'} else {'Available'};Capabilities=$cap;Events=$batch;NextCursor=('h3-cursor-'+$next);IsComplete=$done;Error=$null}
}.GetNewClosure()
$lab='sem03h3-'+[guid]::NewGuid().ToString('N').Substring(0,16)
function Sql-H3($Store,[string]$Sql,[string]$Mode='Scalar',[hashtable]$Params=@{}) { $Store.Connection.Execute($Sql,$Params,$Mode,$null) }
function Count-H3($Store,[string]$Version,[string]$Metric,[string]$Category='') {
    $query=@{Store=$Store;Instance='demo-01';Metric=$Metric;Configuration=$Version;PageSize=500}
    if ($Category) { $query.Category=$Category }
    $page=Get-TfiPersistenceIndicators @query
    if ($page.NextPage -or @($page.Rows | Where-Object value_status -CNE 'Observed').Count -gt 0) { throw 'Indicador indisponível.' }
    $sum=0L; foreach ($r in $page.Rows) { $sum+=[long]$r.metric_numerator }
    return $sum
}
$store=Open-TfiPersistence -Name $lab -Create
try {
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h2-product-1.0'
    $first=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 1
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    $oldVersion=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    Check ($first.Confirmed -eq 1 -and (Count-H3 $store $oldVersion 'REV_CLASSIFIED_COUNT' 'Inconclusive') -eq 1) 'prefixo H2'
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h3-product-1.0' -UserGeneral $general
    $newVersion=$session.Snapshot.EffectiveConfiguration.ConfigurationVersion
    $second=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 5
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    Check ($second.Confirmed -eq 6 -and $newVersion -cne $oldVersion -and (Count-H3 $store $newVersion 'REV_CLASSIFIED_COUNT') -eq 5) 'cinco categorias H3 persistidas'
    foreach ($category in @('Informational','Mixed','Social','NonWork','OperationalDemand')) {
        Check ((Count-H3 $store $newVersion 'REV_CLASSIFIED_COUNT' $category) -eq 1 -and (Count-H3 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' $category) -eq 1) ('dimensão '+$category)
    }
} finally { Close-TfiPersistence $store }
$store=Open-TfiPersistence -Name $lab
try {
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h3-product-1.0' -UserGeneral $general
    $third=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 2
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    Check ($third.Confirmed -eq 8 -and (Count-H3 $store $oldVersion 'REV_CLASSIFIED_COUNT') -eq 1 -and
        (Count-H3 $store $oldVersion 'CURRENT_CLASSIFIED_COUNT') -eq 0 -and
        (Count-H3 $store $newVersion 'REV_CLASSIFIED_COUNT') -eq 6 -and
        (Count-H3 $store $newVersion 'CURRENT_CLASSIFIED_COUNT') -eq 5 -and
        (Count-H3 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' 'Informational') -eq 2 -and
        (Count-H3 $store $newVersion 'CURRENT_CLASSIFIED_COUNT' 'Mixed') -eq 0) 'edição entre versões, exclusão e retomada'
    $session=New-TfiSyntheticPersistenceSession $store -SourceReader $reader -ProductProfile 'sem03h2-product-1.0'
    $fourth=Invoke-TfiPersistentBatch $session -ProcessedAtUtc $processed -BatchSize 1
    $null=Invoke-TfiPersistenceProjection $store 'demo-01'
    Check ($fourth.Complete -and $fourth.Confirmed -eq 9 -and (Count-H3 $store $oldVersion 'REV_CLASSIFIED_COUNT' 'Inconclusive') -eq 2 -and
        (Count-H3 $store $newVersion 'REV_CLASSIFIED_COUNT') -eq 6) 'rollback prospectivo'
    $front=Get-TfiPersistenceState $store 'demo-01'
    Check ($front.confirmed -eq 9 -and $front.projected -eq 9 -and (Sql-H3 $store 'PRAGMA integrity_check') -ceq 'ok') 'integridade e fila zero'
    Check ((Sql-H3 $store "SELECT count(*) FROM derived WHERE classification_version='1.3'") -eq 6 -and
        (Sql-H3 $store "SELECT count(*) FROM derived WHERE classification_version='1.2'") -eq 2) 'linhagem durável 1.2/1.3'
    $insights=Get-TfiSyntheticInsights $store 'demo-01'
    Check ($insights.State -ceq 'Available' -and $insights.ClassificationVersions.Count -eq 2 -and
        @($insights.ClassificationVersions | Where-Object {$_.Configuration -ceq $newVersion -and $_.ClassificationVersion -ceq '1.3'}).Count -eq 1) 'linhagem em insights'
    $html=ConvertTo-TfiReportHtml $insights -RefreshSeconds 10
    $payload=[regex]::Match($html,'(?s)<script[^>]+id="model"[^>]*>(.*?)</script>')
    Check $payload.Success 'modelo HTML'
    $model=ConvertFrom-Json -InputObject $payload.Groups[1].Value
    foreach ($category in @('Informational','Mixed','Social','NonWork','OperationalDemand')) {
        Check (@($model.Detail | Where-Object {$_.Metric -ceq 'REV_CLASSIFIED_COUNT' -and $_.Configuration -ceq $newVersion -and $_.Category -ceq $category}).Count -gt 0) ('HTML '+$category)
    }
    Check (@($model.ClassificationVersions | Where-Object ClassificationVersion -CEQ '1.3').Count -eq 1) 'método 1.3 no HTML'
    $reportDir=Join-Path (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'TFI-PERSIST-02') $lab
    Assert-Physical $reportDir
    $report=Join-Path $reportDir 'SEM03H3-visual.html'
    if (Test-Path -LiteralPath $report) { throw 'Relatório já existe.' }
    [IO.File]::WriteAllText($report,$html,[Text.UTF8Encoding]::new($false,$true))
    Write-Output ('SEM03H3_VISUAL '+$report)
} finally { Close-TfiPersistence $store }
$sorted=@($cost | Sort-Object)
Write-Output ('SEM03H3_COST amostras={0}; P95_ms={1}; max_ms={2}' -f $sorted.Count,$sorted[[Math]::Ceiling($sorted.Count*0.95)-1],$sorted[-1])
$node=Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($node) {
    & $node.Source (Join-Path $root 'tests/engineering/Test-TfiSem03H2Report.js')
    if ($LASTEXITCODE -ne 0) { throw 'Regressão JS H2 reprovada.' }
    & $node.Source (Join-Path $root 'tests/engineering/Test-TfiSem03H3Report.js')
    if ($LASTEXITCODE -ne 0) { throw 'Teste JS H3 reprovado.' }
} else { Write-Output 'SEM03H3_JS_NAO_EXECUTADO node.exe indisponível; evidência JS separada requerida' }
Assert-Workspace
Write-Output ('SEM03H3_OK corpus=47; integracao=9; checks='+$script:checks+'; duracao_ms='+$watch.ElapsedMilliseconds+'; workspace=preservado; laboratório sintético='+$lab)
