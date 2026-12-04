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
    Write-Host ('FALHA SEM-03 baseline linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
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
$base='eb9c2960bb0f4c22300ba78fd6d78453ac8d367f'
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne '6bd34c2d1a5a23642099902f7924b1000b2f0102') { throw 'Árvore base divergente.' }
$runner='tests/engineering/Test-TfiSem03Baseline.ps1'
$corpusPath='tests/fixtures/semantic/operational.v1.json'
$productPath='config/dictionaries/product.sem02.synthetic.json'
$allowed=@($runner,$corpusPath,'docs/engineering/TFI-SEM-03.md','docs/project/PROJECT-STATUS.md','CHANGELOG.md')
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','src','config','contracts'))+@($runner,$corpusPath)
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
foreach ($path in @($runner)) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -ne 0) { throw ('Parser focal reprovado: '+$path) }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal=1' -f $files.Count)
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
    $product=if ($Name -ceq 'SEM02') { Read-SemJson $productPath } else { Read-SemJson 'config/dictionaries/product.default.json' }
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
        ExpectedDemand=if ($Case.ExpectedCategory -ceq 'Inconclusive') {$null} elseif ($Case.ExpectedCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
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
if ($corpus.Version -cne 'sem03-operational-1.0' -or @($corpus.Cases).Count -ne 34) { throw 'Corpus divergente.' }
$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($case in $corpus.Cases) { if (-not $ids.Add($case.Id)) { throw 'ID duplicado.' } }
foreach ($name in 'Contracts','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention') {
    Import-Module (Join-Path $root "src/modules/TFI.$name/TFI.$name.psd1") -ErrorAction Stop
}
Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
$profiles=@{Default=(New-SemFixture 'Default');SEM02=(New-SemFixture 'SEM02')}
if ($profiles.Default.ProductVersion -cne 'product-01' -or $profiles.SEM02.ProductVersion -cne 'sem02-product-1.0' -or
    $profiles.Default.ConfigurationVersion -ceq $profiles.SEM02.ConfigurationVersion) { throw 'Perfis não isolados.' }
Write-Record 'SEM03_VERSION' ([pscustomobject]@{Default=$profiles.Default.ConfigurationVersion;SEM02=$profiles.SEM02.ConfigurationVersion;PersonalLayers='ExamplesOnly'})
$rows=@{Default=[Collections.Generic.List[object]]::new();SEM02=[Collections.Generic.List[object]]::new()}
$index=0
foreach ($case in $corpus.Cases) {
    $index++
    $order=if ($index%2 -eq 0) {@('SEM02','Default')} else {@('Default','SEM02')}
    foreach ($profile in $order) {
        $row=Invoke-SemCase $case $profiles[$profile] $profile
        $rows[$profile].Add($row)
        Write-Record 'SEM03_CASE' $row
    }
}
foreach ($profile in 'Default','SEM02') {
    if ($rows[$profile].Count -ne 34) { throw 'Avaliação incompleta.' }
    Write-Record 'SEM03_SUMMARY' (Get-SemSummary ($rows[$profile].ToArray()) $profile)
}
Assert-Workspace
Write-Output ('SEM03_BASELINE_OK casos=34 observacoes=68 duracao_ms='+$watch.ElapsedMilliseconds+'; workspace=preservado; qualidade ainda não homologada')
