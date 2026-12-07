#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('\Awave05-ai-[a-f0-9]{32}\z')][string]$Lab,[Parameter(Mandatory)][string]$EvidenceDir)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess) {throw 'TFI_7B_CHILD_ENV'}
$evidence=Get-Item -LiteralPath $EvidenceDir -ErrorAction Stop
$temp=(Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
if (-not $evidence.PSIsContainer -or ($evidence.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
    $evidence.Parent.FullName.TrimEnd('\') -ine $temp -or $evidence.Name -cnotmatch '\Atfi-wave07b-[a-f0-9]{32}\z') {throw 'TFI_7B_CHILD_EVIDENCE'}
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
$cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
$cfg.Outlook.Enabled=$true;$cfg.Ai.Enabled=$false
$store=Open-TfiPersistence -Name $Lab -Create -RequireNew -Multichannel -OutlookSemantic -Calendar -Ai -MaxBatch 7 -MaxBacklog 14
try {
    $session=New-TfiOutlookSession $store $cfg.Outlook
    $batch=Invoke-TfiOutlookBatch $session 7
    $state=Get-TfiOutlookState $session
    if ($batch.Complete -or $state.position -ne 7 -or $state.confirmed -le 0) {throw 'TFI_7B_CHILD_PREFIX'}
    $id=& (Get-Module TFI.Persistence) {param($s) Invoke-TfiSql $s.Connection 'SELECT database_id FROM database_identity WHERE singleton=1' @{} Scalar} $store
    $marker=[pscustomobject]@{Lab=$Lab;Pid=$PID;DatabaseId=$id;Position=$state.position;Confirmed=$state.confirmed}
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $marker -Compress))
    $tmp=Join-Path $evidence.FullName 'recovery-ready.tmp'
    $final=Join-Path $evidence.FullName 'recovery-ready.json'
    $stream=[IO.File]::Open($tmp,'CreateNew','Write','None')
    try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
    [IO.File]::Move($tmp,$final)
    # Apenas o processo filho, aberto pelo gate pai, mantém a conexão/lease.
    # A interrupção real deve ocorrer depois deste marcador durável.
    Start-Sleep -Seconds 180
    throw 'TFI_7B_CHILD_NOT_INTERRUPTED'
} finally {Close-TfiPersistence $store}
