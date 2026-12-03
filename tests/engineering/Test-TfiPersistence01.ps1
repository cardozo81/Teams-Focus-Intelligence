#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ExpectedCommit,
    [Parameter(Mandatory=$true)][string]$ExpectedTree,
    [ValidateSet('Inventory','Core','Equivalence','Benchmark','Lifecycle')][string]$Stage='Inventory',
    [ValidateSet('WindowsNative','Embedded')][string]$Provider='WindowsNative',
    [string]$WindowsNativeSha256='',
    [string]$DependencyDirectory='C:\IA-PROJETOS\dependencies\TFI-PERSIST-01',
    [string]$NativeSha256='',
    [ValidateSet('Seed','CrashCritical','RecoverCritical','CrashProjection','RecoverProjection','EmbeddedRoundTrip','NativeVerify')][string]$LifecycleAction='Seed',
    [string]$LifecycleId='',
    [ValidateSet('WAL','DELETE')][string]$Journal='WAL'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$expectedRoot='C:\IA-PROJETOS\github\Teams-Focus-Intelligence'
$script:passed=0
function Check([string]$Name,[bool]$Condition) {
    if (-not $Condition) { throw ('FALHA: '+$Name) }
    $script:passed++
    Write-Host ('CASO {0} aprovado: {1}' -f $script:passed,$Name)
}
function Git-Text([string[]]$Arguments) {
    $output=@(& git.exe -C $root @Arguments)
    if ($LASTEXITCODE -ne 0) { throw ('Git recusou '+$Arguments[0]) }
    return ($output -join "`n")
}
function Assert-LocalPath([string]$Path) {
    $p=[IO.Path]::GetFullPath($Path)
    $drive=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($p))
    if ($drive.DriveType -ne [IO.DriveType]::Fixed) { throw 'Caminho deve estar em disco local fixo.' }
    $item=Get-Item -LiteralPath $p -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Caminho redirecionado.' }
    $parent=if ($item -is [IO.FileInfo]) { $item.Directory } else { $item.Parent }
    while ($null -ne $parent) {
        if (-not $parent.Exists -or ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Ancestral redirecionado.' }
        $parent=$parent.Parent
    }
}
function Assert-PhysicalGitFile([string]$Relative) {
    $file=Join-Path $root $Relative
    Assert-LocalPath $file
    $blob=Git-Text @('rev-parse',($ExpectedCommit+':'+$Relative))
    $physical=Git-Text @('hash-object','--no-filters','--',$file)
    if ($physical -cne $blob) { throw ('Bytes físicos divergentes: '+$Relative) }
    if ($Relative -match '\.cs$') {
        $bytes=[IO.File]::ReadAllBytes($file)
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { throw 'BOM inesperado no C#.' }
        $null=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    }
    if ($Relative -match '\.(ps1|psm1|psd1)$') {
        $b=[IO.File]::ReadAllBytes($file)
        if ($b.Length -lt 3 -or $b[0] -ne 239 -or $b[1] -ne 187 -or $b[2] -ne 191) { throw ('BOM ausente: '+$Relative) }
        $null=[Text.UTF8Encoding]::new($false,$true).GetString($b)
        $tokens=$null;$errors=$null
        $null=[System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
        if ($errors.Count -ne 0) { throw ('Parser: '+$Relative) }
    }
}
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=[Security.Principal.WindowsPrincipal]::new($identity)
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Exige Windows PowerShell Desktop 5.1 x64 sem elevação.' }
if ($root -ine $expectedRoot -or (Git-Text @('rev-parse','--show-toplevel')).Replace('/','\') -ine $expectedRoot) { throw 'Workspace incorreto.' }
Assert-LocalPath $root
if ((Git-Text @('remote','get-url','origin')) -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence.git' -and (Git-Text @('remote','get-url','origin')) -cne 'https://github.com/cardozo81/Teams-Focus-Intelligence') { throw 'Origem inesperada.' }
if ((Git-Text @('branch','--show-current')) -cne 'main' -or (Git-Text @('status','--porcelain=v1','--untracked-files=all'))) { throw 'Branch ou workspace incompatível.' }
if ((Git-Text @('rev-parse','HEAD')) -cne $ExpectedCommit -or (Git-Text @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or (Git-Text @('rev-parse','origin/main')) -cne $ExpectedCommit) { throw 'SHA, árvore ou origin/main divergente.' }
$files=@('tests/engineering/Test-TfiPersistence01.ps1','tests/engineering/persistence/TFI.Persistence.Proof.psm1','tests/engineering/persistence/schema-v1.sql')
$files+=@('tests/engineering/persistence/WindowsNativeBridge.cs')
if ($Provider -ceq 'Embedded') { $files+=@('tests/engineering/persistence/EmbeddedLoader.cs') }
if ($Stage -ceq 'Lifecycle') { $files+=@('tests/engineering/persistence/Invoke-PersistLifecycle.ps1') }
if ($Stage -ceq 'Equivalence') {
    $files+=@((Git-Text @('ls-tree','-r','--name-only',$ExpectedCommit,'src/modules','src/adapters/input/TFI.Source.Synthetic','config','contracts','tests/fixtures/attention','tests/engineering/Perf02.Corpus.ps1')) -split "`n" | Where-Object { $_ })
}
foreach ($file in $files) { Assert-PhysicalGitFile $file }
Write-Host ('AMBIENTE: Windows {0}; PS {1}; x64; SHA {2}; árvore {3}; arquivos {4}' -f [Environment]::OSVersion.Version,$PSVersionTable.PSVersion,$ExpectedCommit,$ExpectedTree,$files.Count)
$release=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release).Release
Write-Host ('.NET Framework Release={0}; política efetiva={1}' -f $release,(Get-ExecutionPolicy))
if ($release -lt 461308) { throw '.NET Framework 4.7.1 ou superior não demonstrado.' }
$effectiveVersion=''
if ($Provider -ceq 'WindowsNative') {
    if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'Integração nativa não autorizada neste LanguageMode; sem fallback.' }
    $winDll=Join-Path ([Environment]::SystemDirectory) 'winsqlite3.dll'
    Assert-LocalPath $winDll
    $sig=Get-AuthenticodeSignature -LiteralPath $winDll
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '(?i)(^|,\s*)O=Microsoft Corporation(,|$)' -or $sig.SignerCertificate.Subject -notmatch '(?i)(^|,\s*)CN=Microsoft Windows(,|$)') { throw 'Identidade Microsoft Windows não confirmada.' }
    $observed=(Get-FileHash -LiteralPath $winDll -Algorithm SHA256).Hash
    Write-Host ('WINDOWS_NATIVE path={0}; arquivo={1}; SHA256={2}; assinatura={3}' -f $winDll,(Get-Item -LiteralPath $winDll).VersionInfo.FileVersion,$observed,$sig.Status)
    if ($Stage -ceq 'Inventory') {
        Write-Host 'INVENTORY_ONLY; WindowsNative; nenhum DLL carregado.'
        if ((Git-Text @('status','--porcelain=v1','--untracked-files=all'))) { throw 'Workspace alterado.' }
        return
    }
    if ($WindowsNativeSha256 -notmatch '^[A-Fa-f0-9]{64}$' -or $observed -ine $WindowsNativeSha256) { throw 'Identidade nativa desta estação difere do diagnóstico autorizado.' }
    if (@((Get-Process -Id $PID).Modules | Where-Object { $_.ModuleName -in @('winsqlite3.dll','e_sqlite3.dll','sqlite3.dll','SQLite.Interop.dll') }).Count -ne 0) { throw 'SQLite já carregado; use processo limpo.' }
    if ('Tfi.Persistence.Proof.NativeConnection' -as [type]) { throw 'Ponte já carregada; use processo limpo.' }
    $source=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'persistence/WindowsNativeBridge.cs'),[Text.UTF8Encoding]::new($false,$true))
    # Prova no ambiente de desenvolvimento: respeitar bloqueio do Add-Type/compilador.
    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop
    $number=[Tfi.Persistence.Proof.NativeConnection]::VersionNumber()
    $modules=@((Get-Process -Id $PID).Modules | Where-Object { $_.ModuleName -ieq 'winsqlite3.dll' })
    if ($modules.Count -ne 1 -or $modules[0].FileName -ine $winDll -or (Get-FileHash -LiteralPath $winDll -Algorithm SHA256).Hash -ine $observed) { throw 'Binário efetivamente carregado não corresponde ao Windows.' }
    if ($number -lt 3051003 -or $number -ge 4000000) { throw 'Versão SQLite fora da faixa focal homologável (3.51.3 a 3.x).' }
    $smoke=[Tfi.Persistence.Proof.NativeConnection]::new(':memory:',$true)
    try {
        $effectiveVersion=[string]$smoke.Execute('SELECT sqlite_version()',@{},'Scalar',$null)
        if ($effectiveVersion -notmatch '^3\.\d+\.\d+$') { throw 'Versão SQLite efetiva inválida.' }
        $v=[version]$effectiveVersion
        if (($v.Major*1000000+$v.Minor*1000+$v.Build) -ne $number) { throw 'Versões efetivas divergentes.' }
        Write-Host ('PROVEDOR WindowsNative; SQLite efetivo={0}; caminho confirmado.' -f $effectiveVersion)
    } finally { $smoke.Dispose() }
} else {
    if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'Integração embarcada não autorizada neste LanguageMode.' }
    $dep=[IO.Path]::GetFullPath($DependencyDirectory)
    if ($dep -ine 'C:\IA-PROJETOS\dependencies\TFI-PERSIST-01') { throw 'Diretório de dependências não previsto.' }
    $native=Join-Path $dep 'sqlite3.dll'
    $available=Test-Path -LiteralPath $native -PathType Leaf
    if ($available) {
        Assert-LocalPath $native
        $observed=(Get-FileHash -LiteralPath $native -Algorithm SHA256).Hash
        Write-Host ('EMBEDDED observado path={0}; SHA256={1}' -f $native,$observed)
    }
    if ($Stage -ceq 'Inventory') {
        Write-Host ('INVENTORY_ONLY; Embedded; arquivo presente={0}; nenhum DLL carregado.' -f $available)
        if ((Git-Text @('status','--porcelain=v1','--untracked-files=all'))) { throw 'Workspace alterado.' }
        return
    }
    $approved='4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea'
    if (-not $available -or $NativeSha256 -ine $approved -or $observed -ine $approved) { throw 'DLL embarcado ou hash aprovado ausente/divergente.' }
    $acl=Get-Acl -LiteralPath $dep
    $rules=@($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
    if (-not $acl.AreAccessRulesProtected -or $rules.Count -ne 1 -or $rules[0].IdentityReference -ne $identity.User -or $rules[0].AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow -or $acl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $identity.User) { throw 'ACL exclusiva de dependência não confirmada.' }
    $fileAcl=Get-Acl -LiteralPath $native
    $fileRules=@($fileAcl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
    if ($fileRules.Count -ne 1 -or $fileRules[0].IdentityReference -ne $identity.User -or $fileRules[0].AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow -or $fileAcl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $identity.User) { throw 'ACL do DLL não confirmada.' }
    if (@((Get-Process -Id $PID).Modules | Where-Object { $_.ModuleName -in @('winsqlite3.dll','e_sqlite3.dll','sqlite3.dll','SQLite.Interop.dll') }).Count -ne 0) { throw 'SQLite já carregado; use processo limpo.' }
    if ('Tfi.Persistence.Proof.NativeConnection' -as [type]) { throw 'Ponte já carregada; use processo limpo.' }
    $source=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'persistence/WindowsNativeBridge.cs'),[Text.UTF8Encoding]::new($false,$true))
    $needle='private const string Dll = "winsqlite3.dll";'
    if ([regex]::Matches($source,[regex]::Escape($needle)).Count -ne 1 -or $native -match '["\r\n]') { throw 'Ponte ou caminho inesperado.' }
    $source=$source.Replace($needle,('private const string Dll = @"'+$native+'";'))
    $loader=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'persistence/EmbeddedLoader.cs'),[Text.UTF8Encoding]::new($false,$true))
    Add-Type -TypeDefinition ($source+"`n"+$loader) -Language CSharp -ErrorAction Stop
    # Pré-carrega caminho absoluto; dependências somente de System32.
    [Tfi.Persistence.Proof.EmbeddedLoader]::Load($native)
    $modules=@((Get-Process -Id $PID).Modules | Where-Object { $_.ModuleName -ieq 'sqlite3.dll' })
    if ($modules.Count -ne 1 -or $modules[0].FileName -ine $native -or (Get-FileHash -LiteralPath $native -Algorithm SHA256).Hash -ine $approved) { throw 'Identidade embarcada carregada divergente.' }
    if ([Tfi.Persistence.Proof.NativeConnection]::VersionNumber() -ne 3054001) { throw 'Versão embarcada diferente da fixada.' }
    $smoke=[Tfi.Persistence.Proof.NativeConnection]::new(':memory:',$true)
    try {
        $effectiveVersion=[string]$smoke.Execute('SELECT sqlite_version()',@{},'Scalar',$null)
        if ($effectiveVersion -cne '3.54.1') { throw 'Versão SQL embarcada divergente.' }
        $actual=@((Get-Process -Id $PID).Modules | Where-Object { $_.ModuleName -in @('winsqlite3.dll','e_sqlite3.dll','sqlite3.dll','SQLite.Interop.dll') })
        if ($actual.Count -ne 1 -or $actual[0].FileName -ine $native) { throw 'Módulo efetivo embarcado não exclusivo.' }
        Write-Host ('PROVEDOR Embedded; SQLite efetivo={0}; DLL único e caminho confirmado.' -f $effectiveVersion)
    } finally { $smoke.Dispose() }
}
Import-Module (Join-Path $PSScriptRoot 'persistence/TFI.Persistence.Proof.psm1') -Scope Local -ErrorAction Stop
Set-PersistProofProvider -Provider $Provider -EffectiveVersion $effectiveVersion
# Raiz sintética exclusiva, autorizada apenas para este ensaio; nada em diretórios de clientes.
$local=[IO.Path]::GetFullPath([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData))
Assert-LocalPath $local
if ($local.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Raiz de ensaio no repositório.' }
$reuse=$false
if ($Stage -ceq 'Lifecycle') {
    if ($Journal -cne 'WAL' -or $LifecycleId -cnotmatch '^[0-9a-f]{32}$') { throw 'Identidade de ciclo sintético ou journal inválido.' }
    if (($LifecycleAction -ceq 'EmbeddedRoundTrip' -and $Provider -cne 'Embedded') -or ($LifecycleAction -cne 'EmbeddedRoundTrip' -and $Provider -cne 'WindowsNative')) { throw 'Provedor incompatível com etapa de ciclo.' }
    $lab=Join-Path $local ('TFI-Persist01-Lifecycle-'+$LifecycleId)
    $reuse=$LifecycleAction -cne 'Seed'
} else {
    if ($LifecycleId) { throw 'Identidade de ciclo fora da etapa Lifecycle.' }
    $lab=Join-Path $local ('TFI-Persist01-Lab-'+[guid]::NewGuid().ToString('N'))
}
if (-not $reuse -and (Test-Path -LiteralPath $lab)) { throw 'Raiz de ensaio preexistente.' }
if ($reuse -and -not (Test-Path -LiteralPath $lab -PathType Container)) { throw 'Raiz de ciclo inexistente.' }
$security=[Security.AccessControl.DirectorySecurity]::new()
$security.SetAccessRuleProtection($true,$false)
$security.SetOwner($identity.User)
$rule=[Security.AccessControl.FileSystemAccessRule]::new($identity.User,[Security.AccessControl.FileSystemRights]::FullControl,([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),[Security.AccessControl.PropagationFlags]::None,[Security.AccessControl.AccessControlType]::Allow)
$security.AddAccessRule($rule)
if (-not $reuse) { $null=[IO.Directory]::CreateDirectory($lab,$security) }
Assert-LocalPath $lab
$acl=Get-Acl -LiteralPath $lab
$rules=@($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
if (-not $acl.AreAccessRulesProtected -or $rules.Count -ne 1 -or $rules[0].IdentityReference -ne $identity.User -or $rules[0].AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow) { throw 'ACL exclusiva não confirmada.' }
if ($acl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $identity.User) { throw 'Proprietário do laboratório não confirmado.' }
if ($Stage -ceq 'Lifecycle') {
    $marker=Join-Path $lab 'synthetic-cycle.txt'
    $markerText='TFI-PERSIST-01/SYNTHETIC/'+$ExpectedCommit+'/'+$LifecycleId
    if (-not $reuse) {
        [IO.File]::WriteAllText($marker,$markerText,[Text.UTF8Encoding]::new($false,$true))
    } else {
        Assert-LocalPath $marker
        if ([IO.File]::ReadAllText($marker,[Text.UTF8Encoding]::new($false,$true)) -cne $markerText) { throw 'Marcador sintético incompatível.' }
        foreach ($item in @(Get-ChildItem -LiteralPath $lab -Force)) {
            if ($item.PSIsContainer -or $item.Name -cnotin @('synthetic-cycle.txt','proof.sqlite','proof.sqlite-wal','proof.sqlite-shm','proof.sqlite-journal','handoff.sqlite','handoff.sqlite-wal','handoff.sqlite-shm','handoff.sqlite-journal','handoff-return.sqlite','handoff-return.sqlite-wal','handoff-return.sqlite-shm','handoff-return.sqlite-journal')) { throw 'Artefato estranho no laboratório de ciclo.' }
            Assert-LocalPath $item.FullName
            $fileAcl=Get-Acl -LiteralPath $item.FullName
            $fileRules=@($fileAcl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
            if ($fileRules.Count -ne 1 -or $fileRules[0].IdentityReference -ne $identity.User -or $fileRules[0].AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow -or $fileAcl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $identity.User) { throw 'ACL de artefato de ciclo incompatível.' }
        }
    }
}
Write-Host ('LAB sintético: '+$lab)
$db=Join-Path $lab 'proof.sqlite'
$c=$null
function Scalar([string]$Sql,[hashtable]$P=@{}) { Invoke-PersistSql $c $null $Sql $P Scalar }
function Expect-Abort([scriptblock]$Action,[string]$Code) {
    $caught=$false
    try { $null=& $Action } catch { if ($_.Exception.Message -cne $Code) { throw };$caught=$true }
    if (-not $caught) { throw ('Falha esperada não ocorreu: '+$Code) }
}
function Drain([string]$Instance) { while (Invoke-PersistProjection $c $Instance) {} }
function Verify-Db {
    Check 'integridade SQLite' ((Scalar 'PRAGMA integrity_check') -ceq 'ok')
    Check 'integridade referencial' ($null -eq (Invoke-PersistSql $c $null 'PRAGMA foreign_key_check' @{} Row))
}
function Check-Reconciliation {
    $bad=Scalar @'
SELECT count(*) FROM consolidated_metric m
WHERE m.current_count<>(SELECT count(*) FROM metric_contribution s WHERE s.instance=m.instance AND s.group_id=m.group_id AND s.config_version=m.config_version AND s.period_utc=m.period_utc)
OR m.observed<>(SELECT count(*) FROM metric_contribution s WHERE s.instance=m.instance AND s.group_id=m.group_id AND s.config_version=m.config_version AND s.period_utc=m.period_utc AND s.value_status='Observed')
OR m.unknown_count<>(SELECT count(*) FROM metric_contribution s WHERE s.instance=m.instance AND s.group_id=m.group_id AND s.config_version=m.config_version AND s.period_utc=m.period_utc AND s.value_status='Unknown')
OR m.unavailable<>(SELECT count(*) FROM metric_contribution s WHERE s.instance=m.instance AND s.group_id=m.group_id AND s.config_version=m.config_version AND s.period_utc=m.period_utc AND s.value_status='Unavailable')
OR m.alerts<>coalesce((SELECT sum(s.alert) FROM metric_contribution s WHERE s.instance=m.instance AND s.group_id=m.group_id AND s.config_version=m.config_version AND s.period_utc=m.period_utc),0)
OR m.greetings<>coalesce((SELECT sum(s.greeting) FROM metric_contribution s WHERE s.instance=m.instance AND s.group_id=m.group_id AND s.config_version=m.config_version AND s.period_utc=m.period_utc),0)
OR m.deliveries<>(SELECT count(*) FROM delivery d JOIN projection_work w USING(instance,delivery_id) JOIN projection_cursor p USING(instance) WHERE w.new_delivery=1 AND w.seq<=p.projected_seq AND d.instance=m.instance AND d.group_id=m.group_id AND d.config_version=m.config_version AND d.period_utc=m.period_utc)
'@
    Check 'reconciliação independente estoque/entregas' ($bad -eq 0)
    Check 'nenhum estoque sem acumulador' ((Scalar 'SELECT count(*) FROM metric_contribution s LEFT JOIN consolidated_metric m USING(instance,group_id,config_version,period_utc) WHERE m.instance IS NULL') -eq 0)
    Check 'nenhuma entrega projetada sem acumulador' ((Scalar 'SELECT count(*) FROM delivery d JOIN projection_work w USING(instance,delivery_id) JOIN projection_cursor p USING(instance) LEFT JOIN consolidated_metric m ON m.instance=d.instance AND m.group_id=d.group_id AND m.config_version=d.config_version AND m.period_utc=d.period_utc WHERE w.new_delivery=1 AND w.seq<=p.projected_seq AND m.instance IS NULL') -eq 0)
}
function Stats([string]$Name,[double[]]$Values) {
    $sorted=@($Values | Sort-Object)
    $index=[int][Math]::Ceiling($sorted.Count*0.95)-1
    Write-Host ([string]::Format([Globalization.CultureInfo]::InvariantCulture,'TEMPO {0} N={1} P95_ms={2:F3} max_ms={3:F3}',$Name,$sorted.Count,$sorted[$index],$sorted[-1]))
}
try {
    if ($Stage -ceq 'Lifecycle') {
        # Script focal usa as funções e variáveis de prova no mesmo escopo.
        . (Join-Path $PSScriptRoot 'persistence/Invoke-PersistLifecycle.ps1')
        Write-Host ('PERSIST01_STAGE=Lifecycle; action={0}; casos={1}; provider={2}; SQLite={3}; SEM_FALHAS' -f $LifecycleAction,$script:passed,$Provider,$effectiveVersion)
        return
    }
    $c=Open-PersistLab $db -Initialize -Journal $Journal
    Add-PersistInstance $c 'lab-a'
    if ($Stage -ceq 'Core') {
        if ($Provider -in @('WindowsNative','Embedded')) {
            $sample="Ação 'ç' 漢字 "+[char]0xD83D+[char]0xDE00+"; SELECT 1"
            $row=Invoke-PersistSql $c $null 'SELECT @s AS txt,@n AS big,@x AS nullable,@e AS empty,@f AS real_value' @{s=$sample;n=[long]::MaxValue;x=$null;e='';f=0.25} Row
            Check 'porta nativa: Unicode e texto parametrizado' ($row.txt -ceq $sample)
            Check 'porta nativa: Int64 sem perda' ($row.big -is [long] -and $row.big -eq [long]::MaxValue)
            Check 'porta nativa: NULL, vazio e REAL distintos' ($null -eq $row.nullable -and $row.empty -is [string] -and $row.empty.Length -eq 0 -and $row.real_value -eq 0.25)
            $missing=$false
            try { $null=Invoke-PersistSql $c $null 'SELECT @missing' @{} Scalar } catch { if ($_.Exception.Message -notmatch 'Parâmetro SQL ausente') { throw };$missing=$true }
            Check 'porta nativa: parâmetro ausente bloqueado' $missing
            $multiple=$false
            try { $null=Invoke-PersistSql $c $null 'SELECT 1 AS v UNION ALL SELECT 2' @{} Row } catch { if ($_.Exception.Message -notmatch 'mais de uma linha') { throw };$multiple=$true }
            Check 'porta nativa: consulta Row não trunca múltiplas linhas' $multiple
            Check 'porta nativa: conexão utilizável após erro' ((Scalar 'SELECT 42') -eq 42)
            $wrapped=Join-Path $lab 'wrapped-ação.sqlite'
            $wrappedResult=Invoke-PersistSql $c $null 'SELECT @p AS path,@n AS number,@z AS nullable' @{p=$wrapped;n=[PSObject]::AsPSObject([long]::MaxValue);z=$null} Row
            Check 'porta nativa: valores de cmdlet e PSObject preservam tipos CLR' ($wrappedResult.path -ceq $wrapped -and $wrappedResult.number -is [long] -and $wrappedResult.number -eq [long]::MaxValue -and $null -eq $wrappedResult.nullable)
            $unsupported=$false
            try { $null=Invoke-PersistSql $c $null 'SELECT @v' @{v=[datetime]::UtcNow} Scalar } catch { if ($_.Exception.Message -notmatch 'Tipo de parâmetro não suportado') { throw };$unsupported=$true }
            Check 'porta nativa: tipo CLR não suportado continua bloqueado' $unsupported
        }
        Add-PersistInstance $c 'lab-b'
        $p1=New-PersistInput lab-a 1 d1 Event 1 -Greeting 1 -Alert 1
        Check 'confirma chegada crítica' ((Add-PersistArrival $c $p1) -ceq 'Accepted')
        Check 'cursor crítico independente da projeção' ((Scalar "SELECT confirmed_seq FROM channel_cursor WHERE instance='lab-a'") -eq 1 -and (Scalar "SELECT projected_seq FROM projection_cursor WHERE instance='lab-a'") -eq 0)
        $p2=New-PersistInput lab-a 2 d2 Event 2 -Previous 1 -Group group-02 -Config cfg-02 -Period '2026-12-03T03:00:00Z' -Status Unknown
        Expect-Abort { Add-PersistArrival $c $p2 -AbortBeforeCommit } 'TFI_PERSIST_ABORT_CRITICAL'
        Check 'rollback crítico deixa cursor e revisão anteriores' ((Scalar 'SELECT count(*) FROM delivery') -eq 1 -and (Scalar "SELECT confirmed_seq FROM channel_cursor WHERE instance='lab-a'") -eq 1)
        $c.Dispose();$c=Open-PersistLab $db
        Check 'retomada preserva journal' ((Scalar 'PRAGMA journal_mode') -ieq $Journal)
        Check 'reentrega após rollback' ((Add-PersistArrival $c $p2) -ceq 'Accepted')
        Check 'replay de posição após commit' ((Add-PersistArrival $c $p2) -ceq 'Replay')
        $p3=$p2.Clone();$p3.seq=3
        Check 'replay em nova posição não reaplica entrega' ((Add-PersistArrival $c $p3) -ceq 'Replay')
        Check 'projeção primeiro item' (Invoke-PersistProjection $c lab-a)
        Expect-Abort { Invoke-PersistProjection $c lab-a -AbortBeforeCommit } 'TFI_PERSIST_ABORT_PROJECTION'
        Check 'rollback analítico preserva saldo e cursor' ((Scalar 'SELECT sum(greetings) FROM consolidated_metric') -eq 1 -and (Scalar "SELECT projected_seq FROM projection_cursor WHERE instance='lab-a'") -eq 1)
        $c.Dispose();$c=Open-PersistLab $db
        Drain lab-a
        Check 'retração de grupo/janela/configuração' ((Scalar "SELECT current_count FROM consolidated_metric WHERE group_id='group-01'") -eq 0 -and (Scalar "SELECT unknown_count FROM consolidated_metric WHERE group_id='group-02'") -eq 1)
        Check 'desconhecido não se transforma em zero observado' ($null -eq (Scalar "SELECT greeting_rate FROM projection_snapshot WHERE group_id='group-02'"))
        $p4=New-PersistInput lab-a 4 d4 Event 2 -Action None
        Check 'nova entrega de revisão conhecida' ((Add-PersistArrival $c $p4) -ceq 'Accepted')
        $p5=New-PersistInput lab-a 5 d5 Event 3 -Action Retract -Previous 2
        Check 'tombstone' ((Add-PersistArrival $c $p5) -ceq 'Accepted')
        $p6=New-PersistInput lab-a 6 d6 event 1 -Greeting 0
        Check 'identidade ordinal distingue maiúsculas' ((Add-PersistArrival $c $p6) -ceq 'Accepted')
        $p7=New-PersistInput lab-a 7 d7 another 1 -Status Unavailable
        Check 'indisponível explícito' ((Add-PersistArrival $c $p7) -ceq 'Accepted')
        $other=New-PersistInput lab-b 1 d1 Event 1 -Greeting 1
        Check 'identidades iguais em instâncias distintas' ((Add-PersistArrival $c $other) -ceq 'Accepted')
        $conflict=New-PersistInput lab-a 8 d1 Event 1 -Greeting 0
        Expect-Abort { Add-PersistArrival $c $conflict } 'Entrega contraditória.'
        Check 'conflito não avança cursor' ((Scalar "SELECT confirmed_seq FROM channel_cursor WHERE instance='lab-a'") -eq 7)
        $gap=New-PersistInput lab-a 9 d9 gap 1
        Expect-Abort { Add-PersistArrival $c $gap } 'Lacuna no cursor sintético.'
        Drain lab-a;Drain lab-b
        Check 'estoque vigente e tombstone' ((Scalar 'SELECT sum(current_count) FROM consolidated_metric') -eq 3 -and (Scalar 'SELECT count(*) FROM event_head WHERE tombstone=1') -eq 1)
        Check 'zero, desconhecido e indisponível não misturados' ((Scalar "SELECT sum(observed) FROM consolidated_metric") -eq 2 -and (Scalar 'SELECT sum(unavailable) FROM consolidated_metric') -eq 1 -and (Scalar 'SELECT sum(unknown_count) FROM consolidated_metric') -eq 0)
        Check 'outbox idempotente somente simulada' ((Scalar 'SELECT count(*) FROM attention_outbox') -eq 1)
        Check 'entregas e replay' ((Scalar 'SELECT sum(deliveries) FROM consolidated_metric') -eq 7 -and (Scalar 'SELECT count(*) FROM projection_work') -eq 8)
        Check 'projeção drenada' ((Scalar 'SELECT max(confirmed_seq-projected_seq) FROM channel_cursor JOIN projection_cursor USING(instance)') -eq 0)
        Check-Reconciliation
        Verify-Db
        $fkRejected=$false
        try { Invoke-PersistSql $c $null 'INSERT INTO event_head VALUES(@i,@e,1,0)' @{i='lab-a';e='missing-revision'} } catch { if ($_.Exception.Message -notmatch '(?i)foreign key') { throw };$fkRejected=$true }
        Check 'FK rejeita cabeça sem revisão' ($fkRejected -and (Scalar "SELECT count(*) FROM event_head WHERE event_id='missing-revision'") -eq 0)
        # Snapshot consistente pela operação nativa VACUUM INTO, nunca copiar o DB sem WAL.
        $backup=Join-Path $lab 'backup.sqlite'
        Invoke-PersistSql $c $null 'VACUUM INTO @file' @{file=$backup}
        $restored=Open-PersistLab $backup
        try {
            Check 'backup/restauração consistente' ((Invoke-PersistSql $restored $null 'PRAGMA integrity_check' @{} Scalar) -ceq 'ok' -and (Invoke-PersistSql $restored $null 'SELECT sum(deliveries) FROM consolidated_metric' @{} Scalar) -eq 7)
            $tx=$restored.BeginTransaction()
            try {
                Invoke-PersistSql $restored $tx 'ALTER TABLE channel_instance ADD COLUMN synthetic_note TEXT'
                Invoke-PersistSql $restored $tx 'PRAGMA user_version=2'
                $tx.Rollback()
            } finally { $tx.Dispose() }
            Check 'rollback de migração DDL e versão' ((Invoke-PersistSql $restored $null 'PRAGMA user_version' @{} Scalar) -eq 1 -and (Invoke-PersistSql $restored $null "SELECT count(*) FROM pragma_table_info('channel_instance') WHERE name='synthetic_note'" @{} Scalar) -eq 0)
            $tx=$restored.BeginTransaction()
            try {
                Invoke-PersistSql $restored $tx 'ALTER TABLE channel_instance ADD COLUMN synthetic_note TEXT'
                Invoke-PersistSql $restored $tx 'PRAGMA user_version=2'
                $tx.Commit()
            } finally { $tx.Dispose() }
            Check 'migração sintética preserva estoque' ((Invoke-PersistSql $restored $null 'SELECT sum(current_count) FROM consolidated_metric' @{} Scalar) -eq 3)
        } finally { $restored.Dispose() }
        Expect-Abort { $unexpected=Open-PersistLab $backup;$unexpected.Dispose() } 'Versão de esquema incompatível.'
        Check 'abertura incompatível bloqueada; base v1 intacta' ((Scalar 'PRAGMA user_version') -eq 1 -and (Scalar 'SELECT sum(current_count) FROM consolidated_metric') -eq 3)
        Add-PersistInstance $c 'lab-contention'
        $lock1=New-PersistInput lab-contention 1 d1 event 1
        $null=Add-PersistArrival $c $lock1
        Drain lab-contention
        $reader=Open-PersistLab $db
        try {
            Invoke-PersistSql $reader $null 'PRAGMA query_only=ON'
            Invoke-PersistSql $reader $null 'BEGIN DEFERRED'
            try {
                $readSql="SELECT confirmed_seq FROM channel_cursor WHERE instance='lab-contention'"
                Check 'leitor estabelece snapshot' ((Invoke-PersistSql $reader $null $readSql @{} Scalar) -eq 1)
                $lock2=New-PersistInput lab-contention 2 d2 event2 1
                $watch=[Diagnostics.Stopwatch]::StartNew()
                $busy=$false
                try { $null=Add-PersistArrival $c $lock2 } catch {
                    if ($_.Exception.Message -notmatch '(?i)locked|busy') { throw }
                    $busy=$true
                }
                Write-Host ('CONTENCAO journal={0}; busy={1}; writer_ms={2:F3}' -f $Journal,$busy,$watch.Elapsed.TotalMilliseconds)
                if ($Journal -ceq 'WAL') {
                    Check 'WAL permite confirmação com leitor ativo' (-not $busy -and (Scalar $readSql) -eq 2)
                    Check 'leitor WAL mantém snapshot antigo' ((Invoke-PersistSql $reader $null $readSql @{} Scalar) -eq 1)
                } else {
                    Check 'DELETE recusa confirmação sem avançar cursor' ($busy -and (Scalar $readSql) -eq 1)
                }
            } finally { Invoke-PersistSql $reader $null 'ROLLBACK' }
        } finally { $reader.Dispose() }
        if ($Journal -ceq 'DELETE') { Check 'retentativa após liberar leitor' ((Add-PersistArrival $c $lock2) -ceq 'Accepted') }
        Drain lab-contention
        Check 'cursor e projeção após contenção' ((Scalar "SELECT projected_seq FROM projection_cursor WHERE instance='lab-contention'") -eq 2)
        Check-Reconciliation
    }
    if ($Stage -ceq 'Equivalence') {
        . (Join-Path $root 'tests/engineering/Perf02.Corpus.ps1')
        $corpus=New-PerfCorpus 37
        Import-Module (Join-Path $root 'src/modules/TFI.Consolidation/TFI.Consolidation.psd1') -Scope Local
        $expected=Resolve-TfiConsolidationBatch -MetricResults $corpus.Items -GeneratedAtUtc '2026-12-04T12:00:00Z'
        if ($expected.State -cne 'Available') { throw 'Oráculo JSON não retornou estado disponível.' }
        $map=[Collections.Generic.Dictionary[string,hashtable]]::new([StringComparer]::Ordinal)
        $seq=0
        foreach ($m in $corpus.Items) {
            $seq++
            if ($m.State -ceq 'Replay') {
                if (-not $map.ContainsKey([string]$m.DeliveryId)) { throw 'Replay sem entrega de referência.' }
                $p=$map[[string]$m.DeliveryId].Clone();$p.seq=$seq
            } elseif ($m.State -ceq 'Available') {
                $row=$m.Contributions[0]
                $rate=@($m.Contributions | Where-Object MetricId -ceq 'CURRENT_EXCLUSIVE_GREETING_RATE')
                $alerts=@($m.Contributions | Where-Object MetricId -ceq 'CURRENT_ATTENTION_ALERT_SIM_COUNT')
                $status='Unknown';$greeting=$null;$alert=0
                if ($rate.Count -eq 1 -and $rate[0].ValueStatus -ceq 'Observed') { $status='Observed';$greeting=[int]$rate[0].MetricNumerator }
                if ($alerts.Count -eq 1 -and $alerts[0].ValueStatus -ceq 'Observed') { $alert=[int]$alerts[0].MetricValue }
                $period=[DateTimeOffset]::Parse([string]$row.PeriodStartUtc,[Globalization.CultureInfo]::InvariantCulture).UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture)
                $p=New-PersistInput -Instance lab-a -Seq $seq -Delivery $m.DeliveryId -Event $row.EventId -Revision $row.EventRevision -Action $m.StockAction -Previous $m.PreviousRevision -Config $row.ConfigurationVersion -Period $period -Status $status -Greeting $greeting -Alert $alert
                $map.Add([string]$m.DeliveryId,$p.Clone())
            } else { throw ('Estado de envelope fora do recorte: '+$m.State) }
            $null=Add-PersistArrival $c $p
            $null=Invoke-PersistProjection $c lab-a
        }
        Check 'equivalência focal: entregas admitidas' ((Scalar 'SELECT count(*) FROM delivery') -eq $expected.AcceptedCount)
        Check 'equivalência focal: replay' ((Scalar 'SELECT count(*) FROM projection_work WHERE new_delivery=0') -eq $expected.ReplayCount)
        Check 'equivalência focal: revisões distintas' ((Scalar 'SELECT count(*) FROM event_revision') -eq $expected.DistinctRevisionCount)
        Check 'equivalência focal: identidades lógicas' ((Scalar 'SELECT count(*) FROM logical_event') -eq $expected.LogicalIdentityCount)
        Check 'equivalência focal: estoque vigente' ((Scalar 'SELECT sum(current_count) FROM consolidated_metric') -eq $expected.CurrentMessageCount)
        $ratio=@($expected.Metrics | Where-Object MetricId -ceq 'CURRENT_EXCLUSIVE_GREETING_RATE')
        Check 'equivalência focal: numerador e denominador da saudação vigente' ((Scalar 'SELECT sum(greetings) FROM consolidated_metric') -eq ($ratio | Measure-Object MetricNumerator -Sum).Sum -and (Scalar 'SELECT sum(observed) FROM consolidated_metric') -eq ($ratio | Measure-Object MetricDenominator -Sum).Sum)
        Check-Reconciliation
        Verify-Db
    }
    if ($Stage -ceq 'Benchmark') {
        $critical=[Collections.Generic.List[double]]::new()
        $projection=[Collections.Generic.List[double]]::new()
        $queries=[Collections.Generic.List[double]]::new()
        $delays=[Collections.Generic.List[double]]::new()
        $arrivalTime=[double[]]::new(1001)
        $maxPending=0
        $process=[Diagnostics.Process]::GetCurrentProcess()
        try {
            $initialCpu=$process.TotalProcessorTime
            $wall=[Diagnostics.Stopwatch]::StartNew()
            $drained=0
            for ($i=1;$i -le 1000;$i++) {
                $p=New-PersistInput lab-a $i ('d'+$i) ('event-'+$i) 1 -Greeting ($i%2)
                $watch=[Diagnostics.Stopwatch]::StartNew()
                $null=Add-PersistArrival $c $p
                $critical.Add($watch.Elapsed.TotalMilliseconds)
                $arrivalTime[$i]=$wall.Elapsed.TotalMilliseconds
                $maxPending=[Math]::Max($maxPending,$i-$drained)
                # Chegadas individuais; a cada três, drenar a pequena rajada em sequência.
                if ($i%3 -eq 0 -or $i -in @(100,500,1000)) {
                    while ($drained -lt $i) {
                        $watch.Restart()
                        if (-not (Invoke-PersistProjection $c lab-a)) { throw 'Trabalho esperado ausente.' }
                        $projection.Add($watch.Elapsed.TotalMilliseconds);$drained++
                        $delays.Add($wall.Elapsed.TotalMilliseconds-$arrivalTime[$drained])
                    }
                }
                if ($i -in @(100,500,1000)) {
                    $watch.Restart()
                    $current=Scalar 'SELECT sum(current_count) FROM projection_snapshot'
                    $queries.Add($watch.Elapsed.TotalMilliseconds)
                    Check ('estoque no patamar '+$i) ($current -eq $i)
                    $process.Refresh()
                    $walBytes=if (Test-Path -LiteralPath ($db+'-wal')) { (Get-Item -LiteralPath ($db+'-wal')).Length } else { 0 }
                    Write-Host ('PATAMAR N={0} DB_bytes={1} WAL_bytes={2} CPU_ms={3:F1} RAM_bytes={4} wall_ms={5:F1} pendentes={6}' -f $i,(Get-Item -LiteralPath $db).Length,$walBytes,($process.TotalProcessorTime-$initialCpu).TotalMilliseconds,$process.WorkingSet64,$wall.Elapsed.TotalMilliseconds,(Scalar 'SELECT max(pending_observations) FROM projection_snapshot'))
                    Stats 'crítica acumulada' ($critical.ToArray())
                    Stats 'projeção acumulada' ($projection.ToArray())
                    Stats 'atraso chegada-projeção acumulado' ($delays.ToArray())
                    Write-Host ('MAX_PENDENTES='+$maxPending)
                }
            }
            Stats 'consulta por patamar (N pequeno)' ($queries.ToArray())
            Check-Reconciliation
            Verify-Db
        } finally { $process.Dispose() }
    }
    Write-Host ('PERSIST01_STAGE={0}; journal={1}; casos={2}; provider={3}; SQLite={4}; SEM_FALHAS; dados sintéticos retidos no laboratório.' -f $Stage,$Journal,$script:passed,$Provider,$effectiveVersion)
} finally {
    if ($null -ne $c) { $c.Dispose() }
    if ((Git-Text @('status','--porcelain=v1','--untracked-files=all')) -or (Git-Text @('rev-parse','HEAD')) -cne $ExpectedCommit) { throw 'Workspace ou SHA alterado.' }
    Write-Host 'WORKSPACE PRESERVADO'
}
