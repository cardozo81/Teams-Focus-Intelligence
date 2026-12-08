#requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess -or
    [Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {throw 'TFI_CONTROL_CENTER_DESKTOP_STA'}
. (Join-Path $PSScriptRoot 'MultichannelSynthetic.ps1')
. (Join-Path $PSScriptRoot 'OperationalConfiguration.ps1')
. (Join-Path $PSScriptRoot 'OperationalRepository.ps1')
. (Join-Path $PSScriptRoot 'AiExternalEvaluation.ps1')
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$script:controlRoot=$PSScriptRoot
$script:controlDraftPath=$null;$script:controlDraftPlan=$null;$script:controlActive=$null
$script:controlExternalPath=$null;$script:controlExternalPlan=$null;$script:controlChild=$null
$script:controlLab=$null;$script:controlReport=$null;$script:controlHistory=@()
$form=[Windows.Forms.Form]::new()
$form.Text='TFI | Controle operacional local'
$form.Size=[Drawing.Size]::new(1000,650);$form.MinimumSize=[Drawing.Size]::new(760,540)
$form.StartPosition='CenterScreen';$form.AutoScaleMode='Dpi'
$form.Font=[Drawing.Font]::new('Segoe UI',10)
$top=[Windows.Forms.FlowLayoutPanel]::new()
$top.Dock='Top';$top.Height=218;$top.AutoScroll=$true;$top.WrapContents=$true
$top.Padding=[Windows.Forms.Padding]::new(10)
$output=[Windows.Forms.TextBox]::new()
$output.Multiline=$true;$output.ReadOnly=$true;$output.ScrollBars='Vertical';$output.Dock='Fill'
$output.Text='Laboratório sintético. Nenhuma coleta real. A Central edita os JSONs offline; este controle valida, registra e inicia os componentes locais.'
$form.Controls.Add($output);$form.Controls.Add($top)
$script:controlOutput=$output
function Write-TfiControlText([string]$Message) {$script:controlOutput.Text=$Message}
function Select-TfiControlJson([string]$Title) {
    $dialog=[Windows.Forms.OpenFileDialog]::new()
    try {
        $dialog.Title=$Title;$dialog.Filter='Configuração JSON (*.json)|*.json';$dialog.CheckFileExists=$true;$dialog.Multiselect=$false
        if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {return $dialog.FileName}
        return $null
    } finally {$dialog.Dispose()}
}
function Add-TfiControlButton([string]$Text,[scriptblock]$Action) {
    $button=[Windows.Forms.Button]::new();$button.Text=$Text;$button.AutoSize=$true;$button.Height=32
    $safeAction=$Action
    $button.Add_Click(({try {& $safeAction} catch {Write-TfiControlText 'Operação recusada ou indisponível. Nenhum segredo foi exibido. Confira a revisão e as condições do laboratório.'}}).GetNewClosure())
    $top.Controls.Add($button)
    return $button
}
function Get-TfiControlDraft {
    if (-not $script:controlDraftPath) {throw 'TFI_CONTROL_BUNDLE_REQUIRED'}
    $bundle=Read-TfiOperationalBundle $script:controlDraftPath
    $plan=New-TfiOperationalPlan $bundle
    [pscustomobject]@{Bundle=$bundle;Plan=$plan}
}
function Format-TfiControlPlan($Plan) {ConvertTo-Json -InputObject $Plan -Depth 12}
function Quote-TfiControlArgument([string]$Value) {
    if ($Value -match '["\r\n]' -or $Value.EndsWith('\')) {throw 'TFI_CONTROL_ARGUMENT'}
    '"'+$Value+'"'
}
$null=Add-TfiControlButton 'Central de Configurações' {Start-Process -FilePath (Join-Path $script:controlRoot 'operational/editor.html')}
$null=Add-TfiControlButton 'Importar bundle JSON' {
    $path=Select-TfiControlJson 'Selecione o bundle operacional sintético'
    if ($path) {$script:controlDraftPath=$path;$script:controlDraftPlan=$null;Write-TfiControlText 'Arquivo selecionado. Use Validar bundle; a configuração ativa não foi alterada.'}
}
$null=Add-TfiControlButton 'Validar bundle' {
    $v=Get-TfiControlDraft;$script:controlDraftPlan=$v.Plan
    Write-TfiControlText (Format-TfiControlPlan $v.Plan)
}
$null=Add-TfiControlButton 'Aplicar / registrar' {
    $v=Get-TfiControlDraft
    if ($null -eq $script:controlDraftPlan -or $v.Plan.Fingerprint -cne $script:controlDraftPlan.Fingerprint) {throw 'TFI_CONTROL_VALIDATE_FIRST'}
    Register-TfiOperationalBundle $v.Bundle
    $script:controlActive=$v.Plan
    Write-TfiControlText ('Revisão selecionada para a próxima execução, sem alterar laboratório existente.'+[Environment]::NewLine+(Format-TfiControlPlan $v.Plan))
}
$null=Add-TfiControlButton 'Configuração selecionada' {
    if ($null -eq $script:controlActive) {throw 'TFI_CONTROL_ACTIVE'}
    Write-TfiControlText (Format-TfiControlPlan $script:controlActive)
}
$historyBox=[Windows.Forms.ComboBox]::new();$historyBox.DropDownStyle='DropDownList';$historyBox.Width=340
$null=Add-TfiControlButton 'Consultar histórico' {
    $script:controlHistory=@(Get-TfiOperationalHistory)
    $historyBox.Items.Clear()
    foreach ($h in $script:controlHistory) {$null=$historyBox.Items.Add($h.Revision+' | '+$h.Fingerprint.Substring(0,12))}
    if ($historyBox.Items.Count -gt 0) {$historyBox.SelectedIndex=0}
    Write-TfiControlText (ConvertTo-Json -InputObject @($script:controlHistory) -Depth 5)
}
$top.Controls.Add($historyBox)
$null=Add-TfiControlButton 'Restaurar revisão selecionada' {
    if ($historyBox.SelectedIndex -lt 0) {throw 'TFI_CONTROL_HISTORY'}
    $old=$script:controlHistory[$historyBox.SelectedIndex]
    $script:controlActive=New-TfiOperationalPlan (Read-TfiRegisteredBundle $old.Fingerprint)
    Write-TfiControlText ('Revisão histórica selecionada para nova execução; banco anterior preservado.'+[Environment]::NewLine+(Format-TfiControlPlan $script:controlActive))
}
$null=Add-TfiControlButton 'Exportar bundle selecionado' {
    if ($null -eq $script:controlActive) {throw 'TFI_CONTROL_ACTIVE'}
    $b=Read-TfiRegisteredBundle $script:controlActive.Fingerprint
    $dialog=[Windows.Forms.SaveFileDialog]::new()
    try {
        $dialog.Filter='JSON (*.json)|*.json';$dialog.FileName='tfi-operational.local.json';$dialog.OverwritePrompt=$true
        if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
            [IO.File]::WriteAllBytes($dialog.FileName,$b.Bytes)
            Write-TfiControlText 'Bundle exportado; a configuração privada externa não foi incluída.'
        }
    } finally {$dialog.Dispose()}
}
$null=Add-TfiControlButton 'Importar JSON de IA externa' {
    $path=Select-TfiControlJson 'Selecione o JSON privado de avaliação externa'
    if ($path) {$script:controlExternalPath=$path;$script:controlExternalPlan=$null;Write-TfiControlText 'Arquivo privado selecionado; use Validar IA externa. A chave não será exibida.'}
}
$null=Add-TfiControlButton 'Validar IA externa' {
    if (-not $script:controlExternalPath) {throw 'TFI_CONTROL_EXTERNAL_REQUIRED'}
    $ext=Read-TfiAiExternalEvaluation $script:controlExternalPath
    $script:controlExternalPlan=[pscustomobject]@{Fingerprint=$ext.Fingerprint;Plan=$ext.Public}
    Write-TfiControlText (Format-TfiControlPlan $script:controlExternalPlan)
}
$useExternal=[Windows.Forms.CheckBox]::new();$useExternal.AutoSize=$true;$useExternal.Text='Avaliação externa (corpus fictício)'
$spend=[Windows.Forms.CheckBox]::new();$spend.AutoSize=$true;$spend.Text='Autorizar consumo nesta sessão'
$top.Controls.Add($useExternal);$top.Controls.Add($spend)
$label=[Windows.Forms.Label]::new();$label.AutoSize=$true;$label.Text='Ciclos finitos:'
$polls=[Windows.Forms.NumericUpDown]::new();$polls.Minimum=1;$polls.Maximum=10000;$polls.Value=10;$polls.Width=75
$top.Controls.Add($label);$top.Controls.Add($polls)
$runButton=Add-TfiControlButton 'Iniciar novo laboratório' {
    if ($null -ne $script:controlChild -or $null -eq $script:controlActive) {throw 'TFI_CONTROL_ACTIVE'}
    $plan=New-TfiOperationalPlan (Read-TfiRegisteredBundle $script:controlActive.Fingerprint)
    $lab='wave05-ai-'+[guid]::NewGuid().ToString('N')
    $argsList=@('-NoProfile','-File',(Quote-TfiControlArgument (Join-Path $script:controlRoot 'Start-TfiMultichannelMonitor.ps1')),
        '-Name',$lab,'-RegisteredFingerprint',$plan.Fingerprint,'-MaxPolls',[string][int]$polls.Value)
    if ($useExternal.Checked) {
        if ($null -eq $script:controlExternalPlan -or -not $plan.AiEnabled) {throw 'TFI_CONTROL_EXTERNAL_REQUIRED'}
        $ext=Read-TfiAiExternalEvaluation $script:controlExternalPath
        if ($ext.Fingerprint -cne $script:controlExternalPlan.Fingerprint) {throw 'TFI_CONTROL_VALIDATE_FIRST'}
        $argsList+=@('-ExternalAiPath',(Quote-TfiControlArgument $script:controlExternalPath),'-ExpectedExternalFingerprint',$ext.Fingerprint)
        if ($spend.Checked) {
            $message='Autorizar chamadas comerciais sobre corpus fictício? Reservas locais: '+$ext.Limits.BudgetMicroUsd+' micro-USD; máximo '+$ext.Limits.MaxCalls+' reservas. A cobrança do provedor pode diferir.'
            if ([Windows.Forms.MessageBox]::Show($message,'TFI | Confirmar consumo','YesNo','Warning') -ne [Windows.Forms.DialogResult]::Yes) {return}
            $argsList+='-AuthorizeExternalAiSpend'
        }
    } elseif ($spend.Checked) {throw 'TFI_CONTROL_EXTERNAL_REQUIRED'}
    $psi=[Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=Join-Path $PSHOME 'powershell.exe';$psi.Arguments=$argsList -join ' '
    $psi.UseShellExecute=$false;$psi.WorkingDirectory=Split-Path $script:controlRoot -Parent
    $script:controlChild=[Diagnostics.Process]::Start($psi)
    $script:controlLab=$lab;$script:controlReport=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('TFI-PERSIST-02\'+$lab+'\reports\multichannel.html')
    $spend.Checked=$false;$top.Enabled=$false
    Write-TfiControlText ('Laboratório em execução: '+$lab+'. Acompanhe o console local. A interface aguarda a saída do próprio processo; nenhum reenvio automático.')
}
$null=Add-TfiControlButton 'Abrir relatório' {
    if (-not $script:controlReport -or -not [IO.File]::Exists($script:controlReport)) {throw 'TFI_CONTROL_REPORT'}
    Start-Process -FilePath $script:controlReport
}
$null=Add-TfiControlButton 'Diagnóstico / status' {
    if (-not $script:controlLab) {throw 'TFI_CONTROL_LAB'}
    $status=& (Join-Path $script:controlRoot 'Invoke-TfiOperationalConfiguration.ps1') -Action Status -Lab $script:controlLab
    Write-TfiControlText (ConvertTo-Json -InputObject $status -Depth 12)
}
$timer=[Windows.Forms.Timer]::new();$timer.Interval=500
$timer.Add_Tick({
    if ($null -ne $script:controlChild -and $script:controlChild.HasExited) {
        $code=$script:controlChild.ExitCode;$script:controlChild.Dispose();$script:controlChild=$null;$top.Enabled=$true
        Write-TfiControlText ('Processo encerrado. Código '+$code+'. Consulte Diagnóstico / status e o relatório. Código zero não comprova sucesso de cada tentativa.')
    }
})
$form.Add_FormClosing({param($sender,$eventArgs) if ($null -ne $script:controlChild -and -not $script:controlChild.HasExited) {$eventArgs.Cancel=$true}})
try {$timer.Start();$null=$form.ShowDialog()} finally {$timer.Stop();$timer.Dispose();$form.Dispose()}
