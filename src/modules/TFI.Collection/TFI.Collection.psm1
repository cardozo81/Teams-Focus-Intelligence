Set-StrictMode -Version Latest

function New-TfiCollectionFailure {
    param([string]$Code,[string]$Path)
    return [pscustomobject]@{
        State='Error'; Capabilities=$null; Events=@(); NextCursor=$null; IsComplete=$false; EffectiveBatchSize=$null
        Error=[pscustomobject]@{SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Não foi possível concluir a coleta sintética.'}
    }
}
function Test-TfiCollectionShape {
    param($Value,[string[]]$Fields)
    if ($Value -isnot [pscustomobject]) { return $false }
    $members = @($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($member in $members) {
        if ($member.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $member.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Test-TfiCollectionInteger {
    param($Value)
    return (($Value -is [int] -or $Value -is [long]) -and $Value -ge 1 -and $Value -le 1000)
}
function Test-TfiCollectionCursor {
    param($Value,[bool]$AllowEmpty)
    if ($Value -isnot [string] -or $Value.Length -gt 4096) { return $false }
    if ($Value.Length -eq 0) { return $AllowEmpty }
    return ($Value -cnotmatch '[\x00-\x1F\x7F]')
}
function Get-TfiCollectionBatch {
    [CmdletBinding()]
    param($ApplicationConfiguration,$ChannelProfile,$SourcePort,$ReadBatch,$Cursor='',$RequestedBatchSize=100)
    $ErrorActionPreference='Stop'
    $ProgressPreference='SilentlyContinue'
    try {
        # Somente objetos de dados e código confiável injetado pela composição, nunca por configuração textual.
        $contractPath=Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1'
        Import-Module -Name $contractPath -Scope Local -ErrorAction Stop
        $app=$ApplicationConfiguration; $profile=$ChannelProfile
        if (-not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) {
            return (New-TfiCollectionFailure 'TFI_COL_CONFIG' '$.Configuration')
        }
        if ($app.CommunicationChannel -cne 'Teams' -or $app.SourceMode -cne 'Synthetic' -or
            $app.AiEnabled -or $app.RealCollectionEnabled -or -not $profile.Enabled -or
            $profile.CommunicationChannel -cne $app.CommunicationChannel -or
            $profile.ChannelProfileVersion -cne $app.ChannelProfileVersion -or
            $app.SourceMode -cnotin $profile.AllowedSourceModes) {
            return (New-TfiCollectionFailure 'TFI_COL_POLICY' '$.Configuration')
        }
        if (-not (Test-TfiCollectionShape $SourcePort @('PortVersion','MaxBatchSize','Capabilities')) -or
            $SourcePort.PortVersion -isnot [string] -or $SourcePort.PortVersion -cne '1.0' -or
            -not (Test-TfiCollectionInteger $SourcePort.MaxBatchSize) -or $ReadBatch -isnot [scriptblock]) {
            return (New-TfiCollectionFailure 'TFI_COL_PORT' '$.SourcePort')
        }
        $declared=$SourcePort.Capabilities
        if (-not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value $declared).IsValid) {
            return (New-TfiCollectionFailure 'TFI_COL_PORT' '$.SourcePort.Capabilities')
        }
        if ($declared.CommunicationChannel -cne $app.CommunicationChannel -or $declared.SourceMode -cne 'Synthetic' -or
            $declared.ClientSurface -cne 'Synthetic' -or -not $declared.ReadOnly -or $declared.RequiresAuthorization -or
            -not $declared.SupportsResume) {
            return (New-TfiCollectionFailure 'TFI_COL_POLICY' '$.SourcePort.Capabilities')
        }
        if (-not (Test-TfiCollectionInteger $RequestedBatchSize)) { return (New-TfiCollectionFailure 'TFI_COL_LIMIT' '$.RequestedBatchSize') }
        if (-not (Test-TfiCollectionCursor $Cursor $true)) { return (New-TfiCollectionFailure 'TFI_COL_CURSOR' '$.Cursor') }
        $effective=[Math]::Min([int]$app.MaxBatchSize,[Math]::Min([int]$SourcePort.MaxBatchSize,[int]$RequestedBatchSize))
        $lineage=[ordered]@{}
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','ReadOnly','RequiresAuthorization','SupportsResume')) {
            $lineage[$name]=$declared.$name
        }
        $allowedKinds=@($declared.ObservableEventKinds | ForEach-Object { $_ })
        $allowedFields=@($declared.SupportedFields | ForEach-Object { $_ })
        $conversationKinds=@($profile.SupportedConversationKinds | ForEach-Object { $_ })
        # Uma única chamada síncrona; não interpreta nem grava cursor. Fluxos auxiliares são capturados.
        try { $response=@(& $ReadBatch $Cursor $effective 2>&1 3>&1 4>&1 5>&1 6>&1) }
        catch { return (New-TfiCollectionFailure 'TFI_COL_SOURCE' '$.Source') }
        if ($response.Count -ne 1 -or -not (Test-TfiCollectionShape $response[0] @('State','Capabilities','Events','NextCursor','IsComplete','Error'))) {
            return (New-TfiCollectionFailure 'TFI_COL_ENVELOPE' '$.Batch')
        }
        $batch=$response[0]
        if ($batch.State -isnot [string] -or $batch.State -cnotin @('Available','Unavailable','Completed','Error') -or
            $batch.IsComplete -isnot [bool] -or $batch.Events -isnot [array] -or $batch.Events.Rank -ne 1) {
            return (New-TfiCollectionFailure 'TFI_COL_ENVELOPE' '$.Batch')
        }
        if ($batch.State -ceq 'Error') {
            if ($null -ne $batch.Capabilities -or $batch.Events.Count -ne 0 -or $null -ne $batch.NextCursor -or $batch.IsComplete -or
                -not (TFI.Contracts\Test-TfiContract -Contract ContractError -Value $batch.Error).IsValid) {
                return (New-TfiCollectionFailure 'TFI_COL_ENVELOPE' '$.Batch')
            }
            # Não propagar mensagem, caminho ou código livre de um adaptador.
            return (New-TfiCollectionFailure 'TFI_COL_SOURCE' '$.Source')
        }
        if ($null -ne $batch.Error -or -not (Test-TfiCollectionCursor $batch.NextCursor $false)) {
            return (New-TfiCollectionFailure 'TFI_COL_ENVELOPE' '$.Batch')
        }
        if ($batch.Events.Count -gt $effective) { return (New-TfiCollectionFailure 'TFI_COL_LIMIT' '$.Batch.Events') }
        $cap=$batch.Capabilities
        if (-not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value $cap).IsValid) {
            return (New-TfiCollectionFailure 'TFI_COL_CONTRACT' '$.Batch.Capabilities')
        }
        foreach ($name in $lineage.Keys) {
            if ($cap.$name -cne $lineage[$name]) { return (New-TfiCollectionFailure 'TFI_COL_LINEAGE' '$.Batch.Capabilities') }
        }
        foreach ($kind in $cap.ObservableEventKinds) {
            if ($kind -cnotin $allowedKinds) { return (New-TfiCollectionFailure 'TFI_COL_CAPABILITY' '$.Batch.Capabilities') }
        }
        foreach ($field in $cap.SupportedFields) {
            if ($field -cnotin $allowedFields) { return (New-TfiCollectionFailure 'TFI_COL_CAPABILITY' '$.Batch.Capabilities') }
        }
        if ($batch.State -ceq 'Unavailable') {
            if ($cap.Availability -cne 'Unavailable' -or $cap.CoverageStatus -cne 'Unavailable' -or $batch.Events.Count -ne 0 -or $batch.NextCursor -ceq $Cursor) {
                return (New-TfiCollectionFailure 'TFI_COL_STATE' '$.Batch')
            }
        }
        else {
            if ($cap.Availability -cne 'Available' -or $cap.CoverageStatus -ceq 'Unavailable' -or
                (($batch.State -ceq 'Completed') -ne $batch.IsComplete) -or
                ($batch.State -ceq 'Available' -and $batch.Events.Count -eq 0) -or
                ($batch.NextCursor -ceq $Cursor -and (-not $batch.IsComplete -or $batch.Events.Count -gt 0))) {
                return (New-TfiCollectionFailure 'TFI_COL_STATE' '$.Batch')
            }
        }
        # Prova independente nesta fronteira, não confiar na validação do adaptador.
        # Somente sucesso integral de dados ordinários abre o percurso abreviado.
        # Na ausência de prova, a ordem escalar original preserva diagnósticos de linhagem.
        $sourceProof=$false
        if ($batch.Events.Count -ge 3 -and $batch.Events.Count -le 100) {
            $proof=TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows $batch.Events -OrdinaryProof
            if (-not $proof.IsValid -and @($proof.Errors|Where-Object Code -CEQ 'TFI_VALIDATOR').Count) {
                return (New-TfiCollectionFailure 'TFI_COL_CONTRACT' '$.Batch.Events')
            }
            $sourceProof=$proof.IsValid
        }
        foreach ($event in $batch.Events) {
            if (-not $sourceProof -and -not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -Value $event).IsValid) {
                return (New-TfiCollectionFailure 'TFI_COL_CONTRACT' '$.Batch.Events')
            }
            foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')) {
                if ($event.$name -cne $lineage[$name]) { return (New-TfiCollectionFailure 'TFI_COL_LINEAGE' '$.Batch.Events') }
            }
            if ($event.ConversationKind -cnotin $conversationKinds -or $event.EventKind -cnotin $cap.ObservableEventKinds) {
                return (New-TfiCollectionFailure 'TFI_COL_CAPABILITY' '$.Batch.Events')
            }
        }
        # Lote aceito integralmente; não deduplicar, normalizar, classificar ou persistir.
        return [pscustomobject]@{State=$batch.State;Capabilities=$cap;Events=$batch.Events;NextCursor=$batch.NextCursor;IsComplete=$batch.IsComplete;EffectiveBatchSize=$effective;Error=$null}
    }
    catch {
        return (New-TfiCollectionFailure 'TFI_COL_INTERNAL' '$')
    }
}
Export-ModuleMember -Function Get-TfiCollectionBatch
