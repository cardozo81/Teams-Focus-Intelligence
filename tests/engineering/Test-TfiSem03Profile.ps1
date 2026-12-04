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
    Write-Host ('FALHA SEM-03 profile linha={0} motivo={1}' -f $_.InvocationInfo.ScriptLineNumber,$_.Exception.Message)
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
$base='64a5662a64d4183011937a3542b23ae2a9fefac6'
Invoke-SemGit @('merge-base','--is-ancestor',$base,$ExpectedCommit) | Out-Null
if ([string](Invoke-SemGit @('rev-parse',($base+'^{tree}'))) -cne 'a02b6d29c3ef554793cae7cfcd06c16122cdea2e') { throw 'Árvore base divergente.' }
$runner='tests/engineering/Test-TfiSem03Profile.ps1'
$allowed=@('src/modules/TFI.Monitoring/TFI.Monitoring.psm1','src/PersistentSynthetic.ps1','src/Start-TfiSyntheticMonitor.ps1','config/monitor.synthetic.example.json','tests/engineering/Test-TfiSem03Profile.ps1','docs/engineering/TFI-SEM-03.md','docs/project/PROJECT-STATUS.md','CHANGELOG.md','docs/engineering/TFI-M8-OPERACAO.md')
$delta=@(Invoke-SemGit @('diff','--no-renames','--name-only',$base,$ExpectedCommit))
if ($delta.Count -ne $allowed.Count -or @($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'Delta fora do escopo de integração.' }
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$files=@(Invoke-SemGit @('ls-tree','-r','--name-only',$ExpectedCommit,'--','Start-TFI.ps1','src','config','contracts','synthetic-data'))+@($runner)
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
foreach ($path in @($runner,'src/modules/TFI.Monitoring/TFI.Monitoring.psm1','src/PersistentSynthetic.ps1','src/Start-TfiSyntheticMonitor.ps1')) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $path),[ref]$tokens,[ref]$errors)
    if (@($errors).Count -ne 0) { throw ('Parser focal reprovado: '+$path) }
}
Write-Output ('AMBIENTE: Windows {0}; PowerShell {1} {2}; {3} bits; SHA {4}; árvore {5}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSEdition,$PSVersionTable.PSVersion,(8*[IntPtr]::Size),$ExpectedCommit,$ExpectedTree)
Write-Output ('IDENTIDADE_OK arquivos={0}; parser focal=4' -f $files.Count)
function Read-SemJson([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root $Relative),$strictUtf8))
}
# Somente laboratório novo, com arquivos próprios fictícios. Não usa laboratório pessoal existente.
. (Join-Path $root 'src/PersistentSynthetic.ps1')
. (Join-Path $root 'src/MonitorPersonalization.ps1')
Import-Module (Join-Path $root 'src/modules/TFI.Monitoring/TFI.Monitoring.psd1') -ErrorAction Stop
$count=0
function Check([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw ('TFI_SEM03_PROFILE '+$Label) }
    $script:count++
    Write-Host ('APROVADO: '+$Label)
}
function Copy-Settings($Value) { ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value -Depth 8) }
function Write-Settings($Value) {
    [IO.File]::WriteAllText($settingsFile,(ConvertTo-Json -InputObject $Value -Depth 8),$strictUtf8)
}
function Read-State {
    $read=Open-TfiPersistence -Name $name -ReadOnly
    try { Get-TfiPersistenceState $read 'demo-01' } finally { Close-TfiPersistence $read }
}
function Read-Rows([string]$Version,[switch]$DemandOnly) {
    $read=Open-TfiPersistence -Name $name -ReadOnly
    try {
        $query=@{Store=$read;Instance='demo-01';Metric='REV_CLASSIFIED_COUNT';Configuration=$Version;PageSize=500}
        if ($DemandOnly) { $query.Category='OperationalDemand' }
        $page=Get-TfiPersistenceIndicators @query
        if ($null -ne $page.NextPage) { throw 'TFI_SEM03_PAGE' }
        @($page.Rows)
    } finally { Close-TfiPersistence $read }
}
function Read-History([string]$Version) {
    ConvertTo-Json -InputObject @(Read-Rows $Version) -Depth 8 -Compress
}
function Assert-Demand([string]$Version) {
    $found=@(Read-Rows $Version -DemandOnly | Where-Object { $_.value_status -ceq 'Observed' -and $_.metric_value -gt 0 })
    Check ($found.Count -gt 0) 'demanda operacional materializada na versão esperada'
}
$raw=Read-SemJson 'config/monitor.synthetic.example.json'
Check ((ConvertTo-TfiMonitorSettings $raw).ProductProfile -ceq 'product-01') 'template explícito mantém perfil legado'
$legacy=Copy-Settings $raw
$legacy.PSObject.Properties.Remove('ProductProfile')
Check ((ConvertTo-TfiMonitorSettings $legacy).ProductProfile -ceq 'product-01') 'arquivo anterior sem campo novo permanece válido'
$selected=Copy-Settings $raw
$selected.ProductProfile='sem02-product-1.0'
Check ((ConvertTo-TfiMonitorSettings $selected).ProductProfile -ceq 'sem02-product-1.0') 'perfil SEM-02 aceito explicitamente'
foreach ($invalid in @($null,'SEM02-product-1.0','../product.default.json','',42,@('product-01','sem02-product-1.0'))) {
    $bad=Copy-Settings $raw
    $bad.ProductProfile=$invalid
    $rejected=$false
    try { $null=ConvertTo-TfiMonitorSettings $bad } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_SETTINGS' }
    Check $rejected 'valor de perfil fora do catálogo recusado'
}
$bad=Copy-Settings $raw
$bad | Add-Member -NotePropertyName ProductPath -NotePropertyValue 'arbitrario.json'
$rejected=$false
try { $null=ConvertTo-TfiMonitorSettings $bad } catch { $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_SETTINGS' }
Check $rejected 'campo arbitrário continua recusado'

$name='m8-sem03-'+[guid]::NewGuid().ToString('N').Substring(0,16)
$start=Join-Path $root 'Start-TFI.ps1'
$legacy.BatchSize=1
$store=Open-TfiPersistence -Name $name -Create
try {
    $settingsFile=Join-Path $store.Directory 'monitor.json'
    $data=$strictUtf8.GetBytes((ConvertTo-Json -InputObject $legacy -Depth 8))
    $stream=[IO.File]::Open($settingsFile,'CreateNew','Write','None')
    try { $stream.Write($data,0,$data.Length);$stream.Flush($true) } finally { $stream.Dispose() }
} finally { Close-TfiPersistence $store }
$oldHash=(Get-FileHash -LiteralPath $settingsFile).Hash
$first=& $start -Name $name -MaxPolls 1
$old=$first.ConfigurationVersion
Check ($first.ProductProfile -ceq 'product-01' -and $old -ceq 'cfg-6fae402c12ea40cbcba5306812601e07e7938cd5154a3941c2bcf1eb38f136f0' -and
    $first.Critical -eq 1 -and $first.Analytical -eq 1 -and $first.ReportState -ceq 'Available') 'legado mantém identidade SEM03 e processa apenas primeira observação'
Check ((Get-FileHash -LiteralPath $settingsFile).Hash -ceq $oldHash) 'arquivo legado não migrado nem sobrescrito'
$history=Read-History $old
Check ($history -cne '[]') 'histórico legado identificado'
$general=Join-Path $first.DictionaryPath 'personal.general.json'
$teams=Join-Path $first.DictionaryPath 'personal.teams.json'
$generalHash=(Get-FileHash -LiteralPath $general).Hash
$teamsHash=(Get-FileHash -LiteralPath $teams).Hash
$selected.BatchSize=6
Write-Settings $selected
$selectedHash=(Get-FileHash -LiteralPath $settingsFile).Hash
$second=& $start -Name $name -MaxPolls 1
$sem=$second.ConfigurationVersion
Check ($second.ProductProfile -ceq 'sem02-product-1.0' -and $sem -ceq 'cfg-23e8fc515932ba93dcd2f2d8159cfcc93c10fc1e5ed4f740bd31f47141582471' -and
    $second.Critical -eq 7 -and $second.Analytical -eq 7 -and $second.Backlog -eq 0 -and $second.ReportState -ceq 'Available') 'seleção real na composição, novo snapshot e cursor retomado 7/7'
Check ((Read-History $old) -ceq $history) 'histórico legado não recalculado'
Assert-Demand $sem
$semHistory=Read-History $sem
Check ($semHistory -cne '[]' -and (Get-FileHash -LiteralPath $settingsFile).Hash -ceq $selectedHash -and
    (Get-FileHash -LiteralPath $general).Hash -ceq $generalHash -and (Get-FileHash -LiteralPath $teams).Hash -ceq $teamsHash) 'camadas e seleção preservadas'

$bad=Copy-Settings $selected
$bad.ProductProfile='perfil-inexistente'
Write-Settings $bad
$invalidHash=(Get-FileHash -LiteralPath $settingsFile).Hash
$before=Read-State
$rejected=$false
try { $null=& $start -Name $name -MaxPolls 1 } catch {
    $rejected=$_.Exception.GetBaseException().Message -ceq 'TFI_MON_SETTINGS_INVALID_FILE_SCHEMA_TFI_MON_SETTINGS'
}
$after=Read-State
Check ($rejected -and $before.cursor -ceq $after.cursor -and $before.generation -eq $after.generation -and
    $before.confirmed -eq $after.confirmed -and $before.projected -eq $after.projected -and
    (Get-FileHash -LiteralPath $settingsFile).Hash -ceq $invalidHash) 'perfil inválido falha fechada sem alterar cursor ou arquivo'
Write-Settings $legacy
$third=& $start -Name $name -MaxPolls 1
Check ($third.ProductProfile -ceq 'product-01' -and $third.ConfigurationVersion -ceq $old -and
    $third.Critical -eq 8 -and $third.Analytical -eq 8 -and (Read-History $sem) -ceq $semHistory) 'rollback prospectivo por configuração, sem apagar histórico SEM-02'
# Provar precedência de uma remoção e uma adição pessoais sobre o novo perfil, sem alterar dicionário de produto.
$personal=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($teams,$strictUtf8))
$personal.Version='personal-sem03-test-02'
$personal.RemoveTermIds+=@('sem02-demand-02')
$personal.Terms+=@([pscustomobject]@{Id='sem03-test-imperative';Category='Demand';Mode='Phrase';Pattern='envie o';IgnoreCase=$true;IgnoreAccents=$false;IgnorePunctuation=$false;Enabled=$true})
[IO.File]::WriteAllText($teams,(ConvertTo-Json -InputObject $personal -Depth 8),$strictUtf8)
$editedHash=(Get-FileHash -LiteralPath $teams).Hash
$selected.BatchSize=3
Write-Settings $selected
$fourth=& $start -Name $name -MaxPolls 1
Check ($fourth.ProductProfile -ceq 'sem02-product-1.0' -and $fourth.ConfigurationVersion -cne $sem -and
    $fourth.ConfigurationVersion -cne $old -and $fourth.Critical -eq 11 -and $fourth.Analytical -eq 11 -and
    $fourth.Backlog -eq 0 -and $fourth.ReportState -ceq 'Available') 'personalização por canal integrada ao perfil novo, 11/11'
Assert-Demand $fourth.ConfigurationVersion
$store=Open-TfiPersistence -Name $name
try {
    $layers=Get-TfiMonitorDictionaries $store $name $root
    $now=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
    $session=New-TfiSyntheticPersistenceSession $store -UserGeneral $layers.General -UserChannel $layers.Teams -AsOfUtc $now -ProductProfile 'sem02-product-1.0'
    $terms=@($session.Snapshot.Terms)
    Check ($session.Snapshot.EffectiveConfiguration.ConfigurationVersion -ceq $fourth.ConfigurationVersion -and
        @($terms | Where-Object { $_.Definition.Id -ceq 'sem02-demand-02' }).Count -eq 0 -and
        @($terms | Where-Object { $_.Definition.Id -ceq 'sem03-test-imperative' -and $_.Origin -ceq 'UserChannel' }).Count -eq 1) 'remoção e adição do usuário prevalecem no snapshot'
} finally { Close-TfiPersistence $store }
Check ((Get-FileHash -LiteralPath $teams).Hash -ceq $editedHash -and
    (Get-FileHash -LiteralPath $general).Hash -ceq $generalHash -and (Read-History $sem) -ceq $semHistory) 'arquivos pessoais e histórico da versão anterior preservados'
Assert-Workspace
Write-Output ('SEM03_PROFILE_OK casos='+$count+' duracao_ms='+$watch.ElapsedMilliseconds+'; workspace=preservado; laboratório sintético='+$name)
