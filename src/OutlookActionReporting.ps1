# Projeção de leitura da comunicação. Não altera decisões nem registra novas pendências.
function Get-TfiActionLabel([string]$Value) {
    $labels=@{PotentialAction='Ação potencial';ResponseObserved='Resposta observada';Inconclusive='Inconclusivo';NotEvaluated='Não avaliado'
        NoActionEvidence='Sem evidência de ação';RemovedRevision='Revisão excluída';NoExplicitDeadline='Sem prazo explícito'
        PastCivilDay='Dia do prazo transcorrido';SameCivilDay='Dia da fronteira';FutureCivilDay='Dia futuro';Unknown='Desconhecido'
        ChangedEvidence='Evidência alterada';SameEvidence='Evidência igual';NotCompared='Não comparado'}
    if ($labels.ContainsKey($Value)) {$labels[$Value]} else {$Value}
}
function Format-TfiActionDay($Day) {
    if ($null -eq $Day -or [string]::IsNullOrEmpty([string]$Day)) {return 'Não aferido'}
    [datetime]::ParseExact([string]$Day,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
}
function ConvertTo-TfiOutlookActionSection($Action) {
    if ($Action.Schema -cne 'TFI.Communication.Action/1.0') {throw 'TFI_ACTION_CONTRACT'}
    if ($Action.State -ceq 'Unavailable') {return '<p class="note">Projeção de atuação indisponível. Os indicadores anteriores de e-mail permanecem disponíveis quando a consulta original foi concluída.</p>'}
    $body=[Text.StringBuilder]::new()
    $frontier=if ($Action.Rows.Count) {Format-TfiActionDay $Action.Rows[0].as_of_day} else {'Não aferido'}
    $null=$body.Append('<details id="mail-action-details" class="card quality" open><summary>Atuação · possíveis demandas e respostas</summary>')
    $null=$body.Append(('<p class="note">Fronteira de observação: {0} (dia civil de São Paulo). Os mesmos filtros de e-mails se aplicam abaixo, além do estado. Estoque vigente conta mensagens; histórico conta revisões, não tarefas. Cobertura independente desconhecida.</p>' -f (ConvertTo-TfiMultiHtmlText $frontier)))
    $null=$body.Append('<p>Resposta é evidência histórica vinculada à revisão exata; não encerra uma demanda. Excluir uma mensagem não prova cancelamento. Prazo transcorrido compara apenas dias civis, não comprova atraso do usuário. Idade é dias desde a ocorrência até a fronteira observada, não tempo de trabalho.</p><label>Estado da evidência <select id="mail-action-state"><option value="">Todos</option>')
    foreach ($state in @('PotentialAction','ResponseObserved','Inconclusive','NotEvaluated','NoActionEvidence','RemovedRevision')) {
        $null=$body.Append(('<option value="{0}">{1}</option>' -f $state,(ConvertTo-TfiMultiHtmlText (Get-TfiActionLabel $state))))
    }
    $null=$body.Append('</select></label><p id="mail-action-total" role="status"></p><div id="mail-action-recap" class="recap" aria-label="Indicadores de atuação"></div><div class="charts"><article><h3>Estados da evidência</h3><div id="mail-action-state-chart" class="bars"></div></article><article><h3>Prazos das revisões com pedido explícito</h3><div id="mail-action-deadline-chart" class="bars"></div></article><article><h3>Idade das revisões com pedido explícito</h3><div id="mail-action-age-chart" class="bars"></div></article></div><div class="table" role="region" aria-label="Detalhe de atuação por recorte" tabindex="0"><table><thead><tr><th>Dia observado</th><th>Direção</th><th>Prioridade</th><th>Estado</th><th>Prazo explícito (SP)</th><th>Situação do dia</th><th>Evidência de mudança</th><th>Idade (dias civis)</th><th>Quantidade</th></tr></thead><tbody id="mail-action-outrows">')
    foreach ($row in $Action.Rows) {
        $partition=$row.method+':'+$row.config_fingerprint
        $attributes=@($row.basis,$row.business_day,$row.direction,$row.folder,$row.involvement,$row.party_scope,$row.category,$row.priority,$row.attention,$row.meeting_notice,$partition,$row.action_state,$row.deadline_state,$row.age_days,$row.value)
        $encoded=@(for ($i=0;$i -lt $attributes.Count;$i++) {ConvertTo-TfiMultiHtmlText ([string]$attributes[$i])})
        # A pipeline preserva nulos com a string vazia; todos os valores são codificados antes de entrar no HTML.
        if ($encoded.Count -ne 15) {throw 'TFI_ACTION_FIELDS'}
        $cells=@((Format-TfiActionDay $row.business_day),(Get-TfiMultichannelLabel $row.direction),$row.priority,(Get-TfiActionLabel $row.action_state),
            $(if ($null -eq $row.action_deadline) {'—'} else {$row.action_deadline}),(Get-TfiActionLabel $row.deadline_state),
            (Get-TfiActionLabel $row.deadline_change),$(if ($null -eq $row.age_days) {'—'} else {$row.age_days}),$row.value)
        $cellHtml=@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>'
        $null=$body.Append(('<tr data-action-row="1" data-basis="{0}" data-day="{1}" data-direction="{2}" data-folder="{3}" data-involvement="{4}" data-party="{5}" data-category="{6}" data-priority="{7}" data-attention="{8}" data-notice="{9}" data-partition="{10}" data-action-state="{11}" data-deadline-state="{12}" data-age="{13}" data-value="{14}"><td>{15}</td></tr>' -f ($encoded+@($cellHtml))))
    }
    $null=$body.Append('</tbody></table></div></details>')
    $body.ToString()
}
function Get-TfiActionMetricLabel($Rows,[string]$Metric) {
    $selected=@($Rows | Where-Object Metric -CEQ $Metric)
    $result=Measure-TfiInsightMetric -Rows $selected
    if ($result.State -ceq 'Observed') { [string]$result.Value } else {'Não aferido'}
}
function ConvertTo-TfiCommunicationOverview($Teams,$Outlook) {
    # Este resumo é aditivo, não substitui a análise ou combina denominadores de canais.
    if ($null -eq $Outlook -or $null -eq $Outlook.PSObject.Properties['Action'] -or $null -eq $Outlook.Action) {return ''}
    $body=[Text.StringBuilder]::new()
    $null=$body.Append('<details class="card quality" id="communication-action-overview" open><summary>Atuação observada por canal</summary><p class="note">Estoque no snapshot, separado por método/configuração. No Teams, os sinais são classificações de demanda; no Outlook, são pedidos explícitos com evidência. As unidades e os métodos não são equivalentes. Nenhum total entre canais.</p><div class="table" role="region" aria-label="Atuação por canal e configuração" tabindex="0"><table><thead><tr><th>Canal</th><th>Método / configuração</th><th>Unidade</th><th>Base observada</th><th>Sinais de demanda</th><th>Resposta observada</th><th>Inconclusivos</th></tr></thead><tbody>')
    $hasTeams=$false
    if ($null -ne $Teams -and $Teams.State -cne 'Unavailable' -and $null -ne $Teams.PSObject.Properties['Rows']) {
        $parts=@($Teams.Rows | Where-Object Metric -CEQ 'CURRENT_CLASSIFIED_COUNT' | Group-Object Configuration)
        foreach ($part in $parts) {
            $id=[string]$part.Name
            $subset=@($Teams.Rows | Where-Object Configuration -CEQ $id)
            $label='Config. '+$id.Substring(0,[Math]::Min(12,$id.Length))
            if ($null -ne $Teams.PSObject.Properties['ClassificationVersions']) {
                $versions=@($Teams.ClassificationVersions | Where-Object Configuration -CEQ $id)
                if ($versions.Count -eq 1) {$label='Método '+$versions[0].ClassificationVersion+' · '+$label}
            }
            $cells=@('Teams Mensagens',$label,'Classificações vigentes',(Get-TfiActionMetricLabel $subset 'CURRENT_CLASSIFIED_COUNT'),
                (Get-TfiActionMetricLabel $subset 'CURRENT_DEMAND_COUNT'),'Não avaliado',(Get-TfiActionMetricLabel $subset 'CURRENT_INCONCLUSIVE_COUNT'))
            $null=$body.Append('<tr><td>'+(@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')+'</td></tr>')
            $hasTeams=$true
        }
    }
    if (-not $hasTeams) {$null=$body.Append('<tr><td>Teams Mensagens</td><td colspan="6">Sem partição disponível.</td></tr>')}
    $parts=@($Outlook.Action.Rows | Where-Object basis -CEQ 'Current' | Group-Object method,config_fingerprint)
    foreach ($part in $parts) {
        $r=$part.Group[0];$label=$r.method+' · '+$r.config_fingerprint.Substring(0,12)
        $total=($part.Group | Measure-Object value -Sum).Sum
        $demand='Não avaliado';$response='Não avaliado';$uncertain='Não avaliado'
        if ($r.method -ceq 'outlook-rules-2.0') {
            $demand=0L;$response=0L;$uncertain=0L
            foreach ($row in $part.Group) {
                if ($row.action_state -cin @('PotentialAction','ResponseObserved')) {$demand+=[long]$row.value}
                if ($row.action_state -ceq 'ResponseObserved') {$response+=[long]$row.value}
                if ($row.action_state -ceq 'Inconclusive') {$uncertain+=[long]$row.value}
            }
        }
        $cells=@('Outlook E-mail',$label,'Mensagens vigentes',$total,$demand,$response,$uncertain)
        $null=$body.Append('<tr><td>'+(@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')+'</td></tr>')
    }
    if ($Outlook.Action.State -ceq 'Unavailable') {$null=$body.Append('<tr><td>Outlook E-mail</td><td colspan="6">Projeção de atuação indisponível.</td></tr>')}
    elseif (-not $parts.Count) {$null=$body.Append('<tr><td>Outlook E-mail</td><td colspan="6">Sem mensagens vigentes materializadas; cobertura desconhecida.</td></tr>')}
    $null=$body.Append('</tbody></table></div></details>')
    $body.ToString()
}
