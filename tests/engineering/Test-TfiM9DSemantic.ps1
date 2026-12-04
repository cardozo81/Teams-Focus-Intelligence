#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedTree,
    [ValidateSet('Both','Default','Complementary')][string]$Profile='Both'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$watch=[Diagnostics.Stopwatch]::StartNew()
trap {
    Write-Host ('FALHA M5-SEM-01 linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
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
$runner='tests/engineering/Test-TfiM9DSemantic.ps1'
$historical='tests/engineering/Test-TfiPilotM5Semantic.ps1'
if ([string](Invoke-SemGit @('rev-parse',($ExpectedCommit+':'+$historical))) -cne '09c6a8f728370e1adfa06a0afb3e3672a2704540') { throw 'Executor histórico divergente.' }
$corpusPath='tests/fixtures/semantic/corpus.v1.json'
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo M9D.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','src','config','contracts'))+@($runner,$corpusPath,'tests/fixtures/attention/profile.v1.json')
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
$tokens=$null; $errors=$null
$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $runner),[ref]$tokens,[ref]$errors)
if (@($errors).Count -ne 0) { throw 'Parser do executor reprovado.' }
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal=1' -f $files.Count)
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
    if ($Name -ceq 'Complementary') {
        $extra=Read-SemJson 'tests/fixtures/attention/profile.v1.json'
        if ($extra.Version -cne 'attention-evaluation-1.0') { throw 'Perfil complementar divergente.' }
        $general.Terms+=@($extra.Terms)
        $general.Version='sem01-complementary-1.0'
    }
    $configuration=@{
        ApplicationConfiguration=(Read-SemJson 'config/application.example.json')
        ChannelProfile=(Read-SemJson 'config/channel-profiles/teams.synthetic.json')
        ProductDefaults=(Read-SemJson 'config/dictionaries/product.default.json')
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
if ($corpus.Version -cne 'sem01-corpus-1.0' -or @($corpus.Cases).Count -ne 44) { throw 'Corpus divergente.' }
$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$categoryNames=@('ExclusiveGreeting','ExclusiveFarewell','ExclusiveThanks','SimpleAcknowledgment','Social','NonWork','Informational','InformationRequest','OperationalDemand','TechnicalDiscussion','Mixed','Inconclusive')
foreach ($case in $corpus.Cases) {
    if ($case.Id -cnotmatch '^SEM-[0-9]{3}$' -or -not $ids.Add($case.Id) -or $case.ExpectedCategory -cnotin $categoryNames -or
        ($null -ne $case.ExpectedPriority -and $case.ExpectedPriority -cnotin @('P1','P2','P3','P4','PX')) -or
        ($null -ne $case.ExpectedDecision -and $case.ExpectedDecision -cnotin @('Alert','Defer','Suppress','Inconclusive')) -or
        ($null -ne $case.AlertExpected -and $case.AlertExpected -cnotin @('Yes','No')) -or
        (($case.TextStatus -ceq 'Known') -ne ($null -ne $case.Text))) { throw 'Referência semântica inválida.' }
}
# Controle mínimo independente da fórmula e dos denominadores nulos.
$toy=@([pscustomobject]@{E='Yes';A='Yes'},[pscustomobject]@{E='No';A='Yes'},[pscustomobject]@{E='Yes';A='No'},[pscustomobject]@{E='No';A='No'},[pscustomobject]@{E=$null;A='Yes'})
$check=Get-Binary $toy 'E' 'A'
if ($check.TP -ne 1 -or $check.FP -ne 1 -or $check.TN -ne 1 -or $check.FN -ne 1 -or $check.Excluded -ne 1 -or $check.F1 -ne 0.5 -or $null -ne (Get-Ratio 0 0)) { throw 'Controle das métricas reprovado.' }
$profiles=@(if ($Profile -ceq 'Both') { 'Default'; 'Complementary' } else { $Profile })
$total=0
try {
    foreach ($name in 'Contracts','Configuration','Normalization','Integrity','MessageAnalysis','Classification','Attention') {
        Import-Module (Join-Path $root "src/modules/TFI.$name/TFI.$name.psd1") -ErrorAction Stop
    }
    foreach ($name in $profiles) {
        $fixture=New-SemFixture $name
        $rows=[Collections.Generic.List[object]]::new()
        foreach ($case in $corpus.Cases) {
            $source=$fixture.Source.PSObject.Copy()
            $source.EventId=$case.Id
            $source.DeliveryId='delivery-'+$case.Id
            foreach ($field in 'Text','TextStatus','Direction','ConversationKind','FormalMention') { $source.$field=$case.$field }
            $norm=ConvertTo-TfiCanonicalBatch -SourceEvents @($source) -SourceCapabilities $fixture.Capabilities -SnapshotJson $fixture.Snapshot -ProcessedAtUtc '2026-12-02T13:00:00Z'
            if ($norm.Error -or @($norm.Events).Count -ne 1) { throw ('Normalização: '+$case.Id) }
            $event=$norm.Events[0]
            # Cada item é uma observação independente: sem história ou supressão entre itens.
            $integrity=Resolve-TfiIntegrityBatch -CanonicalEvents @($event) -StateJson $null
            if ($integrity.Error -or @($integrity.Decisions).Count -ne 1 -or $integrity.Decisions[0].Decision.Decision -cne 'Accepted') { throw ('Integridade: '+$case.Id) }
            $analysis=Get-TfiMessageAnalysis $event $integrity.Decisions[0] $fixture.Snapshot
            if ($analysis.Error -or $analysis.State -cne 'Available') { throw ('Análise: '+$case.Id) }
            $classified=Get-TfiMessageClassification $analysis.Analysis $event $fixture.Snapshot
            if ($classified.Error -or $classified.State -cne 'Available') { throw ('Classificação: '+$case.Id) }
            $c=$classified.Classification
            $context=[pscustomobject]@{FocusState=$case.FocusState;EpisodeId=$null}
            $attention=Get-TfiAttentionDecision $event $integrity.Decisions[0] $c $fixture.Snapshot $context
            if ($attention.Error -or $attention.State -cne 'Available' -or $null -eq $attention.Attention) { throw ('Atenção: '+$case.Id) }
            $a=$attention.Attention
            if ($c.AiStatus -cne 'Disabled' -or $c.Responsibility -cne 'Unknown' -or $c.Priority -ceq 'P0' -or
                ($a.Decision -ceq 'Alert' -and ($case.Direction -cne 'Received' -or $case.TextStatus -cne 'Known'))) { throw ('Invariante de segurança: '+$case.Id) }
            $row=[pscustomobject]@{Profile=$name;Id=$case.Id;Group=$case.Group;ExpectedCategory=$case.ExpectedCategory;ActualCategory=$c.PrimaryCategory
                ExpectedPriority=$case.ExpectedPriority;ActualPriority=$c.Priority;ExpectedDecision=$case.ExpectedDecision;ActualDecision=$a.Decision
                ExpectedDemand=if ($case.ExpectedCategory -ceq 'Inconclusive') {$null} elseif ($case.ExpectedCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
                ActualDemand=if ($c.PrimaryCategory -ceq 'OperationalDemand') {'Yes'} else {'No'}
                ExpectedAlert=$case.AlertExpected;ActualAlert=if ($a.Decision -ceq 'Alert') {'Yes'} else {'No'}
                ExpectedP1Alert=if ($null -eq $case.AlertExpected) {$null} elseif ($case.AlertExpected -ceq 'Yes' -and $case.ExpectedPriority -ceq 'P1') {'Yes'} else {'No'}
                ActualP1Alert=if ($a.Decision -ceq 'Alert' -and $a.Priority -ceq 'P1') {'Yes'} else {'No'}
                ExpectedP2Alert=if ($null -eq $case.AlertExpected) {$null} elseif ($case.AlertExpected -ceq 'Yes' -and $case.ExpectedPriority -ceq 'P2') {'Yes'} else {'No'}
                ActualP2Alert=if ($a.Decision -ceq 'Alert' -and $a.Priority -ceq 'P2') {'Yes'} else {'No'}
                DemandSignal=$analysis.Analysis.DemandSignal;ReasonCodes=@($c.ReasonCodes);LimitationCodes=@($c.LimitationCodes);AttentionReason=$a.ReasonCode}
            $rows.Add($row)
            Write-Record 'SEM_CASE' $row
        }
        $n=$rows.Count
        if ($n -ne $corpus.Cases.Count) { throw 'Avaliação incompleta.' }
        $correct=@($rows | Where-Object { $_.ExpectedCategory -ceq $_.ActualCategory }).Count
        $abstained=@($rows | Where-Object { $_.ActualCategory -ceq 'Inconclusive' }).Count
        $known=@($rows | Where-Object { $_.ExpectedCategory -cne 'Inconclusive' }).Count
        $knownCorrect=@($rows | Where-Object { $_.ExpectedCategory -cne 'Inconclusive' -and $_.ExpectedCategory -ceq $_.ActualCategory }).Count
        $priorityRows=@($rows | Where-Object { $null -ne $_.ExpectedPriority })
        $decisionRows=@($rows | Where-Object { $null -ne $_.ExpectedDecision })
        $matrix=@($rows | Group-Object -Property ExpectedCategory,ActualCategory | ForEach-Object {
            [pscustomobject]@{Expected=$_.Group[0].ExpectedCategory;Actual=$_.Group[0].ActualCategory;Count=$_.Count}
        })
        if (($matrix | Measure-Object -Property Count -Sum).Sum -ne $n) { throw 'Matriz não reconciliada.' }
        $summary=[pscustomobject]@{Profile=$name;ConfigurationVersion=$fixture.ConfigurationVersion;CorpusVersion=$corpus.Version;N=$n
            CategoryExact=$correct;CategoryAgreement=(Get-Ratio $correct $n);KnownReferenceN=$known;KnownReferenceExact=$knownCorrect;KnownAgreement=(Get-Ratio $knownCorrect $known)
            Abstained=$abstained;AbstentionRate=(Get-Ratio $abstained $n);Coverage=(Get-Ratio ($n-$abstained) $n)
            Demand=(Get-Binary $rows 'ExpectedDemand' 'ActualDemand');Alert=(Get-Binary $rows 'ExpectedAlert' 'ActualAlert')
            P1Alert=(Get-Binary $rows 'ExpectedP1Alert' 'ActualP1Alert');P2Alert=(Get-Binary $rows 'ExpectedP2Alert' 'ActualP2Alert')
            Groups=@($rows | Group-Object -Property Group | ForEach-Object {
                $g=$_.Group
                [pscustomobject]@{Group=$_.Name;N=$g.Count;Exact=@($g | Where-Object { $_.ExpectedCategory -ceq $_.ActualCategory }).Count
                    Abstained=@($g | Where-Object { $_.ActualCategory -ceq 'Inconclusive' }).Count
                    Demand=(Get-Binary $g 'ExpectedDemand' 'ActualDemand');Alert=(Get-Binary $g 'ExpectedAlert' 'ActualAlert')}
            })
            PriorityN=$priorityRows.Count;PriorityExact=@($priorityRows | Where-Object { $_.ExpectedPriority -ceq $_.ActualPriority }).Count
            DecisionN=$decisionRows.Count;DecisionExact=@($decisionRows | Where-Object { $_.ExpectedDecision -ceq $_.ActualDecision }).Count
            P1ExpectedMiss=@($rows | Where-Object { $_.ExpectedPriority -ceq 'P1' -and ($_.ActualPriority -cne 'P1' -or $_.ActualDecision -cne 'Alert') }).Count
            P1Unexpected=@($rows | Where-Object { $null -ne $_.ExpectedPriority -and $_.ExpectedPriority -cne 'P1' -and $_.ActualPriority -ceq 'P1' }).Count
            P2ExpectedAlertMiss=@($rows | Where-Object { $_.ExpectedPriority -ceq 'P2' -and $_.ExpectedAlert -ceq 'Yes' -and $_.ActualDecision -cne 'Alert' }).Count
            Matrix=$matrix}
        Write-Record 'SEM_SUMMARY' $summary
        $total+=$n
    }
} finally { Assert-Workspace }
if ($total -ne ($profiles.Count*$corpus.Cases.Count)) { throw 'Contagem final divergente.' }
Write-Output ('STATUS: M5-SEM-01 MEDICAO_CONCLUIDA perfis={0} observacoes={1} ms={2} exit=0 workspace preservado; não implica homologação semântica.' -f $profiles.Count,$total,$watch.ElapsedMilliseconds)
exit 0
