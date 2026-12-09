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
. (Join-Path $PSScriptRoot 'AiModelDiscovery.ps1')
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$script:controlRoot=$PSScriptRoot
$script:controlDraftPath=$null;$script:controlDraftPlan=$null;$script:controlActive=$null
$script:controlExternalPath=$null;$script:controlExternalPlan=$null;$script:controlChild=$null
$script:controlLab=$null;$script:controlReport=$null;$script:controlHistory=@()
$script:controlProbePath=$null;$script:controlProbeIds=@();$script:controlProbeResult=$null
$script:controlChildKind='Monitor';$script:controlChildOut=$null;$script:controlChildErr=$null
$form=[Windows.Forms.Form]::new()
$form.Text='TFI | Controle operacional local'
$form.Size=[Drawing.Size]::new(1000,650);$form.MinimumSize=[Drawing.Size]::new(760,540)
$form.StartPosition='CenterScreen';$form.AutoScaleMode='Dpi'
$form.Font=[Drawing.Font]::new('Segoe UI',10)
$top=[Windows.Forms.FlowLayoutPanel]::new()
$top.Dock='Top';$top.Height=300;$top.AutoScroll=$true;$top.WrapContents=$true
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

$probeBox=[Windows.Forms.ComboBox]::new();$probeBox.DropDownStyle='DropDownList';$probeBox.Width=300
$null=Add-TfiControlButton 'Importar conexões IA (JSON)' {
    $path=Select-TfiControlJson 'Selecione o JSON de conexões de IA (privado ou sem chaves)'
    if ($path) {
        $cfg=Read-TfiAiProbeConfiguration $path
        $script:controlProbePath=$path
        $script:controlProbeIds=@($cfg.Connections | ForEach-Object {$_.ConnectionId})
        $probeBox.Items.Clear()
        foreach ($c in $cfg.Connections) {$null=$probeBox.Items.Add($c.ConnectionId+' | '+$c.Provider)}
        if ($probeBox.Items.Count -gt 0) {$probeBox.SelectedIndex=0}
        $script:controlProbeResult=$null
        Write-TfiControlText ('Configuração validada localmente. Conexões: '+$script:controlProbeIds.Count+'. Nenhuma chamada efetuada.')
    }
}
$top.Controls.Add($probeBox)
function Start-TfiControlProbe([ValidateSet('Validate','Discover','Probe')][string]$Action) {
    if ($null -ne $script:controlChild -or -not $script:controlProbePath -or $probeBox.SelectedIndex -lt 0) {throw 'TFI_CONTROL_PROBE_REQUIRED'}
    $id=$script:controlProbeIds[$probeBox.SelectedIndex]
    $cfg=Read-TfiAiProbeConfiguration $script:controlProbePath
    $c=Get-TfiAiProbeConnection $cfg $id
    if ($Action -ceq 'Validate') {
        $spec=New-TfiAiProbeRequest $c
        Write-TfiControlText (ConvertTo-Json -InputObject ([pscustomobject]@{State='ValidatedLocally';ConnectionId=$id;Provider=$c.Provider;Model=$c.Model;Enabled=$c.Enabled;Endpoint=$spec.Uri;CredentialAvailable=(Test-TfiAiExternalCredential $c);NetworkAttempted=$false}) -Depth 4)
        return
    }
    $argsList=@('-NoProfile','-File',(Quote-TfiControlArgument (Join-Path $script:controlRoot 'Invoke-TfiAiConnectionProbe.ps1')),
        '-ConfigurationPath',(Quote-TfiControlArgument $script:controlProbePath),'-ConnectionId',$id,'-ExpectedConnectionFingerprint',(Get-TfiAiConnectionFingerprint $c))
    if ($Action -ceq 'Discover') {
        if (-not (Get-TfiAiModelListEndpoint $c.Provider)) {Write-TfiControlText 'Descoberta não implementada para este provedor. Informe o modelo oficial manualmente.';return}
        $message='Consultar o catálogo de modelos de '+$c.Provider+'? Será realizada uma requisição GET autorizada, sem conteúdo de mensagens.'
        if ([Windows.Forms.MessageBox]::Show($message,'TFI | Confirmar acesso à rede','YesNo','Question') -ne [Windows.Forms.DialogResult]::Yes) {return}
        $argsList+=@('-ListModels','-AuthorizeNetwork')
    } else {
        if (-not $c.Enabled -or $c.Model -ceq 'REPLACE_WITH_MODEL_ID' -or -not (Test-TfiAiExternalCredential $c)) {throw 'TFI_CONTROL_PROBE_CONFIGURATION'}
        $message='Autorizar uma requisição de inferência fictícia a '+$c.Provider+' / '+$c.Model+'? Pode haver cobrança, inclusive em caso de timeout. Sem dados corporativos.'
        if ([Windows.Forms.MessageBox]::Show($message,'TFI | Confirmar consumo','YesNo','Warning') -ne [Windows.Forms.DialogResult]::Yes) {return}
        $argsList+='-AuthorizePaidProbe'
    }
    $psi=[Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=Join-Path $PSHOME 'powershell.exe';$psi.Arguments=$argsList -join ' '
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
    $psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
    $psi.WorkingDirectory=Split-Path $script:controlRoot -Parent
    $script:controlProbeResult=$null
    $script:controlChildKind=$Action
    $script:controlChild=[Diagnostics.Process]::Start($psi)
    $script:controlChildOut=$script:controlChild.StandardOutput.ReadToEndAsync()
    $script:controlChildErr=$script:controlChild.StandardError.ReadToEndAsync()
    $top.Enabled=$false
    Write-TfiControlText 'Diagnóstico iniciado. O resultado sanitizado será apresentado após o encerramento do processo. Sem nova tentativa automática.'
}
$null=Add-TfiControlButton 'Validar conexão (offline)' {Start-TfiControlProbe 'Validate'}
$null=Add-TfiControlButton 'Consultar modelos (GET)' {Start-TfiControlProbe 'Discover'}
$null=Add-TfiControlButton 'Testar conexão (inferência)' {Start-TfiControlProbe 'Probe'}
$null=Add-TfiControlButton 'Exportar resultado de IA' {
    if ($null -eq $script:controlProbeResult) {throw 'TFI_CONTROL_PROBE_RESULT'}
    $dialog=[Windows.Forms.SaveFileDialog]::new()
    try {
        $dialog.Filter='JSON (*.json)|*.json';$dialog.FileName='tfi-ai-diagnostic.local.json';$dialog.OverwritePrompt=$true
        if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
            [IO.File]::WriteAllText($dialog.FileName,(ConvertTo-Json -InputObject $script:controlProbeResult -Depth 5),[Text.UTF8Encoding]::new($false))
            Write-TfiControlText 'Diagnóstico exportado. IDs de modelos podem ser privados; não versione o arquivo.'
        }
    } finally {$dialog.Dispose()}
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
    $script:controlChildKind='Monitor'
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
        $code=$script:controlChild.ExitCode
        $kind=$script:controlChildKind
        if ($kind -cne 'Monitor' -and (-not $script:controlChildOut.IsCompleted -or -not $script:controlChildErr.IsCompleted)) {return}
        try {
            if ($kind -ceq 'Monitor') {
                Write-TfiControlText ('Processo encerrado. Código '+$code+'. Consulte Diagnóstico / status e o relatório. Código zero não comprova sucesso de cada tentativa.')
            } else {
                $raw=$script:controlChildOut.GetAwaiter().GetResult()
                $null=$script:controlChildErr.GetAwaiter().GetResult()
                if ($raw.Length -gt 262144) {throw 'TFI_CONTROL_PROBE_RESULT'}
                $v=ConvertFrom-Json -InputObject $raw -ErrorAction Stop
                $schema=if ($kind -ceq 'Discover') {'TFI.Ai.ModelDiscovery/1.0'} else {'TFI.Ai.ProbeResult/1.0'}
                if ($v.Schema -cne $schema -or $v.State -isnot [string]) {throw 'TFI_CONTROL_PROBE_RESULT'}
                $script:controlProbeResult=$v
                Write-TfiControlText (ConvertTo-Json -InputObject $v -Depth 5)
            }
        } catch {Write-TfiControlText 'Diagnóstico indisponível. A saída bruta do processo não foi exibida.'}
        finally {
            $script:controlChild.Dispose();$script:controlChild=$null;$script:controlChildOut=$null;$script:controlChildErr=$null;$top.Enabled=$true
        }
    }
})
$form.Add_FormClosing({param($sender,$eventArgs) if ($null -ne $script:controlChild -and -not $script:controlChild.HasExited) {$eventArgs.Cancel=$true}})
try {$timer.Start();$null=$form.ShowDialog()} finally {$timer.Stop();$timer.Dispose();$form.Dispose()}
