#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ExpectedCommit,
    [Parameter(Mandatory=$true)][string]$ExpectedTree,
    [Parameter(Mandatory=$true)][switch]$AuthorizeEmbedded,
    [ValidateSet('Seed','CrashCritical','RecoverCritical','CrashProjection','RecoverProjection','PrepareEmbedded','CoreWAL','CoreDELETE','Equivalence','BenchmarkWAL','BenchmarkDELETE','EmbeddedRoundTrip','NativeVerify')][string]$StartAt='Seed',
    [string]$LifecycleId=''
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if ($root -ine 'C:\IA-PROJETOS\github\Teams-Focus-Intelligence') { throw 'Workspace incorreto.' }
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=[Security.Principal.WindowsPrincipal]::new($identity)
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'Exige Desktop 5.1 x64 sem elevação e FullLanguage.' }
if (-not $AuthorizeEmbedded) { throw 'Autorização explícita de laboratório para o DLL embarcado necessária.' }
function Git([string[]]$ArgsList) {
    $out=@(& git.exe -C $root @ArgsList)
    if ($LASTEXITCODE -ne 0) { throw ('Git recusou '+$ArgsList[0]) }
    return ($out -join "`n")
}
function Assert-Local([string]$Path) {
    $p=[IO.Path]::GetFullPath($Path)
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($p)).DriveType -ne [IO.DriveType]::Fixed) { throw 'Exige disco local fixo.' }
    $item=Get-Item -LiteralPath $p -Force
    while ($null -ne $item) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Caminho redirecionado.' }
        $item=if ($item -is [IO.FileInfo]) { $item.Directory } else { $item.Parent }
    }
}
function Assert-Repo {
    Assert-Local $root
    if ((Git @('rev-parse','--show-toplevel')).Replace('/','\') -ine $root -or
        (Git @('remote','get-url','origin')) -cnotin @('https://github.com/cardozo81/Teams-Focus-Intelligence','https://github.com/cardozo81/Teams-Focus-Intelligence.git') -or
        (Git @('branch','--show-current')) -cne 'main' -or
        (Git @('rev-parse','HEAD')) -cne $ExpectedCommit -or
        (Git @('rev-parse','origin/main')) -cne $ExpectedCommit -or
        (Git @('rev-parse','HEAD^{tree}')) -cne $ExpectedTree -or
        (Git @('status','--porcelain=v1','--untracked-files=all'))) { throw 'Identidade ou workspace divergente.' }
}
function Assert-Blob([string]$Relative) {
    $path=Join-Path $root $Relative
    Assert-Local $path
    if ((Git @('hash-object','--no-filters','--',$path)) -cne (Git @('rev-parse',($ExpectedCommit+':'+$Relative)))) { throw ('Bytes divergentes: '+$Relative) }
    if ($Relative -match '\.ps1$') {
        $bytes=[IO.File]::ReadAllBytes($path)
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'BOM ausente.' }
        $null=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
        $t=$null;$e=$null
        $null=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$t,[ref]$e)
        if ($e.Count -gt 0) { throw ('Parser: '+$Relative) }
    }
}
Assert-Repo
foreach ($p in @('tests/engineering/Invoke-TfiPersistencePending.ps1','tests/engineering/Test-TfiPersistence01.ps1','tests/engineering/persistence/Inspect-Embedded.py')) { Assert-Blob $p }
$nativeHash='A9148FBBBB59E40E0BE60B6F0F85D286AC55A4558A8A3B1E4CCDCAC41BFACFAB'
$embeddedHash='4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea'
$zipHash='F436F53AD8F965AF43F3817B42C99C0689E6787F6B7ACE208FE38DAB7FFC4971'
$dep='C:\IA-PROJETOS\dependencies\TFI-PERSIST-01'
$dll=Join-Path $dep 'sqlite3.dll'
$runner=Join-Path $PSScriptRoot 'Test-TfiPersistence01.ps1'
$local=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
Assert-Local $local
if ($StartAt -ceq 'Seed') {
    if (-not $LifecycleId) { $LifecycleId=[guid]::NewGuid().ToString('N') }
} elseif (-not $LifecycleId) { throw 'Retomada exige LifecycleId registrado na execução anterior.' }
if ($LifecycleId -cnotmatch '^[0-9a-f]{32}$') { throw 'LifecycleId inválido.' }
Write-Host ('LIFECYCLE_ID='+$LifecycleId)

function Assert-Exclusive([string]$Path,[bool]$Directory) {
    Assert-Local $Path
    $acl=Get-Acl -LiteralPath $Path
    $rules=@($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
    if (($Directory -and -not $acl.AreAccessRulesProtected) -or $acl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $identity.User -or $rules.Count -ne 1 -or $rules[0].IdentityReference -ne $identity.User -or $rules[0].AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow) { throw 'ACL exclusiva não confirmada.' }
}
function Prepare-Embedded {
    $python='C:\Python314\python.exe'
    $zip=Join-Path $local 'TFI-Persist01-Intake\sqlite-dll-win-x64-3540100.zip'
    Assert-Local $python
    Assert-Local $zip
    $inspect=Join-Path $PSScriptRoot 'persistence/Inspect-Embedded.py'
    & $python -I -B $inspect $zip ([Environment]::SystemDirectory)
    if ($LASTEXITCODE -ne 0) { throw 'Inspeção estática reprovada; não carregar DLL.' }
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ine $zipHash) { throw 'ZIP alterado.' }
    $parent=Split-Path $dep -Parent
    if (-not (Test-Path -LiteralPath $parent)) {
        Assert-Local (Split-Path $parent -Parent)
        $null=New-Item -ItemType Directory -Path $parent
    }
    Assert-Local $parent
    if (-not (Test-Path -LiteralPath $dep)) {
        $security=[Security.AccessControl.DirectorySecurity]::new()
        $security.SetAccessRuleProtection($true,$false)
        $security.SetOwner($identity.User)
        $rule=[Security.AccessControl.FileSystemAccessRule]::new($identity.User,[Security.AccessControl.FileSystemRights]::FullControl,([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),[Security.AccessControl.PropagationFlags]::None,[Security.AccessControl.AccessControlType]::Allow)
        $security.AddAccessRule($rule)
        $null=[IO.Directory]::CreateDirectory($dep,$security)
    }
    Assert-Exclusive $dep $true
    $entries=@(Get-ChildItem -LiteralPath $dep -Force)
    if ($entries.Count -gt 1 -or ($entries.Count -eq 1 -and ($entries[0].PSIsContainer -or $entries[0].Name -cne 'sqlite3.dll'))) { throw 'Diretório não exclusivo do pacote de um DLL.' }
    if (-not (Test-Path -LiteralPath $dll)) {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive=[IO.Compression.ZipFile]::OpenRead($zip)
        try {
            $members=@($archive.Entries | Where-Object FullName -ceq 'sqlite3.dll')
            if ($members.Count -ne 1 -or $members[0].Length -ne 3519488) { throw 'Entrada DLL divergente.' }
            $inputStream=$members[0].Open()
            try {
                $outputStream=[IO.File]::Open($dll,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
            } finally { $inputStream.Dispose() }
        } finally { $archive.Dispose() }
        # Preservar marca de origem quando existente; jamais Unblock-File.
        if (Get-Item -LiteralPath $zip -Stream Zone.Identifier -ErrorAction SilentlyContinue) {
            $zone=Get-Content -LiteralPath $zip -Stream Zone.Identifier -Raw
            Set-Content -LiteralPath $dll -Stream Zone.Identifier -Value $zone -Encoding ASCII -NoNewline
        }
    }
    Assert-Exclusive $dll $false
    if ((Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash -ine $embeddedHash) { throw 'DLL extraído divergente; não carregar.' }
    if (Get-Item -LiteralPath $zip -Stream Zone.Identifier -ErrorAction SilentlyContinue) {
        if (-not (Get-Item -LiteralPath $dll -Stream Zone.Identifier -ErrorAction SilentlyContinue)) { throw 'Marca de origem ausente no DLL; não carregar.' }
        if ((Get-Content -LiteralPath $dll -Stream Zone.Identifier -Raw) -cne (Get-Content -LiteralPath $zip -Stream Zone.Identifier -Raw)) { throw 'Marca de origem divergente; não carregar.' }
    }
    Write-Host 'EMBEDDED_PREPARED=1; DLL=sqlite3.dll; sem instalação.'
}
function Invoke-Step([string]$Name,[string]$Stage,[string]$Provider,[string]$Journal,[string]$Action,[int]$ExpectedExit,[string]$ExpectedMarker) {
    Assert-Repo
    $arguments=@('-NoProfile','-NonInteractive','-File',$runner,'-ExpectedCommit',$ExpectedCommit,'-ExpectedTree',$ExpectedTree,'-Provider',$Provider,'-Stage',$Stage,'-Journal',$Journal)
    if ($Provider -ceq 'WindowsNative') { $arguments+=@('-WindowsNativeSha256',$nativeHash) } else { $arguments+=@('-NativeSha256',$embeddedHash) }
    if ($Stage -ceq 'Lifecycle') { $arguments+=@('-LifecycleId',$LifecycleId,'-LifecycleAction',$Action) }
    $output=@(& "$PSHOME\powershell.exe" @arguments | ForEach-Object { Write-Host $_; $_ })
    $exitCode=$LASTEXITCODE
    $joined=$output -join "`n"
    if ($exitCode -ne $ExpectedExit) { throw ('Exit inesperado '+$exitCode+' em '+$Name) }
    if ($ExpectedExit -eq 0) {
        # Write-Host do filho é stdout no executável powershell.exe.
        if ($joined -notmatch '(?m)^PERSIST01_STAGE=.*SEM_FALHAS' -or $joined -notmatch '(?m)^WORKSPACE PRESERVADO\s*$') { throw 'Marcador funcional ausente.' }
    } elseif ($joined -notmatch ('(?m)^'+[regex]::Escape($ExpectedMarker)+'\s*$')) { throw 'Marcador de saída abrupta ausente.' }
    Assert-Repo
    Write-Host ('PENDING_STEP_OK='+$Name+'; exit='+$exitCode)
}
$steps=@(
    @{Name='Seed';Stage='Lifecycle';Provider='WindowsNative';Journal='WAL';Action='Seed';Exit=0;Marker=''},
    @{Name='CrashCritical';Stage='Lifecycle';Provider='WindowsNative';Journal='WAL';Action='CrashCritical';Exit=91;Marker='TFI_CRASH_ARMED=Critical'},
    @{Name='RecoverCritical';Stage='Lifecycle';Provider='WindowsNative';Journal='WAL';Action='RecoverCritical';Exit=0;Marker=''},
    @{Name='CrashProjection';Stage='Lifecycle';Provider='WindowsNative';Journal='WAL';Action='CrashProjection';Exit=92;Marker='TFI_CRASH_ARMED=Projection'},
    @{Name='RecoverProjection';Stage='Lifecycle';Provider='WindowsNative';Journal='WAL';Action='RecoverProjection';Exit=0;Marker=''},
    @{Name='PrepareEmbedded';Stage='';Provider='';Journal='';Action='';Exit=0;Marker=''},
    @{Name='CoreWAL';Stage='Core';Provider='Embedded';Journal='WAL';Action='';Exit=0;Marker=''},
    @{Name='CoreDELETE';Stage='Core';Provider='Embedded';Journal='DELETE';Action='';Exit=0;Marker=''},
    @{Name='Equivalence';Stage='Equivalence';Provider='Embedded';Journal='WAL';Action='';Exit=0;Marker=''},
    @{Name='BenchmarkWAL';Stage='Benchmark';Provider='Embedded';Journal='WAL';Action='';Exit=0;Marker=''},
    @{Name='BenchmarkDELETE';Stage='Benchmark';Provider='Embedded';Journal='DELETE';Action='';Exit=0;Marker=''},
    @{Name='EmbeddedRoundTrip';Stage='Lifecycle';Provider='Embedded';Journal='WAL';Action='EmbeddedRoundTrip';Exit=0;Marker=''},
    @{Name='NativeVerify';Stage='Lifecycle';Provider='WindowsNative';Journal='WAL';Action='NativeVerify';Exit=0;Marker=''}
)
$mutex=[Threading.Mutex]::new($false,('Local\TFI-Persist01-Pending-'+$identity.User.Value))
$ownsMutex=$false
try {
    try { $ownsMutex=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $ownsMutex=$true; throw 'Lote anterior interrompido; revisar evidências antes de retomar.' }
    if (-not $ownsMutex) { throw 'Já existe lote de persistência em execução nesta sessão.' }
$started=$false
$results=@()
foreach ($step in $steps) {
    if ($step.Name -ceq $StartAt) { $started=$true }
    if (-not $started) { continue }
    Write-Host ("`n=== "+$step.Name+" ===") -ForegroundColor Cyan
    $watch=[Diagnostics.Stopwatch]::StartNew()
    try {
        if ($step.Name -ceq 'PrepareEmbedded') {
            Prepare-Embedded
            Assert-Repo
            Write-Host 'PENDING_STEP_OK=PrepareEmbedded; exit=0'
        } else {
            Invoke-Step $step.Name $step.Stage $step.Provider $step.Journal $step.Action $step.Exit $step.Marker
        }
        $results+= [pscustomobject]@{Etapa=$step.Name;Resultado='APROVADO';TempoMs=$watch.ElapsedMilliseconds}
    } catch {
        $results | Format-Table -AutoSize | Out-Host
        Write-Host ('PENDING_FAILED='+$step.Name+'; LIFECYCLE_ID='+$LifecycleId)
        throw
    } finally { $watch.Stop() }
}
$results | Format-Table -AutoSize
Assert-Repo
Write-Host ('PERSIST01_PENDING_BATCH_OK; LIFECYCLE_ID='+$LifecycleId+'; inicio='+$StartAt)
Write-Host 'WORKSPACE PRESERVADO'
} finally {
    if ($ownsMutex) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
