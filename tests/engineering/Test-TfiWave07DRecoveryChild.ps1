#requires -Version 5.1
param([Parameter(Mandatory)][ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$Lab,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{32}\z')][string]$DatabaseId,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{64}\z')][string]$Configuration,[Parameter(Mandatory)][string]$Evidence)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$dir=Get-Item -LiteralPath $Evidence
if ($dir.Parent.FullName.TrimEnd('\') -ine (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\') -or
    -not $dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $dir.Name -cnotmatch '\Atfi-wave07d-[a-f0-9]{32}\z') {throw 'TFI_7D_CHILD_EVIDENCE'}
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
. (Join-Path $root 'src/OperationalConfiguration.ps1')
. (Join-Path $root 'src/OperationalRepository.ps1')
Assert-TfiOperationalBinding $Lab $Configuration $DatabaseId
$registered=Read-TfiRegisteredBundle $Configuration
$settings=ConvertTo-TfiMultichannelSettings $registered.Value.Configuration $registered.Value.PromptCatalog
if ($settings.Ai.Enabled -or $settings.Schema -cne 'TFI.Multichannel/1.4') {throw 'TFI_7D_CHILD_SCOPE'}
if ((git -C $root hash-object -- (Join-Path $root 'src/OutlookSynthetic.ps1')) -cne '8b71d6e7439441ef9ffbe1525f5f993c7a6b6c02') {throw 'TFI_7D_CHILD_SOURCE'}
$env:TFI_7D_RECOVERY_MARKER=Join-Path $dir.FullName 'transaction-ready.json'
$env:TFI_7D_RECOVERY_ID=$DatabaseId
# Instrumentação local no ponto BeforeCommit do escritor real. A exceção é contingência.
$anchor='if ($fault -ceq ''BeforeCommit'') { throw ''TFI_OUT_BEFORE_COMMIT'' }'
$code=(Get-Command Invoke-TfiOutlookBatch -CommandType Function).ScriptBlock.ToString()
if ([regex]::Matches($code,[regex]::Escape($anchor)).Count -ne 1) {throw 'TFI_7D_CHILD_ANCHOR'}
$probe=@'
if ($fault -ceq 'BeforeCommit') {
    if ($rows.Count -eq 0) {throw 'TFI_7D_NO_TRANSACTION'}
    # Execute valida internamente o dono e a abertura de $tx.
    $check=Invoke-TfiSql $db 'SELECT position,confirmed FROM outlook_instance WHERE instance=@instance' $q Row $tx
    $outside=[Tfi.Persistence.Runtime.NativeConnection]::new($s.Path,$false,$true)
    try {$committed=Invoke-TfiSql $outside 'SELECT position,confirmed FROM outlook_instance WHERE instance=@instance' $q Row}
    finally {$outside.Dispose()}
    if ($check.position -ne $b.Next -or $committed.position -ne $b.Position -or
        $check.confirmed-$committed.confirmed -ne $rows.Count) {throw 'TFI_7D_NOT_ISOLATED'}
    $data=[ordered]@{Pid=$PID;DatabaseId=$env:TFI_7D_RECOVERY_ID;TransactionOpen=$true
        Before=$committed.position;Inside=$check.position;ConfirmedBefore=$committed.confirmed;ConfirmedInside=$check.confirmed
        Deliveries=@(foreach ($r in $rows) {$r.delivery})}
    $file=$env:TFI_7D_RECOVERY_MARKER
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $data -Compress))
    $fd=[IO.File]::Open($file+'.tmp','CreateNew','Write','None')
    try {$fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)} finally {$fd.Dispose()}
    [IO.File]::Move($file+'.tmp',$file)
    Start-Sleep -Seconds 120
    throw 'TFI_7D_CHILD_NOT_INTERRUPTED'
}
'@
Set-Item Function:\Invoke-TfiOutlookBatch ([scriptblock]::Create($code.Replace($anchor,$probe)))
$open=@{Name=$Lab;Multichannel=$true;OutlookSemantic=$true;Calendar=$true;Ai=$true;ExpectedDatabaseId=$DatabaseId
    ExpectedOperationalFingerprint=$Configuration;MaxBatch=$settings.BatchSize;MaxBacklog=$settings.MaxBacklog}
$store=Open-TfiPersistence @open
try {
    $session=New-TfiOutlookSession $store $settings.Outlook
    $null=Invoke-TfiOutlookBatch $session $settings.BatchSize -Fault BeforeCommit
    throw 'TFI_7D_CHILD_UNEXPECTED_COMMIT'
} finally {Close-TfiPersistence $store}
