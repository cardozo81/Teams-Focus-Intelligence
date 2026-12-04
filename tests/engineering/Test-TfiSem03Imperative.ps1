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
    Write-Host ('FALHA SEM-03 imperative linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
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
$base='caa6eb02d0026c0dfc060ee96d93c4409a232980'
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne '7413093178389a9639314819ef720b9ca9a4f90a') { throw 'Árvore base divergente.' }
$runner='tests/engineering/Test-TfiSem03Imperative.ps1'
$corpusPath='tests/fixtures/semantic/operational.v1.json'
$novelPath='tests/fixtures/semantic/imperative.v1.json'
$productPath='config/dictionaries/product.sem02.synthetic.json'
$allowed=@('src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psm1','src/PersistentSynthetic.ps1','src/modules/TFI.Monitoring/TFI.Monitoring.psm1','config/dictionaries/product.sem03.synthetic.json','tests/fixtures/semantic/imperative.v1.json','tests/engineering/Test-TfiSem03Imperative.ps1','docs/engineering/TFI-SEM-03.md','docs/architecture/MESSAGE-ANALYSIS.md','docs/engineering/TFI-M8-OPERACAO.md','docs/project/PROJECT-STATUS.md','CHANGELOG.md')
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','Start-TFI.ps1','src','config','contracts','synthetic-data'))+@($runner,$corpusPath,$novelPath)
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
foreach ($path in @($runner,'src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psm1','src/PersistentSynthetic.ps1','src/modules/TFI.Monitoring/TFI.Monitoring.psm1')) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -ne 0) { throw ('Parser focal reprovado: '+$path) }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal=4' -f $files.Count)
function Read-SemJson([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),$strictUtf8))
}
function New-SemFixture([string]$Name) {
    $examples=Read-SemJson 'contracts/v1/examples/synthetic-contracts.json'
    $probe=TFI.Source.Synthetic\Get-TfiSyntheticBatch -Configuration (Read-SemJson 'config/synthetic.example.json') -BatchSize 1
    if ($probe.Error) { throw 'Fonte sintética indisponível.' }
    # A normalização exige disponibilidade Available na observação; apenas a porta de configuração é neutra.
    $cap=$probe.Capabilities
    if ($cap.Availability -cne 'Available' -or $cap.CoverageStatus -ceq 'Unavailable') { throw 'Capacidade observada indisponível.' }
    $portCap=ConvertFrom-Json -InputObject (ConvertTo-Json $cap -Depth 8)
    $portCap.Availability='Unknown'; $portCap.CoverageStatus='Unknown'; $portCap.LimitationCodes=@()
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$portCap}
    $general=Read-SemJson 'config/dictionaries/personal.general.example.json'
    $product=switch -CaseSensitive ($Name) {
        'SEM02' { Read-SemJson $productPath }
        'SEM03' { Read-SemJson 'config/dictionaries/product.sem03.synthetic.json' }
        'Default' { Read-SemJson 'config/dictionaries/product.default.json' }
        default { throw 'Perfil de avaliação desconhecido.' }
    }
    $configuration=@{
        ApplicationConfiguration=(Read-SemJson 'config/application.example.json')
        ChannelProfile=(Read-SemJson 'config/channel-profiles/teams.synthetic.json')
        ProductDefaults=$product
        ChannelDefaults=(Read-SemJson 'config/dictionaries/teams.default.json')
        UserGeneral=$general;UserChannel=(Read-SemJson 'config/dictionaries/personal.teams.example.json')
        SourcePort=$port;AsOfUtc='2026-12-02T12:00:00Z'
    }
    $resolved=Resolve-TfiConfiguration @configuration
    if ($resolved.Error -or [string]::IsNullOrEmpty($resolved.SnapshotJson)) { throw 'Configuração sintética indisponível.' }
    $snapshot=ConvertFrom-Json -InputObject $resolved.SnapshotJson
    if ($snapshot.EffectiveConfiguration.AiEnabled -or $snapshot.EffectiveConfiguration.RealCollectionEnabled) { throw 'Modo não autorizado.' }
    if ($snapshot.LayerVersions.ProductDefault -cne $product.Version) { throw 'Camada ProductDefault inesperada.' }
    [pscustomobject]@{ProductVersion=$product.Version;Source=$examples.SourceEvent;Capabilities=$cap;Snapshot=$resolved.SnapshotJson;ConfigurationVersion=$snapshot.EffectiveConfiguration.ConfigurationVersion}
}
function Get-Ratio([int]$Numerator,[int]$Denominator) {
    if ($Denominator -eq 0) { return $null }
    return [Math]::Round(([double]$Numerator/$Denominator),6)
}
function Get-Binary($Rows,[string]$Expected,[string]$Actual) {
    $tp=0; $fp=0; $tn=0; $fn=0; $excluded=0
    foreach ($r in $Rows) {
        if ($null -eq $r.$Expected) { $excluded++; continue }
        if ($r.$Expected -ceq 'Yes') {
            if ($r.$Actual -ceq 'Yes') { $tp++ } else { $fn++ }
        } else {
            if ($r.$Actual -ceq 'Yes') { $fp++ } else { $tn++ }
        }
    }
    [pscustomobject]@{TP=$tp;FP=$fp;TN=$tn;FN=$fn;N=($tp+$fp+$tn+$fn);Excluded=$excluded
        Precision=(Get-Ratio $tp ($tp+$fp));Recall=(Get-Ratio $tp ($tp+$fn));F1=(Get-Ratio (2*$tp) (2*$tp+$fp+$fn))}
}
function Write-Record([string]$Prefix,$Value) {
    Write-Output ($Prefix+' '+(ConvertTo-Json -InputObject $Value -Depth 10 -Compress))
}
function Invoke-SemCase($Case,$Fixture,[string]$Set) {
    $source=$Fixture.Source.PSObject.Copy()
    $source.EventId=$Case.Id; $source.DeliveryId='delivery-'+$Case.Id
    foreach ($field in 'Text','TextStatus','Direction','ConversationKind','FormalMention') { $source.$field=$Case.$field }
    $norm=ConvertTo-TfiCanonicalBatch -SourceEvents @($source) -SourceCapabilities $Fixture.Capabilities -SnapshotJson $Fixture.Snapshot -ProcessedAtUtc '2026-12-02T13:00:00Z'
    if ($norm.Error -or @($norm.Events).Count -ne 1) { throw ('Normalização: '+$Case.Id) }
    $event=$norm.Events[0]
    $integrity=Resolve-TfiIntegrityBatch -CanonicalEvents @($event) -StateJson $null
    if ($integrity.Error -or @($integrity.Decisions).Count -ne 1 -or $integrity.Decisions[0].Decision.Decision -cne 'Accepted') { throw ('Integridade: '+$Case.Id) }
    $analysis=Get-TfiMessageAnalysis $event $integrity.Decisions[0] $Fixture.Snapshot
    if ($analysis.Error -or $analysis.State -cne 'Available') { throw ('Análise: '+$Case.Id) }
    $classified=Get-TfiMessageClassification $analysis.Analysis $event $Fixture.Snapshot
    if ($classified.Error -or $classified.State -cne 'Available') { throw ('Classificação: '+$Case.Id) }
    $c=$classified.Classification
    $context=[pscustomobject]@{FocusState=$Case.FocusState;EpisodeId=$null}
    $attention=Get-TfiAttentionDecision $event $integrity.Decisions[0] $c $Fixture.Snapshot $context
    if ($attention.Error -or $attention.State -cne 'Available' -or $null -eq $attention.Attention) { throw ('Atenção: '+$Case.Id) }
    $att=$attention.Attention
    if ($c.AiStatus -cne 'Disabled' -or $c.Responsibility -cne 'Unknown' -or $c.Priority -ceq 'P0' -or
        ($att.Decision -ceq 'Alert' -and ($Case.Direction -cne 'Received' -or $Case.TextStatus -cne 'Known'))) { throw ('Invariante: '+$Case.Id) }
    $row=[pscustomobject]@{Set=$Set;Id=$Case.Id;Group=$Case.Group;ExpectedCategory=$Case.ExpectedCategory;ActualCategory=$c.PrimaryCategory
        ExpectedPriority=$Case.ExpectedPriority;ActualPriority=$c.Priority;ExpectedDecision=$Case.ExpectedDecision;ActualDecision=$att.Decision
        ExpectedDemand=if ($null -ne $Case.PSObject.Properties['ExpectedDemand']) {$Case.ExpectedDemand} elseif ($Case.ExpectedCategory -ceq 'Inconclusive') {$null} elseif ($Case.ExpectedCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
        ActualDemand=if ($c.PrimaryCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
        ExpectedAlert=$Case.AlertExpected;ActualAlert=if ($att.Decision -ceq 'Alert') {'Yes'} else {'No'}
        ExpectedP1Alert=if ($null -eq $Case.AlertExpected) {$null} elseif ($Case.AlertExpected -ceq 'Yes' -and $Case.ExpectedPriority -ceq 'P1') {'Yes'} else {'No'}
        ActualP1Alert=if ($att.Decision -ceq 'Alert' -and $att.Priority -ceq 'P1') {'Yes'} else {'No'}
        ExpectedP2Alert=if ($null -eq $Case.AlertExpected) {$null} elseif ($Case.AlertExpected -ceq 'Yes' -and $Case.ExpectedPriority -ceq 'P2') {'Yes'} else {'No'}
        ActualP2Alert=if ($att.Decision -ceq 'Alert' -and $att.Priority -ceq 'P2') {'Yes'} else {'No'}
        DemandSignal=$analysis.Analysis.DemandSignal;TextReference=$analysis.Analysis.TextReference;ExclusiveGreeting=$analysis.Analysis.ExclusiveGreeting;EvidenceCodes=@($analysis.Analysis.EvidenceCodes);ReasonCodes=@($c.ReasonCodes);LimitationCodes=@($c.LimitationCodes);AttentionReason=$att.ReasonCode}
    return $row
}
function Get-SemSummary($Rows,[string]$Set) {
    $n=$Rows.Count
    $abstained=@($Rows | Where-Object { $_.ActualCategory -ceq 'Inconclusive' }).Count
    $exact=@($Rows | Where-Object { $_.ExpectedCategory -ceq $_.ActualCategory }).Count
    [pscustomobject]@{Set=$Set;N=$n;CategoryExact=$exact;Agreement=(Get-Ratio $exact $n);Abstained=$abstained;Coverage=(Get-Ratio ($n-$abstained) $n)
        Demand=(Get-Binary $Rows 'ExpectedDemand' 'ActualDemand');Alert=(Get-Binary $Rows 'ExpectedAlert' 'ActualAlert')
        P1Alert=(Get-Binary $Rows 'ExpectedP1Alert' 'ActualP1Alert');P2Alert=(Get-Binary $Rows 'ExpectedP2Alert' 'ActualP2Alert')
        Matrix=@($Rows | Group-Object -Property ExpectedCategory,ActualCategory | ForEach-Object {
            [pscustomobject]@{Expected=$_.Group[0].ExpectedCategory;Actual=$_.Group[0].ActualCategory;Count=$_.Count}
        })}
}
$corpus=Read-SemJson $corpusPath
$novel=Read-SemJson $novelPath
if ($corpus.Version -cne 'sem03-operational-1.0' -or @($corpus.Cases).Count -ne 34 -or
    $novel.Version -cne 'sem03-imperative-1.0' -or @($novel.Cases).Count -ne 22) { throw 'Corpus divergente.' }
$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($case in @($corpus.Cases)+@($novel.Cases)) { if (-not $ids.Add($case.Id)) { throw 'ID duplicado.' } }
foreach ($name in 'Contracts','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention') {
    Import-Module (Join-Path $root "src/modules/TFI.$name/TFI.$name.psd1") -ErrorAction Stop
}
Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
$profiles=@{Default=(New-SemFixture 'Default');SEM02=(New-SemFixture 'SEM02');SEM03=(New-SemFixture 'SEM03')}
if ($profiles.Default.ConfigurationVersion -cne 'cfg-6fae402c12ea40cbcba5306812601e07e7938cd5154a3941c2bcf1eb38f136f0' -or
    $profiles.SEM02.ConfigurationVersion -cne 'cfg-23e8fc515932ba93dcd2f2d8159cfcc93c10fc1e5ed4f740bd31f47141582471' -or
    $profiles.SEM03.ConfigurationVersion -cin @($profiles.Default.ConfigurationVersion,$profiles.SEM02.ConfigurationVersion) -or
    $profiles.SEM03.ProductVersion -cne 'sem03-product-1.0') { throw 'Identidade dos perfis divergente.' }
Write-Record 'SEM03_IMP_VERSION' ([pscustomobject]@{Default=$profiles.Default.ConfigurationVersion;SEM02=$profiles.SEM02.ConfigurationVersion;SEM03=$profiles.SEM03.ConfigurationVersion})
$known=[Collections.Generic.List[object]]::new()
$newOld=[Collections.Generic.List[object]]::new()
$newCandidate=[Collections.Generic.List[object]]::new()
$oldDemand=@('S3-001','S3-002','S3-003','S3-004','S3-005','S3-006','S3-010','S3-011','S3-012','S3-013','S3-014','S3-018','S3-027')
foreach ($case in $corpus.Cases) {
    $row=Invoke-SemCase $case $profiles.SEM03 'KnownCandidate'
    $known.Add($row)
    Write-Record 'SEM03_IMP_CASE' $row
    # Comparação com as saídas SEM02 recebidas no SHA 64a5662, sem reexecutá-las.
    $expectedCategory='Inconclusive';$expectedPriority='PX';$expectedDecision='Inconclusive'
    if ($case.Id -cin (@($oldDemand)+@('S3-007'))) {
        $expectedCategory='OperationalDemand';$expectedPriority=$case.ExpectedPriority;$expectedDecision=$case.ExpectedDecision
    } elseif ($case.Id -cin @('S3-021','S3-022')) {
        $expectedCategory='ExclusiveGreeting';$expectedPriority='P4';$expectedDecision='Suppress'
    }
    if ($row.ActualCategory -cne $expectedCategory -or $row.ActualPriority -cne $expectedPriority -or $row.ActualDecision -cne $expectedDecision) {
        throw ('Regressão ou ganho previsto ausente: '+$case.Id)
    }
}
# Controles focais da condição de guarda, nos snapshots antigos, sem repetir o corpus inteiro.
$quote=@($corpus.Cases | Where-Object Id -ceq 'S3-016')[0]
$old=Invoke-SemCase $quote $profiles.Default 'LegacyGuard'
$guarded=Invoke-SemCase $quote $profiles.SEM02 'LegacyGuard'
Write-Record 'SEM03_IMP_CASE' $old
Write-Record 'SEM03_IMP_CASE' $guarded
if ($old.ActualDecision -cne 'Alert' -or $guarded.ActualCategory -cne 'Inconclusive' -or $guarded.ActualDecision -cne 'Inconclusive') { throw 'Guarda legada alterada.' }
$index=0
foreach ($case in $novel.Cases) {
    $index++
    $order=if ($index%2 -eq 0) {@('SEM03','SEM02')} else {@('SEM02','SEM03')}
    foreach ($profile in $order) {
        $row=Invoke-SemCase $case $profiles[$profile] ('New'+$profile)
        Write-Record 'SEM03_IMP_CASE' $row
        if ($profile -ceq 'SEM02') { $newOld.Add($row) }
        else {
            $newCandidate.Add($row)
            if ($row.ActualCategory -cne $case.ExpectedCategory -or $row.ActualPriority -cne $case.ExpectedPriority -or $row.ActualDecision -cne $case.ExpectedDecision) {
                throw ('Contraste imperativo reprovado: '+$case.Id)
            }
        }
    }
}
Write-Record 'SEM03_IMP_SUMMARY' (Get-SemSummary ($known.ToArray()) 'KnownCandidate')
Write-Record 'SEM03_IMP_SUMMARY' (Get-SemSummary ($newOld.ToArray()) 'NewSEM02')
Write-Record 'SEM03_IMP_SUMMARY' (Get-SemSummary ($newCandidate.ToArray()) 'NewSEM03')
# Integração mínima do perfil novo, catálogo e banco sintético próprios.
. (Join-Path $root 'src/PersistentSynthetic.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Monitoring/TFI.Monitoring.psd1') -ErrorAction Stop
$name='m8-sem03imp-'+[guid]::NewGuid().ToString('N').Substring(0,16)
$raw=Read-SemJson 'config/monitor.synthetic.example.json'
$raw.ProductProfile='sem03-product-1.0';$raw.BatchSize=1
if ((ConvertTo-TfiMonitorSettings $raw).ProductProfile -cne 'sem03-product-1.0') { throw 'Seleção do novo perfil recusada.' }
$store=Open-TfiPersistence -Name $name -Create
try {
    $settingsFile=Join-Path $store.Directory 'monitor.json'
    $data=$strictUtf8.GetBytes((ConvertTo-Json -InputObject $raw -Depth 8))
    $stream=[IO.File]::Open($settingsFile,'CreateNew','Write','None')
    try { $stream.Write($data,0,$data.Length);$stream.Flush($true) } finally { $stream.Dispose() }
} finally { Close-TfiPersistence $store }
$hash=(Get-FileHash -LiteralPath $settingsFile).Hash
$run=& (Join-Path $root 'Start-TFI.ps1') -Name $name -MaxPolls 1
if ($run.ProductProfile -cne 'sem03-product-1.0' -or $run.ConfigurationVersion -cne $profiles.SEM03.ConfigurationVersion -or
    $run.Critical -ne 1 -or $run.Analytical -ne 1 -or $run.Backlog -ne 0 -or $run.ReportState -cne 'Available' -or
    (Get-FileHash -LiteralPath $settingsFile).Hash -cne $hash) { throw 'Composição operacional nova divergente.' }
$read=Open-TfiPersistence -Name $name -ReadOnly
try {
    $page=Get-TfiPersistenceIndicators $read 'demo-01' -Metric REV_CLASSIFIED_COUNT -Category OperationalDemand -Configuration $run.ConfigurationVersion -PageSize 500
    if ($null -ne $page.NextPage -or @($page.Rows | Where-Object { $_.value_status -ceq 'Observed' -and $_.metric_value -gt 0 }).Count -eq 0) { throw 'Demanda nova não materializada.' }
} finally { Close-TfiPersistence $read }
Write-Output 'APROVADO: perfil SEM03, primeira observação imperativa, banco e relatório 1/1'
Assert-Workspace
Write-Output ('SEM03_IMPERATIVE_OK observacoes=80 integracao=1 duracao_ms='+$watch.ElapsedMilliseconds+'; workspace=preservado; laboratório sintético='+$name)
