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
    Write-Host ('FALHA M5-SEM-02 linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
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
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage' -or (Get-ExecutionPolicy) -ne 'RemoteSigned' -or
    [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).DriveType -ne 'Fixed') { throw 'TFI_M9D_SEM_ENVIRONMENT' }
$base='a1409138b12f69ee1277c017099c08dd2a2332bd'
$baseTree='be62c0eb555c57f4e4009a1964e7bd6c9690903b'
$allowed=@(
    'CHANGELOG.md',
    'docs/engineering/TFI-PILOT-001-C3.md',
    'docs/project/PROJECT-STATUS.md',
    'docs/project/ROADMAP.md',
    'docs/engineering/TEST-PLAN.md',
    'docs/engineering/TFI-M9D.md',
    'tests/engineering/Invoke-TfiM9D.ps1',
    'tests/engineering/Test-TfiM9DSemantic.ps1',
    'tests/engineering/Test-TfiM9DSemanticRefinement.ps1'
)
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne $baseTree) { throw 'Árvore base divergente.' }
$runner='tests/engineering/Test-TfiM9DSemanticRefinement.ps1'
$historical='tests/engineering/Test-TfiPilotM5SemanticRefinement.ps1'
if ([string](Invoke-SemGit @('rev-parse',($ExpectedCommit+':'+$historical))) -cne '3eed44c7ba02d7e48c88f1919682e6972f045605') { throw 'Executor histórico divergente.' }
$corpusPath='tests/fixtures/semantic/corpus.v1.json'
$novelPath='tests/fixtures/semantic/refinement.v1.json'
$productPath='config/dictionaries/product.sem02.synthetic.json'
$enginePath='src/modules/TFI.MessageAnalysis/TFI.MessageAnalysis.psm1'
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo M9D.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','src','config','contracts'))+@($runner,$corpusPath,$novelPath,'tests/fixtures/attention/profile.v1.json')
$files+=@($historical)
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
foreach ($path in @($runner,$enginePath)) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -ne 0) { throw ('Parser focal reprovado: '+$path) }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal=2' -f $files.Count)
function Read-SemJson([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),$strictUtf8))
}
function New-SemFixture([string]$Name) {
    $examples=Read-SemJson 'contracts/v1/examples/synthetic-contracts.json'
    $cap=$examples.SourceCapabilities
    $cap.InstanceId='demo-01'
    $cap.SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
    $cap.CoverageStatus='Known'
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=(ConvertFrom-Json -InputObject (ConvertTo-Json $cap -Depth 8))}
    $port.Capabilities.Availability='Unknown'
    $port.Capabilities.CoverageStatus='Unknown'
    $general=Read-SemJson 'config/dictionaries/personal.general.example.json'
    if ($Name -cin @('Complementary','Candidate')) {
        $extra=Read-SemJson 'tests/fixtures/attention/profile.v1.json'
        if ($extra.Version -cne 'attention-evaluation-1.0') { throw 'Perfil complementar divergente.' }
        $general.Terms+=@($extra.Terms)
        $general.Version='sem01-complementary-1.0'
    }
    $product=if ($Name -ceq 'Candidate') { Read-SemJson $productPath } else { Read-SemJson 'config/dictionaries/product.default.json' }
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
    [pscustomobject]@{Source=$examples.SourceEvent;Capabilities=$cap;Snapshot=$resolved.SnapshotJson;ConfigurationVersion=$snapshot.EffectiveConfiguration.ConfigurationVersion}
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
$corpus=Read-SemJson $corpusPath
$novel=Read-SemJson $novelPath
if ($corpus.Version -cne 'sem01-corpus-1.0' -or @($corpus.Cases).Count -ne 44 -or
    $novel.Version -cne 'sem02-refinement-1.0' -or @($novel.Cases).Count -ne 22) { throw 'Corpus divergente.' }
$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($case in @($corpus.Cases)+@($novel.Cases)) {
    if (-not $ids.Add($case.Id)) { throw 'ID duplicado.' }
}
function Invoke-SemCase($Case,$Fixture,[string]$Set,[bool]$WithMetrics=$false) {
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
    $metric=$null
    if ($WithMetrics) {
        $metric=Get-TfiMetricContributions $event $integrity.Decisions[0] $analysis.Analysis $c $att $Fixture.Snapshot
        if ($metric.Error -or $metric.State -cne 'Available') { throw ('Métricas: '+$Case.Id) }
    }
    $row=[pscustomobject]@{Set=$Set;Id=$Case.Id;ExpectedCategory=$Case.ExpectedCategory;ActualCategory=$c.PrimaryCategory
        ExpectedPriority=$Case.ExpectedPriority;ActualPriority=$c.Priority;ExpectedDecision=$Case.ExpectedDecision;ActualDecision=$att.Decision
        ExpectedDemand=if ($Case.ExpectedCategory -ceq 'Inconclusive') {$null} elseif ($Case.ExpectedCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
        ActualDemand=if ($c.PrimaryCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
        ExpectedAlert=$Case.AlertExpected;ActualAlert=if ($att.Decision -ceq 'Alert') {'Yes'} else {'No'}
        ExpectedP1Alert=if ($null -eq $Case.AlertExpected) {$null} elseif ($Case.AlertExpected -ceq 'Yes' -and $Case.ExpectedPriority -ceq 'P1') {'Yes'} else {'No'}
        ActualP1Alert=if ($att.Decision -ceq 'Alert' -and $att.Priority -ceq 'P1') {'Yes'} else {'No'}
        ExpectedP2Alert=if ($null -eq $Case.AlertExpected) {$null} elseif ($Case.AlertExpected -ceq 'Yes' -and $Case.ExpectedPriority -ceq 'P2') {'Yes'} else {'No'}
        ActualP2Alert=if ($att.Decision -ceq 'Alert' -and $att.Priority -ceq 'P2') {'Yes'} else {'No'}
        DemandSignal=$analysis.Analysis.DemandSignal;ReasonCodes=@($c.ReasonCodes);LimitationCodes=@($c.LimitationCodes);AttentionReason=$att.ReasonCode}
    return [pscustomobject]@{Row=$row;Metric=$metric}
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
function Get-ConValue($Result,[string]$Id) {
    $found=@($Result.Metrics | Where-Object { $_.MetricId -ceq $Id })
    if ($found.Count -ne 1 -or $found[0].ValueStatus -cne 'Observed') { throw ('Métrica consolidada inesperada: '+$Id) }
    return $found[0].MetricValue
}
$failures=[Collections.Generic.List[string]]::new()
try {
    foreach ($name in 'Contracts','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention','Metrics','Consolidation') {
        Import-Module (Join-Path $root "src/modules/TFI.$name/TFI.$name.psd1") -ErrorAction Stop
    }
    $old=New-SemFixture 'Complementary'
    $candidate=New-SemFixture 'Candidate'
    if ($old.ConfigurationVersion -cne 'cfg-38871389b3d64cdabf6762087da85a483e11cbbddf7bc0b0e78458167dd143f7' -or
        $candidate.ConfigurationVersion -ceq $old.ConfigurationVersion) { throw 'Identidade de versão semântica não preservada.' }
    Write-Record 'SEM02_VERSION' ([pscustomobject]@{Baseline=$old.ConfigurationVersion;Candidate=$candidate.ConfigurationVersion;Profile='sem02-product-1.0'})
    # Dois controles de isolamento. Não repetir os perfis anteriores.
    foreach ($id in 'SEM-010','SEM-026') {
        $case=@($corpus.Cases | Where-Object { $_.Id -ceq $id })[0]
        $result=Invoke-SemCase $case $old 'LegacyControl'
        Write-Record 'SEM02_CASE' $result.Row
        $expected=if ($id -ceq 'SEM-010') {'Inconclusive'} else {'OperationalDemand'}
        if ($result.Row.ActualCategory -cne $expected) { throw ('Snapshot legado alterado: '+$id) }
    }
    $known=[Collections.Generic.List[object]]::new()
    $fresh=[Collections.Generic.List[object]]::new()
    $metricResults=[Collections.Generic.List[object]]::new()
    $priorExact=@('SEM-001','SEM-002','SEM-003','SEM-009','SEM-018','SEM-019','SEM-020','SEM-022','SEM-023','SEM-024','SEM-037','SEM-040','SEM-041','SEM-042','SEM-043','SEM-044')
    $priorPriority=@('SEM-001','SEM-002','SEM-003','SEM-009','SEM-018','SEM-019','SEM-020','SEM-023','SEM-024','SEM-040','SEM-041','SEM-044')
    $priorDecision=@($priorPriority)+@('SEM-022')
    foreach ($case in $corpus.Cases) {
        $result=Invoke-SemCase $case $candidate 'Known' ($case.Id -cin @('SEM-010','SEM-026'))
        $r=$result.Row
        $known.Add($r)
        if ($null -ne $result.Metric) { $metricResults.Add($result.Metric) }
        Write-Record 'SEM02_CASE' $r
        if ($r.Id -cin $priorExact -and $r.ActualCategory -cne $r.ExpectedCategory) { $failures.Add($r.Id+':CategoryRegression') }
        if ($r.Id -cin $priorPriority -and $r.ActualPriority -cne $r.ExpectedPriority) { $failures.Add($r.Id+':PriorityRegression') }
        if ($r.Id -cin $priorDecision -and $r.ActualDecision -cne $r.ExpectedDecision) { $failures.Add($r.Id+':DecisionRegression') }
        if ($r.Id -ceq 'SEM-026' -and ($r.ActualAlert -cne 'No' -or $r.DemandSignal -cne 'Unknown' -or 'DemandContextAmbiguous' -cnotin $r.LimitationCodes -or 'DemandTermMatched' -cnotin $r.ReasonCodes)) { $failures.Add('SEM-026:QuoteGuard') }
        if ($r.Id -ceq 'SEM-010' -and $r.ActualCategory -cne 'OperationalDemand') { $failures.Add('SEM-010:ExplicitDemand') }
    }
    foreach ($case in $novel.Cases) {
        $result=Invoke-SemCase $case $candidate 'New'
        $r=$result.Row; $fresh.Add($r)
        Write-Record 'SEM02_CASE' $r
        if ($null -ne $r.ExpectedDemand -and $r.ActualDemand -cne $r.ExpectedDemand) { $failures.Add($r.Id+':Demand') }
        if ($r.ActualAlert -cne $r.ExpectedAlert) { $failures.Add($r.Id+':Alert') }
        if ($null -ne $r.ExpectedPriority -and $r.ActualPriority -cne $r.ExpectedPriority) { $failures.Add($r.Id+':Priority') }
        if ($null -ne $r.ExpectedDecision -and $r.ActualDecision -cne $r.ExpectedDecision) { $failures.Add($r.Id+':Decision') }
        if ($case.GuardExpected -and ($r.DemandSignal -cne 'Unknown' -or 'DemandContextAmbiguous' -cnotin $r.LimitationCodes -or 'DemandTermMatched' -cnotin $r.ReasonCodes)) { $failures.Add($r.Id+':Guard') }
    }
    $ks=Get-SemSummary $known 'Known'
    $ns=Get-SemSummary $fresh 'New'
    Write-Record 'SEM02_SUMMARY' $ks
    Write-Record 'SEM02_SUMMARY' $ns
    if ($ks.N -ne 44 -or $ns.N -ne 22 -or $ks.Demand.TP -le 10 -or $ks.Alert.TP -le 5 -or $ks.Demand.FP -ne 0 -or $ks.Alert.FP -ne 0) { $failures.Add('Known:GainOrFalsePositive') }
    if ($metricResults.Count -ne 2) { throw 'Contribuições focais incompletas.' }
    $con=Resolve-TfiConsolidationBatch -MetricResults $metricResults.ToArray() -GeneratedAtUtc '2026-12-04T12:00:00Z'
    if ($con.Error -or $con.CurrentMessageCount -ne 2) { throw 'Consolidação focal rejeitada.' }
    $demandCount=Get-ConValue $con 'CURRENT_DEMAND_COUNT'
    $inconclusiveCount=Get-ConValue $con 'CURRENT_INCONCLUSIVE_COUNT'
    Write-Record 'SEM02_INTEGRATION' ([pscustomobject]@{Messages=$con.CurrentMessageCount;Demands=$demandCount;Inconclusive=$inconclusiveCount;ConfigurationVersion=$candidate.ConfigurationVersion})
    if ($demandCount -ne 1 -or $inconclusiveCount -ne 1) { $failures.Add('Integration:Stock') }
    if (($con.NextStateJson+(ConvertTo-Json $con.Metrics -Depth 10 -Compress)) -cmatch 'planilha revisada|O manual contém|"Text":|"Pattern":|"SnapshotJson":') { throw 'Conteúdo original indevido.' }
    Write-Record 'SEM02_GATE' ([pscustomobject]@{Failures=$failures.ToArray();Known=44;New=22;LegacyControls=2;IntegratedMessages=2})
    if ($failures.Count -ne 0) { throw 'Critérios focais não atendidos; revisar IDs SEM02_GATE.' }
} finally { Assert-Workspace }
Write-Output ('STATUS: M5-SEM-02 MEDICAO_CONCLUIDA casos=68 ms={0} exit=0 workspace preservado; Gate B pendente.' -f $watch.ElapsedMilliseconds)
exit 0
