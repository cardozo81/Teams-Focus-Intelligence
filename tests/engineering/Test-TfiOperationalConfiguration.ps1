#requires -Version 5.1
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Resolve-Path (Join-Path $PSScriptRoot '../..')
. (Join-Path $root 'src/MultichannelSynthetic.ps1')
. (Join-Path $root 'src/OperationalConfiguration.ps1')
$cli=Join-Path $root 'src/Invoke-TfiOperationalConfiguration.ps1'
$path=Join-Path $root 'config/operational.bundle.synthetic.example.json'
$script:checks6e=0
function Assert-6E($ok,[string]$label) {
    if (-not $ok) {throw ('TFI_6E_FAIL '+$label)}
    $script:checks6e++
}
function Reject-6E([scriptblock]$body,[string]$label) {
    $rejected=$false
    try {$null=& $body} catch {$rejected=$true}
    Assert-6E $rejected $label
}
$bundle=Read-TfiOperationalBundle $path
$plan=New-TfiOperationalPlan $bundle
Assert-6E ($plan.Fingerprint -ceq (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()) 'hash dos bytes'
Assert-6E ($plan.PhysicalSources -eq 1 -and $plan.Channels.Count -eq 4 -and $plan.EffectiveWorkers -eq 1 -and -not $plan.AiEnabled) 'padroes conservadores'
Assert-6E ($plan.AiRoutes.Count -eq 4 -and $plan.RealSources -ceq 'Prohibited' -and $plan.Sound -ceq 'Disabled') 'rotas e politica'
Assert-6E (-not @($plan.AiRoutes|ForEach-Object {$_.PSObject.Properties.Name}|Where-Object {$_ -in @('CredentialRef','Scenario','Instructions')}).Count) 'sem referencia de credencial ou prompt bruto'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Configuration.Calendar.Enabled=$true
$cal=New-TfiOperationalPlan $copy
Assert-6E ($cal.PhysicalSources -eq 3 -and @($cal.Channels|Where-Object Enabled).Count -eq 3) 'agenda compartilhada nao duplica fonte'
$copy.Value.Configuration.Calendar.Sources[0].Enabled=$false
$ind=New-TfiOperationalPlan $copy
Assert-6E ($ind.PhysicalSources -eq 2 -and -not @($ind.Channels|Where-Object Channel -CEQ 'OutlookAgenda')[0].Enabled) 'agenda independente nao ativa outlook'
$delta=Compare-TfiOperationalPlan $plan $ind
Assert-6E ($delta.RequiresNewLab -and $delta.ChangedSections.Count -eq 1 -and $delta.ChangedSections[0] -ceq 'CalendarCapture') 'delta por dominio'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Configuration.Ai.Security.AllowExternal=$true
Reject-6E {New-TfiOperationalPlan $copy} 'rede externa recusada'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Configuration.Ai.Profiles[0].CredentialRef='real-secret'
Reject-6E {New-TfiOperationalPlan $copy} 'credencial real recusada'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Configuration.Teams.Enabled=$false
Reject-6E {New-TfiOperationalPlan $copy} 'nenhum dominio'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Runtime.MaxDiskMiB=31
Reject-6E {New-TfiOperationalPlan $copy} 'limite de disco'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Configuration.Ai.Routing=@($copy.Value.Configuration.Ai.Routing[0])
Reject-6E {New-TfiOperationalPlan $copy} 'rotas incompletas'
$fromCli=& $cli -Action Inspect -Path $path
Assert-6E ($fromCli.Fingerprint -ceq $plan.Fingerprint) 'CLI inspect'
Reject-6E {& $cli -Action Run -Path $path -ExpectedFingerprint ('0'*64)} 'pin divergente antes do banco'
$copy=Read-TfiOperationalBundle $path
$copy.Value.Runtime.MaxPolls=1
$copy.Value.Revision='gate-6e'
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('tfi-op-'+[guid]::NewGuid().ToString('N')+'.json')
$bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $copy.Value -Depth 20 -Compress))
$stream=[IO.File]::Open($tmp,'CreateNew','Write','None')
try {
    try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
    $pin=Get-TfiOperationalHash $bytes
    $diff=& $cli -Action Compare -PreviousPath $path -Path $tmp
    Assert-6E ($diff.ExactBytesChanged -and $diff.ChangedSections.Count -eq 1 -and $diff.ChangedSections[0] -ceq 'Runtime') 'CLI compare'
    $run=& $cli -Action Run -Path $tmp -ExpectedFingerprint $pin
    Assert-6E ($run.Name -cmatch '\Awave05-ai-[a-f0-9]{32}\z' -and $run.Plan.Fingerprint -ceq $pin) 'run em laboratorio novo'
    $html=[IO.File]::ReadAllText($run.Result.ReportPath,[Text.UTF8Encoding]::new($false,$true))
    Assert-6E ($html.Contains('id="operational-plan"') -and $html.Contains($pin) -and -not $html.Contains('sim:present')) 'relatorio vinculado ao pacote sem credencial'
    Write-Host ('TFI_6E_NEW_LAB '+$run.Name)
} finally {
    # Arquivo criado exclusivamente por este gate; não remover o laboratório, que preserva evidência.
    if ([IO.File]::Exists($tmp)) {[IO.File]::Delete($tmp)}
}
Write-Host ('TFI_6E_NATIVE_OK checks='+$script:checks6e)
