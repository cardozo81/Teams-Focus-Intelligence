#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Offline','Preflight','Leitura')][string]$Modo = 'Offline',
    [ValidateSet('Chat','Canal','Respostas')][string]$Fonte = 'Chat',
    [ValidateRange(2,12)][int]$Ciclos = 8,
    [ValidateRange(15,60)][int]$Intervalo = 30,
    [switch]$Autorizado,
    [switch]$RecursoExclusivoTeste
)
# REAL-02: prova experimental delimitada; não é monitor de produção.
$ErrorActionPreference = 'Stop'
$VerbosePreference = 'SilentlyContinue'
$DebugPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
Set-StrictMode -Version 2

function Get-Field($obj, [string]$key) {
    if ($obj -is [System.Collections.IDictionary]) { return $obj[$key] }
    $p = $obj.PSObject.Properties[$key]
    if ($null -ne $p) { return $p.Value }
    return $null
}
function Convert-Time($value, [bool]$required) {
    if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) {
        if ($required) { throw 'TEMPO_AUSENTE' }; return $null
    }
    if ($value -is [datetimeoffset]) { return $value.ToUniversalTime() }
    if ($value -is [datetime] -and $value.Kind -ne [DateTimeKind]::Unspecified) {
        return ([datetimeoffset]$value).ToUniversalTime()
    }
    $s = [string]$value
    if ($s -notmatch '(Z|[+-]\d{2}:\d{2})$') { throw 'FUSO_AUSENTE' }
    return ([datetimeoffset]::Parse($s,[Globalization.CultureInfo]::InvariantCulture)).ToUniversalTime()
}
function New-Ledger {
    return ,([System.Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal))
}
function Convert-Page($page) {
    if ($null -eq $page) { throw 'PAGINA_AUSENTE' }
    if (-not [string]::IsNullOrWhiteSpace([string](Get-Field $page '@odata.nextLink'))) {
        throw 'PAGINACAO_FORA_DO_ENSAIO'
    }
    # Validar coleção sem perder o array vazio.
    if ($page -is [System.Collections.IDictionary]) {
        if (@($page.Keys) -notcontains 'value') { throw 'COLECAO_AUSENTE' }
    } elseif ($null -eq $page.PSObject.Properties['value']) { throw 'COLECAO_AUSENTE' }
    if ($page -is [System.Collections.IDictionary]) { $items=$page['value'] } else { $items=$page.PSObject.Properties['value'].Value }
    if ($null -eq $items -or $items -is [string] -or $items -is [System.Collections.IDictionary] -or $items -isnot [System.Collections.IEnumerable]) { throw 'COLECAO_INVALIDA' }
    $rows = @($items)
    if (@($rows | Where-Object { $null -eq $_ }).Count -gt 0) { throw 'ITEM_NULO' }
    if ($rows.Count -gt 50) { throw 'LIMITE_PAGINA' }
    $map = New-Ledger
    foreach ($m in $rows) {
        $id = [string](Get-Field $m 'id')
        if ([string]::IsNullOrWhiteSpace($id) -or $id.Length -gt 512 -or $map.ContainsKey($id)) { throw 'IDENTIDADE_INVALIDA' }
        $created = Convert-Time (Get-Field $m 'createdDateTime') $true
        $modified = Convert-Time (Get-Field $m 'lastModifiedDateTime') $true
        $edited = Convert-Time (Get-Field $m 'lastEditedDateTime') $false
        $deleted = Convert-Time (Get-Field $m 'deletedDateTime') $false
        if ($modified -lt $created) { throw 'ORDEM_TEMPORAL_INVALIDA' }
        $body = Get-Field $m 'body'
        $hasBody = $false
        if ($null -ne $body) { $hasBody = -not [string]::IsNullOrEmpty([string](Get-Field $body 'content')) }
        $mentions = @( (Get-Field $m 'mentions') | Where-Object { $null -ne $_ } )
        $map.Add($id,[pscustomobject]@{
            Created=$created; Modified=$modified; Edited=$edited; Deleted=$deleted
            Etag=[string](Get-Field $m 'etag'); HasBody=$hasBody
            HasMention=($mentions.Count -gt 0); HasReply=(-not [string]::IsNullOrEmpty([string](Get-Field $m 'replyToId')))
        })
    }
    return ,$map
}
function Compare-Pages($old,$current,[datetimeoffset]$observed) {
    $r = [ordered]@{ Novas=0; EdicoesObservadas=0; ExclusoesObservadas=0; AlteracoesOutras=0; Repetidas=0; Ausentes=0; NovasComCorpo=0; NovasComMencao=0; NovasComResposta=0; LatenciasValidas=0; LatenciaMaxMs=$null; RelogioInconsistente=0 }
    foreach ($id in $current.Keys) {
        $n = $current[$id]
        if (-not $old.ContainsKey($id)) {
            $r.Novas++
            if ($n.HasBody) { $r.NovasComCorpo++ }; if ($n.HasMention) { $r.NovasComMencao++ }; if ($n.HasReply) { $r.NovasComResposta++ }
            $lat = ($observed - $n.Created).TotalMilliseconds
            if ($lat -ge 0) { $r.LatenciasValidas++; if ($null -eq $r.LatenciaMaxMs -or $lat -gt $r.LatenciaMaxMs) { $r.LatenciaMaxMs=[math]::Round($lat,0) } }
            else { $r.RelogioInconsistente++ }
        } else {
            $o = $old[$id]
            if ($n.Created -ne $o.Created -or $n.Modified -lt $o.Modified) { throw 'REVISAO_REGRESSIVA' }
            if ($null -ne $n.Deleted -and $n.Deleted -ne $o.Deleted) { $r.ExclusoesObservadas++ }
            elseif ($null -ne $n.Edited -and $n.Edited -ne $o.Edited) { $r.EdicoesObservadas++ }
            elseif ($n.Modified -ne $o.Modified -or $n.Etag -cne $o.Etag -or $n.Deleted -ne $o.Deleted -or $n.Edited -ne $o.Edited -or $n.HasBody -ne $o.HasBody -or $n.HasMention -ne $o.HasMention -or $n.HasReply -ne $o.HasReply) { $r.AlteracoesOutras++ }
            else { $r.Repetidas++ }
        }
    }
    foreach ($id in $old.Keys) { if (-not $current.ContainsKey($id)) { $r.Ausentes++ } }
    return [pscustomobject]$r
}
function Assert-Test([bool]$ok) { if (-not $ok) { throw 'AUTOTESTE_FALHOU' } }
function Test-Offline {
    $t='2026-01-01T12:00:00Z'; $u='2026-01-01T12:00:01Z'
    $a=@{id='A';createdDateTime=$t;lastModifiedDateTime=$t;etag='1';body=@{content='FICTICIO'}}
    $b=@{id='B';createdDateTime=$t;lastModifiedDateTime=$t;etag='1';mentions=@(@{id=0});replyToId='A'}
    $empty=Convert-Page @{value=@()}; Assert-Test ($empty.Count -eq 0)
    $x=Convert-Page @{value=@($a)}; $y=Convert-Page @{value=@($a,$b)}
    $d=Compare-Pages $x $y ([datetimeoffset]$u); Assert-Test ($d.Novas -eq 1 -and $d.Repetidas -eq 1 -and $d.NovasComMencao -eq 1 -and $d.NovasComResposta -eq 1 -and $d.LatenciaMaxMs -eq 1000)
    $d=Compare-Pages $y $y ([datetimeoffset]$u); Assert-Test ($d.Novas -eq 0 -and $d.Repetidas -eq 2)
    $edit=$a.Clone(); $edit.lastModifiedDateTime=$u; $edit.lastEditedDateTime=$u; $edit.etag='2'
    $z=Convert-Page @{value=@($edit,$b)}; $d=Compare-Pages $y $z ([datetimeoffset]$u); Assert-Test ($d.EdicoesObservadas -eq 1)
    $del=$edit.Clone(); $del.deletedDateTime=$u; $del.etag='3'
    $w=Convert-Page @{value=@($del,$b)}; $d=Compare-Pages $z $w ([datetimeoffset]$u); Assert-Test ($d.ExclusoesObservadas -eq 1)
    $d=Compare-Pages $y $x ([datetimeoffset]$u); Assert-Test ($d.Ausentes -eq 1 -and $d.ExclusoesObservadas -eq 0)
    $blocked=$false; try { $null=Convert-Page @{value=@($a,$a)} } catch { $blocked=$true }; Assert-Test $blocked
    $blocked=$false; try { $null=Convert-Page @{value=@();'@odata.nextLink'='https://example.invalid/'} } catch { $blocked=$true }; Assert-Test $blocked
    $blocked=$false; try { $null=Convert-Page @{} } catch { $blocked=$true }; Assert-Test $blocked
    $blocked=$false; try { $null=Compare-Pages $z $y ([datetimeoffset]$u) } catch { $blocked=$true }; Assert-Test $blocked
    Write-Output 'TFI_REAL02_OFFLINE_OK casos=10'
}
function Read-LocalGuid([string]$prompt) {
    $s=Read-Host $prompt; $g=[guid]::Empty
    if (-not [guid]::TryParse($s,[ref]$g) -or $g -eq [guid]::Empty) { throw 'ID_INVALIDO' }
    return $g.ToString()
}
function Read-LocalId([string]$prompt) {
    $s=Read-Host $prompt
    if ($s -notmatch '^[A-Za-z0-9_@:.+\-]{1,512}$' -or $s -in @('.','..')) { throw 'ID_INVALIDO' }
    return [uri]::EscapeDataString($s)
}

$stage='Runtime'; $connected=$false; $completed=$false
try {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess -or $ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'RUNTIME_NAO_SUPORTADO' }
    $stage='Offline'; Test-Offline
    if ($Modo -eq 'Offline') { return }
    if (-not $Autorizado) { throw 'AUTORIZACAO_NECESSARIA' }
    $stage='Preflight'
    if (@(Get-Module -Name 'Microsoft.Graph*').Count -ne 0) { throw 'SESSAO_NAO_LIMPA' }
    $modules=@(Get-Module -ListAvailable -Name Microsoft.Graph.Authentication)
    $versions=@($modules | ForEach-Object { $_.Version.ToString() } | Sort-Object -Unique)
    Write-Output ('TFI_REAL02_PREFLIGHT modulos={0} versoes={1}' -f $modules.Count,($versions -join ';'))
    if ($Modo -eq 'Preflight') { return }
    if (-not $RecursoExclusivoTeste -or $modules.Count -eq 0) { throw 'RECURSO_OU_MODULO_NAO_APROVADO' }
    $stage='ParametrosLocais'
    $requested=Read-Host 'Versão exata do Microsoft.Graph.Authentication aprovada pela TI'
    $moduleMatches=@($modules | Where-Object { $_.Version.ToString() -ceq $requested })
    if ($moduleMatches.Count -ne 1) { throw 'MODULO_AMBIGUO_OU_AUSENTE' }
    $client=Read-LocalGuid 'Client ID do aplicativo de teste aprovado pela TI (não enviar ao ChatGPT)'
    $tenant=Read-LocalGuid 'Tenant ID aprovado (não enviar ao ChatGPT)'
    if ($Fonte -eq 'Chat') {
        $scope='Chat.Read'; $chat=Read-LocalId 'ID do chat exclusivamente de teste'
        $url='https://graph.microsoft.com/v1.0/chats/'+$chat+'/messages?$top=50'
    } else {
        $scope='ChannelMessage.Read.All'; $team=Read-LocalGuid 'ID da equipe de teste'; $channel=Read-LocalId 'ID do canal de teste'
        $url='https://graph.microsoft.com/v1.0/teams/'+$team+'/channels/'+$channel+'/messages'
        if ($Fonte -eq 'Respostas') { $root=Read-LocalId 'ID da mensagem raiz de teste'; $url+='/'+$root+'/replies' }
        $url+='?$top=50'
    }
    $stage='Modulo'
    Import-Module -Name $moduleMatches[0].Path -ErrorAction Stop
    $stage='Autenticacao'
    $null=Microsoft.Graph.Authentication\Connect-MgGraph -ClientId $client -TenantId $tenant -Scopes @($scope) -ContextScope Process -Environment Global -ClientTimeout 20 -NoWelcome -ErrorAction Stop
    $connected=$true
    $stage='Escopo'
    $ctx=Microsoft.Graph.Authentication\Get-MgContext
    if ($null -eq $ctx -or [string]$ctx.AuthType -ne 'Delegated' -or [string]$ctx.ContextScope -ne 'Process' -or [string]$ctx.ClientId -ne $client -or [string]$ctx.TenantId -ne $tenant -or @($ctx.Scopes) -notcontains $scope) { throw 'CONTEXTO_DIVERGENTE' }
    $allowed=@($scope,'openid','profile','email','offline_access')
    foreach ($s in $ctx.Scopes) { if ($allowed -notcontains $s) { throw 'ESCOPO_ADICIONAL' } }
    $null=Microsoft.Graph.Authentication\Set-MgRequestContext -ClientTimeout 20 -MaxRetry 0 -ErrorAction Stop
    $requestContext=Microsoft.Graph.Authentication\Get-MgRequestContext
    if ($null -eq $requestContext -or $requestContext.MaxRetry -ne 0 -or $requestContext.ClientTimeout.TotalSeconds -gt 20) { throw 'LIMITES_NAO_CONFIRMADOS' }
    $stage='Baseline'
    $page=Microsoft.Graph.Authentication\Invoke-MgGraphRequest -Method GET -Uri $url -OutputType Hashtable -ErrorAction Stop
    $previous=Convert-Page $page; $page=$null
    Write-Output ('TFI_REAL02_PRONTO fonte={0} baseline={1} ciclos={2} intervalo_s={3}' -f $Fonte,$previous.Count,$Ciclos,$Intervalo)
    for ($i=1;$i -le $Ciclos;$i++) {
        Start-Sleep -Seconds $Intervalo
        $stage='Consulta'
        $page=Microsoft.Graph.Authentication\Invoke-MgGraphRequest -Method GET -Uri $url -OutputType Hashtable -ErrorAction Stop
        $now=[datetimeoffset]::UtcNow
        $stage='Comparacao'
        $current=Convert-Page $page; $page=$null
        $d=Compare-Pages $previous $current $now
        Write-Output ('TFI_REAL02_POLL '+([pscustomobject]@{Ciclo=$i;TotalObservado=$current.Count;Delta=$d} | ConvertTo-Json -Depth 4 -Compress))
        if ($d.Ausentes -gt 0 -or $d.RelogioInconsistente -gt 0) { throw 'COBERTURA_OU_RELOGIO_INCONCLUSIVO' }
        $previous=$current
    }
    $completed=$true
} catch {
    # Não emitir a exceção original nem respostas/IDs do Graph.
    $reason='FALHA_NAO_CLASSIFICADA'
    $known=@('TEMPO_AUSENTE','FUSO_AUSENTE','PAGINA_AUSENTE','PAGINACAO_FORA_DO_ENSAIO','COLECAO_AUSENTE','COLECAO_INVALIDA','ITEM_NULO','LIMITE_PAGINA','IDENTIDADE_INVALIDA','ORDEM_TEMPORAL_INVALIDA','REVISAO_REGRESSIVA','AUTOTESTE_FALHOU','ID_INVALIDO','RUNTIME_NAO_SUPORTADO','AUTORIZACAO_NECESSARIA','SESSAO_NAO_LIMPA','RECURSO_OU_MODULO_NAO_APROVADO','MODULO_AMBIGUO_OU_AUSENTE','CONTEXTO_DIVERGENTE','ESCOPO_ADICIONAL','LIMITES_NAO_CONFIRMADOS','COBERTURA_OU_RELOGIO_INCONCLUSIVO')
    if ($known -ccontains $_.Exception.Message) { $reason=$_.Exception.Message }
    Write-Output ('TFI_REAL02_INTERROMPIDO etapa='+$stage+' motivo='+$reason+'; consultar TI; sem aceite')
} finally {
    if ($connected) {
        try { $null=Microsoft.Graph.Authentication\Disconnect-MgGraph -ErrorAction Stop }
        catch { $completed=$false; Write-Output 'TFI_REAL02_ENCERRAMENTO_INCONCLUSIVO feche a sessão dedicada' }
    }
    if ($completed) { Write-Output 'TFI_REAL02_EXECUCAO_CONCLUIDA; reconciliar manifesto e efeitos; não é homologação' }
}
