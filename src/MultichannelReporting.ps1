# Painel único por domínio, sem cruzar denominadores.
. (Join-Path $PSScriptRoot 'MultisourceReporting.ps1')
. (Join-Path $PSScriptRoot 'CalendarReporting.ps1')
. (Join-Path $PSScriptRoot 'AiReporting.ps1')
. (Join-Path $PSScriptRoot 'OutlookActionReporting.ps1')
. (Join-Path $PSScriptRoot 'OperationalReporting.ps1')
. (Join-Path $PSScriptRoot 'WorkstreamReporting.ps1')
. (Join-Path $PSScriptRoot 'DemandReporting.ps1')
function Get-TfiMultichannelLabel([string]$Value) {
    $labels=@{Disabled='Desabilitado';Pending='Aguardando';Available='Disponível';Completed='Concluído';Unavailable='Indisponível';Failed='Falha';RetryExhausted='Retentativas esgotadas';Backpressure='Admissão bloqueada';Acquiring='Adquirindo';Quarantined='Retorno em quarentena';Timeout='Tempo limite';AcquisitionFailed='Falha de aquisição';ProjectionFailed='Falha de projeção';ProjectionPending='Projeção pendente';StoppedPending='Parado com aquisição descartada';
        Inbox='Caixa de entrada';Sent='Enviados';Archive='Arquivo';Unknown='Desconhecido';Received='Recebido';To='Para';Cc='Cc';Sender='Remetente';
        Internal='Interno';External='Externo';OperationalDemand='Demanda operacional';Informational='Informativo';Inconclusive='Inconclusivo';Greeting='Saudação';Deleted='Excluído';
        Alert='Alertar (simulado)';Defer='Adiar';Suppress='Suprimir';None='Nenhuma';Invite='Convite';Update='Atualização';Cancel='Cancelamento';Reminder='Lembrete';Forward='Encaminhamento';Response='Resposta';Share='Compartilhamento';
        NotEvaluated='Não avaliado';NotEstablished='Não estabelecida';ExplicitRequestEvidence='Evidência de pedido explícito';Verified='Vínculo verificado';Unverified='Vínculo não verificado';
        Accepted='Aceita';Correction='Correção';Duplicate='Duplicata';Replay='Repetição de entrega';LateRevision='Revisão tardia';OrphanRevision='Sem criação conhecida'}
    if ($labels.ContainsKey($Value)) { $labels[$Value] } else { $Value }
}
function ConvertTo-TfiWorkspaceCard([string]$State,[string]$Label,$Value,[string]$Context,[string]$Unit='',[string]$EmptyLabel='Indisponível') {
    $text=if ($null -eq $Value) { $EmptyLabel } else { $Value.ToString('N0',[Globalization.CultureInfo]::GetCultureInfo('pt-BR')) }
    $valueClass=if ($null -eq $Value) { 'value unavailable' } else { 'value' }
    '<article class="card kpi"><div class="label">{0}</div><h3>{1}</h3><p class="{2}">{3}{4}</p><p class="sub">{5}</p></article>' -f
        (ConvertTo-TfiMultiHtmlText $State),(ConvertTo-TfiMultiHtmlText $Label),$valueClass,(ConvertTo-TfiMultiHtmlText $text),
        (ConvertTo-TfiMultiHtmlText $(if ($null -ne $Value -and $Unit) {' '+$Unit} else {''})),(ConvertTo-TfiMultiHtmlText $Context)
}

function ConvertTo-TfiOperationalSummary($Plan) {
    if ($null -eq $Plan) {return ''}
    if ($Plan.Schema -cnotin @('TFI.Operational.Plan/1.0','TFI.Operational.Plan/1.1')) {throw 'TFI_OP_PLAN'}
    $b=[Text.StringBuilder]::new()
    $null=$b.Append(('<details id="operational-plan" class="card quality"><summary>Configuração operacional desta execução</summary><p class="note">Revisão {0} · configuração declarada, não disponibilidade aferida. Execução sintética; fontes reais proibidas; som desligado.</p><p>SHA-256 do pacote: <code>{1}</code></p><p>{2} fontes físicas configuradas · {3} trabalhador(es) efetivos · limite de disco {4} MiB · IA {5}.</p>' -f (ConvertTo-TfiMultiHtmlText $Plan.Revision),(ConvertTo-TfiMultiHtmlText $Plan.Fingerprint),(ConvertTo-TfiMultiHtmlText $Plan.PhysicalSources),(ConvertTo-TfiMultiHtmlText $Plan.EffectiveWorkers),(ConvertTo-TfiMultiHtmlText $Plan.MaxDiskMiB),$(if ($Plan.AiEnabled) {'simulada'} else {'desligada'})))
    $null=$b.Append('<div class="table" role="region" aria-label="Canais configurados" tabindex="0"><table><thead><tr><th>Canal</th><th>Configuração</th><th>Início declarado</th><th>Fonte física</th></tr></thead><tbody>')
    $labels=@{TeamsMessage='Teams Mensagens';OutlookEmail='Outlook E-mail';TeamsAgenda='Teams Agenda';OutlookAgenda='Outlook Agenda';Teams='Teams';Outlook='Outlook';SharedOrIndependent='Compartilhada ou independente';Shared='Compartilhada'}
    foreach ($row in $Plan.Channels) {
        $from=if ($null -eq $row.FromUtc) {'Sem corte declarado'} else {
            $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
            $date=[datetimeoffset]::ParseExact($row.FromUtc,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal)
            [TimeZoneInfo]::ConvertTime($date,$zone).ToString('dd/MM/yyyy HH:mm:ss')+' (SP)'
        }
        $cells=@($labels[$row.Channel],$(if ($row.Enabled) {'Habilitado'} else {'Desabilitado'}),$from,$labels[$row.Source])
        $null=$b.Append('<tr><td>'+(@($cells|ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')+'</td></tr>')
    }
    $null=$b.Append('</tbody></table></div><p>As duas superfícies de agenda compartilham uma fonte quando configuradas dessa forma. As fronteiras de captura e a janela de análise são distintas. Alterações de pacote exigem laboratório novo. A retomada governada exige o pacote e o banco vinculados.</p></details>')
    $b.ToString()
}
function ConvertTo-TfiWorkspaceOverview($Teams,$Outlook,$Calendar,$Ai,[string]$TeamsState,[string]$OutlookState,$OperationalPlan=$null,$Demand=$null) {
    $cards=[Collections.Generic.List[string]]::new()
    $teamsReady=$null -ne $Teams -and $Teams.State -cne 'Unavailable' -and $null -ne $Teams.Summary
    $cards.Add((ConvertTo-TfiWorkspaceCard 'Canal · Teams Mensagens' 'Observações de mensagens' $(if ($teamsReady) {$Teams.Summary.Observations}) $(if ($teamsReady) {
        'Snapshot da origem Teams. Repetições e revisões podem gerar observações distintas.'
    } else { 'Estado do canal: '+(Get-TfiMultichannelLabel $TeamsState)+'.' })))
    $cards.Add((ConvertTo-TfiWorkspaceCard 'Canal · Outlook E-mail' 'Mensagens vigentes' $(if ($null -ne $Outlook) {$Outlook.Summary.CurrentMessages}) $(if ($null -ne $Outlook) {
        'Última revisão conhecida das mensagens que continuam vigentes no snapshot.'
    } else { 'Estado do canal: '+(Get-TfiMultichannelLabel $OutlookState)+'.' })))
    if ($null -ne $Calendar) {
        $context='Janela de '+(Format-TfiCalDate $Calendar.WindowStart)+' até antes de '+(Format-TfiCalDate $Calendar.WindowEnd)+'.'
        if ($Calendar.Coverage -ceq 'ControlledComplete') { $context+=' Cobertura completa no corpus.' } else { $context+=' Cobertura parcial.' }
        $cards.Add((ConvertTo-TfiWorkspaceCard 'Domínio · Agenda' 'Tempo ocupado observado' $Calendar.Summary.OccupiedMinutes $context 'min'))
    } else {
        $cards.Add((ConvertTo-TfiWorkspaceCard 'Domínio · Agenda' 'Tempo ocupado observado' $null 'A agenda não foi disponibilizada nesta publicação.'))
    }
    if ($null -ne $Ai) {
        $value=$null
        $emptyLabel='Indisponível'
        $status='A avaliação está indisponível nesta publicação.'
        if ($Ai.State -ceq 'Simulated') {
            $value=0L
            foreach ($row in $Ai.Rows) { if ($row.configuration -ceq $Ai.Configuration) { $value+=$row.calls } }
            $status='Tentativas da configuração atual, somadas somente na unidade de simulação.'
        } elseif ($Ai.State -ceq 'Disabled') { $status='A simulação de IA está desativada.';$emptyLabel='Não aplicável' }
        $cards.Add((ConvertTo-TfiWorkspaceCard 'Domínio · Confiabilidade' 'Tentativas simuladas de IA' $value $status -EmptyLabel $emptyLabel))
    } else {
        $cards.Add((ConvertTo-TfiWorkspaceCard 'Domínio · Confiabilidade' 'Tentativas simuladas de IA' $null 'Não há avaliação de IA nesta publicação.' -EmptyLabel 'Não avaliado'))
    }
    '<section id="workspace-overview" class="workspace-block" hidden><h2>Indicadores por domínio</h2><p class="note">Cada cartão usa sua própria fonte e recorte. Os filtros das visões detalhadas não alteram este resumo.</p><div class="grid workspace-kpis">'+
        ($cards -join '')+'</div>'+(ConvertTo-TfiOperationalSummary $OperationalPlan)+(ConvertTo-TfiCommunicationOverview $Teams $Outlook)+(ConvertTo-TfiWorkstreamSection $Teams $Outlook $Calendar)+(ConvertTo-TfiDemandSection $Demand)+'<div class="section"><h2>Análise executiva das mensagens do Teams</h2><span>Os filtros abaixo se aplicam a esta análise.</span></div></section>'
}

function ConvertTo-TfiMultichannelHtml($Teams,$Outlook,[string]$TeamsState,[string]$OutlookState,[ValidateSet('Sequential','Concurrent')][string]$Mode='Sequential',$Calendar=$null,$Ai=$null,$OperationalPlan=$null,$OperationalHealth=$null,$Simulation=$null,$Followup=$null,$Demand=$null,[switch]$ConfigurationCenterAvailable) {
    $semantic=$null -ne $Outlook -and $Outlook.Schema -ceq 'TFI.Outlook.Insights/1.1'
    $body=[Text.StringBuilder]::new()
    $null=$body.Append('<section id="outlook" hidden><p>As contagens refletem os e-mails observados na base sintética até esta publicação.</p>')
    $null=$body.Append(('<p class="note">Processamento dos e-mails: {0}</p>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $OutlookState))))
    if ($null -ne $Outlook) {
        $s=$Outlook.Summary
        $null=$body.Append(('<h3>Resumo do canal</h3><div class="cards"><article>Observações<strong>{0}</strong></article><article>Entregas distintas<strong>{1}</strong></article><article>Mensagens distintas<strong>{2}</strong></article><article>Revisões<strong>{3}</strong></article><article>Mensagens vigentes<strong>{4}</strong></article></div>' -f $s.Observations,$s.Deliveries,$s.Identities,$s.Revisions,$s.CurrentMessages))
        $null=$body.Append('<h3>Explorar e-mails</h3>')
        if ($semantic) {
            $null=$body.Append('<div class="card quality"><h3>Como os e-mails foram classificados</h3><p>Escolha uma versão da classificação para consultar mensagens avaliadas pelas mesmas regras. Os totais do canal incluem todas as versões.</p><label>Versão da classificação <select id="mail-partition">')
            foreach ($partition in $Outlook.Partitions) {
                $null=$body.Append(('<option value="{0}">{1} · {2} · {3} revisões / {4} vigentes</option>' -f (ConvertTo-TfiMultiHtmlText $partition.Key),(ConvertTo-TfiMultiHtmlText $partition.Method),$partition.Configuration.Substring(0,12),$partition.History,$partition.Current))
            }
            $null=$body.Append('</select></label><p id="mail-lineage"></p></div>')
        }

        $null=$body.Append('<p>Escolha entre as mensagens vigentes e o histórico de revisões, que inclui exclusões. As datas mostram quando cada revisão foi observada, no horário de São Paulo.</p><div class="filters"><label>O que mostrar <select id="mail-basis"><option value="Current">Mensagens vigentes</option><option value="History">Histórico de revisões</option></select></label><label>Direção <select id="mail-direction"><option value="">Todas</option><option value="Received">Recebidos</option><option value="Sent">Enviados</option><option value="Unknown">Desconhecida</option></select></label><label>Pasta <select id="mail-folder"><option value="">Todas</option><option value="Inbox">Caixa de entrada</option><option value="Sent">Enviados</option><option value="Archive">Arquivo</option><option value="Unknown">Desconhecida</option></select></label><label>Categoria <select id="mail-category"><option value="">Todas</option><option value="OperationalDemand">Demanda operacional</option><option value="Informational">Informativo</option><option value="Inconclusive">Inconclusivo</option><option value="Greeting">Saudação</option><option value="Deleted">Excluído</option></select></label><label>Prioridade <select id="mail-priority"><option value="">Todas</option><option>P1</option><option>P2</option><option>P3</option><option>P4</option><option>PX</option></select></label><label>Envolvimento <select id="mail-involvement"><option value="">Todos</option><option value="To">Para</option><option value="Cc">Cc</option><option value="Sender">Remetente</option><option value="Unknown">Desconhecido</option></select></label><label>Origem <select id="mail-party"><option value="">Todas</option><option value="Internal">Interno</option><option value="External">Externo</option><option value="Unknown">Desconhecida</option></select></label><label>Atenção <select id="mail-attention"><option value="">Todas</option><option value="Alert">Alertar (simulado)</option><option value="Defer">Adiar</option><option value="Suppress">Suprimir</option><option value="Inconclusive">Inconclusiva</option></select></label><label>Notificação de agenda <select id="mail-notice"><option value="">Todas</option><option value="None">Nenhuma</option><option value="Invite">Convite</option><option value="Update">Atualização</option><option value="Cancel">Cancelamento</option><option value="Reminder">Lembrete</option><option value="Forward">Encaminhamento</option><option value="Response">Resposta</option><option value="Share">Compartilhamento</option></select></label><label>De (dd/mm/aaaa) <input id="mail-from" type="text" inputmode="numeric" maxlength="10" placeholder="dd/mm/aaaa"></label><label>Até (dd/mm/aaaa) <input id="mail-until" type="text" inputmode="numeric" maxlength="10" placeholder="dd/mm/aaaa"></label><button type="button" id="mail-reset">Limpar filtros</button></div><p id="mail-total" role="status"></p><div class="recap" id="mail-recap" aria-label="Indicadores do recorte"></div><p id="mail-chart-basis" class="note"></p><div class="charts"><article><h3>Mensagens por categoria</h3><div id="mail-distribution" class="bars" aria-label="Distribuição por categoria"></div></article><article><h3>Direcionamento</h3><div id="mail-involvement-chart" class="bars"></div></article><article><h3>Origem</h3><div id="mail-party-chart" class="bars"></div></article><article><h3>Prioridade</h3><div id="mail-priority-chart" class="bars"></div></article><article><h3>Atenção calculada</h3><div id="mail-attention-chart" class="bars"></div></article><article><h3>Notificações de agenda</h3><div id="mail-notice-chart" class="bars"></div></article></div>')
        if ($semantic) {
            $null=$body.Append('<div class="charts"><article><h3>Ocorrências por dia</h3><div class="bars" id="mail-occurred-day-chart"></div></article><article><h3>Semana de ocorrência (segunda-feira)</h3><div class="bars" id="mail-occurred-week-chart"></div></article><article><h3>Mês de ocorrência</h3><div class="bars" id="mail-occurred-month-chart"></div></article><article><h3>Hora de ocorrência</h3><div class="bars" id="mail-occurred-hour-chart"></div></article><article><h3>Evidência de responsabilidade</h3><div class="bars" id="mail-responsibility-chart"></div></article><article><h3>Precisão de prazo</h3><div class="bars" id="mail-deadline-chart"></div></article><article><h3>Vínculo de resposta</h3><div class="bars" id="mail-response-chart"></div></article><article><h3>Razão classificatória</h3><div class="bars" id="mail-reason-chart"></div></article></div>')
        }
        $null=$body.Append('<div class="table" role="region" aria-label="Tabela de e-mails no recorte" tabindex="0"><table><thead><tr><th>Dia da observação</th><th>Direção</th><th>Pasta</th><th>Envolvimento</th><th>Origem</th><th>Categoria</th><th>Prioridade</th><th>Atenção</th><th>Notificação de agenda</th><th>Quantidade</th>')
        if ($semantic) {
            $null=$body.Append('<th>Ocorrência (SP)</th><th>Evidência</th><th>Prazo explícito (SP)</th><th>Vínculo de resposta</th>')
        }
        $null=$body.Append('</tr></thead><tbody id="mail-outrows">')
        foreach ($row in $Outlook.Rows) {
            $day=[datetime]::ParseExact($row.business_day,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
            $cells=@($day,(Get-TfiMultichannelLabel $row.direction),(Get-TfiMultichannelLabel $row.folder),(Get-TfiMultichannelLabel $row.involvement),(Get-TfiMultichannelLabel $row.party_scope),(Get-TfiMultichannelLabel $row.category),$row.priority,(Get-TfiMultichannelLabel $row.attention),(Get-TfiMultichannelLabel $row.meeting_notice),$row.value)
            $encoded=@($cells | ForEach-Object { ConvertTo-TfiMultiHtmlText $_ })
            $attributes=''
            if ($semantic) {
                $occurrence=[datetime]::ParseExact($row.occurred_day,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
                $deadlineLabel=if ($row.method -ceq 'outlook-rules-1.0') {'Não avaliado'} elseif ($null -eq $row.deadline_local) {'—'} else {$row.deadline_local}
                $deadlineDimension=if ($row.method -ceq 'outlook-rules-1.0') {'NotEvaluated'} else {$row.deadline_precision}
                $cells+=@(($occurrence+' · '+('{0:00}h' -f $row.occurred_hour)),(Get-TfiMultichannelLabel $row.responsibility),$deadlineLabel,(Get-TfiMultichannelLabel $row.response_link))
                $encoded=@($cells | ForEach-Object { ConvertTo-TfiMultiHtmlText $_ })
                $attributes=(' data-partition="{0}" data-occurred-day="{1}" data-occurred-week="{2}" data-occurred-month="{3}" data-occurred-hour="{4}" data-responsibility="{5}" data-deadline="{6}" data-response="{7}" data-reason="{8}" data-response-count="{9}" data-response-seconds="{10}"' -f (ConvertTo-TfiMultiHtmlText $row.partition),$row.occurred_day,$row.occurred_week,$row.occurred_month,$row.occurred_hour,(ConvertTo-TfiMultiHtmlText $row.responsibility),(ConvertTo-TfiMultiHtmlText $deadlineDimension),(ConvertTo-TfiMultiHtmlText $row.response_link),(ConvertTo-TfiMultiHtmlText $row.reason),$row.response_count,$row.response_seconds)
            }
            $null=$body.Append(('<tr data-basis="{0}" data-direction="{1}" data-folder="{2}" data-value="{3}" data-day="{5}" data-category="{6}" data-priority="{7}" data-involvement="{8}" data-party="{9}" data-attention="{10}" data-notice="{11}"{12}><td>{4}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $row.basis),(ConvertTo-TfiMultiHtmlText $row.direction),(ConvertTo-TfiMultiHtmlText $row.folder),$row.value,($encoded -join '</td><td>'),$row.business_day,(ConvertTo-TfiMultiHtmlText $row.category),(ConvertTo-TfiMultiHtmlText $row.priority),(ConvertTo-TfiMultiHtmlText $row.involvement),(ConvertTo-TfiMultiHtmlText $row.party_scope),(ConvertTo-TfiMultiHtmlText $row.attention),(ConvertTo-TfiMultiHtmlText $row.meeting_notice),$attributes))
        }
        $null=$body.Append('</tbody></table></div><details id="mail-coverage-details"><summary>Qualidade e cobertura dos e-mails</summary><p>Veja como cada observação foi tratada. A cobertura da fonte ainda é desconhecida.</p><table><thead><tr><th>Tratamento da observação</th><th>Quantidade</th></tr></thead><tbody>')
        foreach ($row in $Outlook.Dispositions) { $null=$body.Append(('<tr><td>{0}</td><td>{1}</td></tr>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $row.disposition)),$row.value)) }
        $null=$body.Append('</tbody></table></details>')
        if ($semantic -and $null -ne $Outlook.PSObject.Properties['Action'] -and $null -ne $Outlook.Action) {
            $null=$body.Append((ConvertTo-TfiOutlookActionSection $Outlook.Action))
        }
    } else { $null=$body.Append('<p>Os e-mails do Outlook ainda não estão disponíveis nesta execução.</p>') }
    $null=$body.Append('</section>')
    if ($null -ne $Calendar) { $null=$body.Append((ConvertTo-TfiCalendarSection $Calendar)) }
    else { $null=$body.Append('<section id="calendar" hidden><p class="empty">A agenda não foi disponibilizada nesta publicação.</p></section>') }
    if ($null -ne $Ai) { $null=$body.Append((ConvertTo-TfiAiSection $Ai)) }
    else { $null=$body.Append('<section id="complementary-ai" hidden><p class="empty">Não há avaliação de IA nesta publicação.</p></section>') }
    $null=$body.Append((ConvertTo-TfiOperationalHealthSection $OperationalHealth $OperationalPlan $Simulation))
    $overview=ConvertTo-TfiWorkspaceOverview $Teams $Outlook $Calendar $Ai $TeamsState $OutlookState $OperationalPlan $Demand
    if ($null -eq $Teams) { $Teams=[pscustomobject]@{Schema='TFI.Insights/1.0';State='Unavailable'} }
    $modeLabel=if ($Mode -ceq 'Concurrent') {'AQUISIÇÃO CONCORRENTE'} else {'SEQUENCIAL'}
    $status=$modeLabel
    ConvertTo-TfiReportHtml $Teams -ChannelContent $body.ToString() -WorkspaceOverview $overview -ChannelStatus $status -TeamsChannelStatus (Get-TfiMultichannelLabel $TeamsState) -Followup $Followup -ConfigurationCenterAvailable:$ConfigurationCenterAvailable
}

function Write-TfiMultichannelReport($Store,[string]$Name,$Teams,$Outlook,[string]$TeamsState,[string]$OutlookState,
    [ValidateSet('Sequential','Concurrent')][string]$Mode='Sequential',$Calendar=$null,$Ai=$null,
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,47}\.html\z')][string]$ReportFile='multichannel.html',$OperationalPlan=$null,$OperationalHealth=$null,$Simulation=$null,$Followup=$null,$Demand=$null) {
    $center=$false
    if ($null -ne $OperationalPlan) {
        try {$center=Publish-TfiConfigurationCenterAssets $Store $Name} catch {Write-Host 'TFI_CONFIGURATION_CENTER_PUBLICATION_FAILED'}
    }
    $html=ConvertTo-TfiMultichannelHtml $Teams $Outlook $TeamsState $OutlookState $Mode $Calendar $Ai $OperationalPlan $OperationalHealth $Simulation $Followup $Demand -ConfigurationCenterAvailable:$center
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$document,$reportFile)
        $directory=Get-TfiDbRoot $lab $false
        if ($directory -ine $expected) { throw 'TFI_MC_REPORT_ROOT' }
        $directory=Join-Path $directory 'reports'
        if (-not (Test-Path -LiteralPath $directory)) { New-TfiPrivateDirectory $directory }
        Assert-TfiPrivateAcl $directory $true
        $target=Join-Path $directory $reportFile
        Assert-TfiDbFiles $target
        $temporary=Join-Path $directory ('report-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
        try {
            try {
                $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($document)
                $stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)
            } finally { $stream.Dispose() }
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary,$target) }
        } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
        $target
    } $Name $Store.Directory $html $ReportFile
}


function Publish-TfiConfigurationCenterAssets($Store,[string]$Name) {
    # Only repository-built offline assets, never private configuration.
    $source=Join-Path $PSScriptRoot 'operational'
    $names=@{'editor.html'='configuration.html';'acquisition.html'='acquisition.html'}
    foreach ($asset in $names.Keys) {
        if (-not [IO.File]::Exists((Join-Path $source $asset))) {return $false}
    }
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$assets,$names)
        $root=Get-TfiDbRoot $lab $false
        if ($root -ine $expected) {throw 'TFI_MC_REPORT_ROOT'}
        $dir=Join-Path $root 'reports'
        if (-not (Test-Path -LiteralPath $dir)) {New-TfiPrivateDirectory $dir}
        Assert-TfiPrivateAcl $dir $true
        foreach ($asset in $names.Keys) {
            $from=Join-Path $assets $asset;$target=Join-Path $dir $names[$asset]
            Assert-TfiDbFiles $target
            if ([IO.File]::Exists($target) -and (Get-FileHash -LiteralPath $target).Hash -ceq (Get-FileHash -LiteralPath $from).Hash) {continue}
            $bytes=[IO.File]::ReadAllBytes($from)
            if ($bytes.Length -gt 2097152) {throw 'TFI_CONFIGURATION_CENTER_SIZE'}
            $temporary=Join-Path $dir ('configuration-'+[guid]::NewGuid().ToString('N')+'.tmp')
            try {
                $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
                try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
                if ([IO.File]::Exists($target)) {[IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value)}
                else {[IO.File]::Move($temporary,$target)}
            } finally {if ([IO.File]::Exists($temporary)) {[IO.File]::Delete($temporary)}}
        }
        $true
    } $Name $Store.Directory $source $names
}
