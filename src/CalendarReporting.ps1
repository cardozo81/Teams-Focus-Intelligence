# Painel de agenda no mesmo HTML, sem IDs de ocorrência, nomes ou conteúdo original.
function Get-TfiCalLabel([string]$Value) {
    $labels=@{Operational='Operacional';Strategic='Estratégico';Project='Projeto';Governance='Governança';Leadership='Liderança';Customer='Cliente/fornecedor';Training='Treinamento';Routine='Rotina';Individual='Individual';Focus='Foco';Personal='Pessoal';Inconclusive='Inconclusivo';Online='On-line';InPerson='Presencial';Hybrid='Híbrido';Busy='Ocupado';Tentative='Provisório';Free='Livre';OutOfOffice='Fora do escritório';Unknown='Desconhecido';Accepted='Aceito';Declined='Recusado';Pending='Pendente';NotApplicable='Não aplicável';Organizer='Organizador';Required='Obrigatório';Optional='Opcional';Internal='Interno';External='Externo';Mixed='Misto';Eligible='Elegível';Excluded='Excluído da ocupação';TentativeExcluded='Provisório excluído';Shared='Calendário compartilhado';Independent='Calendário independente';Review='Revisar (simulado)';Informational='Informativo';Suppress='Suprimir';Created='Criação';Updated='Atualização';Cancelled='Cancelamento';Deleted='Exclusão';Initial='Inicial';Time='Horário/duração';Status='Status';Participants='Participantes';Modality='Modalidade';Content='Conteúdo';Recurrence='Recorrência';Response='Resposta';Other='Outra';Stable='Chave estável observada';Contextual='Contextual, não confirmada';Contradictory='Contraditória';Conflict='Conflito de representação';Duplicate='Duplicata';Replay='Replay';Correction='Correção';LateRevision='Revisão tardia';OrphanRevision='Sem criação conhecida';Notice='Notificação';Invite='Convite';Update='Alteração';Cancel='Cancelamento';Reminder='Lembrete';Forward='Encaminhamento';Share='Compartilhamento';Received='Recebida';Sent='Enviada';OutlookEmail='Outlook E-mail';TeamsMessage='Teams Mensagens';Available='Disponível';Unavailable='Indisponível';ControlledComplete='Corpus controlado completo';Partial='Parcial / desconhecida'}
    if ($labels.ContainsKey($Value)) {$labels[$Value]} else {$Value}
}
function Format-TfiCalNumber($Value) {
    if ($null -eq $Value) { return 'Não aferido' }
    ([double]$Value).ToString('0.##',[Globalization.CultureInfo]::InvariantCulture)
}
function ConvertTo-TfiCalDataNumber($Value) {
    if ($null -eq $Value) { return '' }
    ([double]$Value).ToString('R',[Globalization.CultureInfo]::InvariantCulture)
}
function Format-TfiCalDate([string]$Value) {
    [datetime]::ParseExact($Value,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
}
function ConvertTo-TfiCalendarSection($Calendar) {
    $hasAnalysis=$null -ne $Calendar.PSObject.Properties['Analysis']
    if ($hasAnalysis -and $null -ne $Calendar.Analysis) {
        return (ConvertTo-TfiAnalyticalAgenda $Calendar)
    }
    $b=[Text.StringBuilder]::new()
    $s=$Calendar.Summary
    $null=$b.Append('<section id="calendar" hidden><p>Compromissos do Outlook e do Teams no período. Quando os dois canais mostram o mesmo evento do calendário compartilhado, ele conta uma vez na ocupação.</p>')
    if ($hasAnalysis) { $null=$b.Append('<p class="banner">A grade analítica excede o limite de publicação. A consulta diária e o histórico agregado continuam disponíveis.</p>') }
    $coverageText=if ($Calendar.Coverage -ceq 'ControlledComplete') {'Cobertura completa no cenário de teste.'} else {'A cobertura está incompleta. Os tempos observados estão disponíveis, mas ainda não é possível calcular o percentual da jornada nem estimar tempo livre.'}
    $null=$b.Append(('<p class="banner">{0}</p><p class="note">Janela observada de {1} até antes de {2}, no horário de São Paulo. Compromissos provisórios {3}.</p>' -f
        (ConvertTo-TfiMultiHtmlText $coverageText),(Format-TfiCalDate $Calendar.WindowStart),(Format-TfiCalDate $Calendar.WindowEnd),
        $(if ($Calendar.IncludeTentative) {'incluídos'} else {'excluídos'})))
    $coverage=[Text.StringBuilder]::new()
    $null=$coverage.Append('<div class="cards">')
    foreach ($item in @(@('Observações',$s.Observations),@('Entregas',$s.Deliveries),@('Revisões',$s.Revisions),@('Identidades históricas',$s.Identities),@('Ocorrências vigentes na janela',$s.CurrentOccurrences),@('Recorrentes',$s.RecurringOccurrences),@('Séries distintas (estoque)',$s.DistinctSeries),@('Respostas pendentes',$s.PendingOccurrences),@('Aceitas',$s.AcceptedOccurrences),@('Provisórias',$s.TentativeOccurrences),@('Recusadas',$s.DeclinedOccurrences),@('Exceções',$s.Exceptions),@('Canceladas (estoque de status)',$s.Cancelled),@('Excluídas (estoque de status)',$s.Deleted),@('Notificações distintas',$s.Notices))) {
        $null=$coverage.Append(('<article>{0}<strong>{1}</strong></article>' -f (ConvertTo-TfiMultiHtmlText $item[0]),$item[1]))
    }
    $null=$coverage.Append('</div>')
    $null=$b.Append('<h3>Ocupação no período</h3><p>O tempo bruto soma cada compromisso. O tempo único conta uma vez cada minuto ocupado. O conflito mostra por quantos minutos houve dois ou mais compromissos ao mesmo tempo.</p><label>Período <select id="cal-period"><option value="">Janela inteira</option>')
    foreach ($week in @($Calendar.Days.Week | Sort-Object -Unique)) { $null=$b.Append(('<option value="w:{0}">Semana de {1}</option>' -f $week,(Format-TfiCalDate $week))) }
    foreach ($month in @($Calendar.Days.Month | Sort-Object -Unique)) { $null=$b.Append(('<option value="m:{0}">Mês {1}/{2}</option>' -f $month,$month.Substring(5,2),$month.Substring(0,4))) }
    foreach ($day in $Calendar.Days) {
        $null=$b.Append(('<option value="{0}">{1}</option>' -f $day.Day,(Format-TfiCalDate $day.Day)))
    }
    $null=$b.Append('</select></label><p id="cal-current-period" class="note" role="status"></p><div id="cal-cards" class="recap" aria-live="polite"></div><div class="charts"><article><h3>Evolução diária</h3><div id="cal-trend" class="bars"></div></article></div><details id="cal-duration-details"><summary>Detalhar duração, jornada e valores por dia</summary><div id="cal-secondary-cards" class="recap"></div><div class="table" role="region" aria-label="Tempos observados por dia" tabindex="0"><table><thead><tr><th>Dia</th><th>Bruto</th><th>Único</th><th>Conflito</th><th>Jornada</th><th>Dentro</th><th>Fora</th><th>Ocupação</th><th>Livre teórico</th><th>Blocos livres</th><th>Maior bloco</th><th>Estado</th></tr></thead><tbody id="cal-days">')
    foreach ($day in $Calendar.Days) {
        $null=$b.Append(('<tr data-day="{0}" data-gross="{1}" data-occupied="{2}" data-conflict="{3}" data-work="{4}" data-within="{5}" data-outside="{6}" data-meeting-gross="{7}" data-meeting-occupied="{8}" data-meeting-conflict="{9}" data-focus="{10}" data-recurring="{11}" data-coverage="{12}" data-free="{13}" data-blocks="{14}" data-longest="{15}" data-week="{16}" data-month="{17}">' -f $day.Day,(ConvertTo-TfiCalDataNumber $day.GrossMinutes),(ConvertTo-TfiCalDataNumber $day.OccupiedMinutes),(ConvertTo-TfiCalDataNumber $day.ConflictMinutes),(ConvertTo-TfiCalDataNumber $day.WorkMinutes),(ConvertTo-TfiCalDataNumber $day.WithinWorkMinutes),(ConvertTo-TfiCalDataNumber $day.OutsideWorkMinutes),(ConvertTo-TfiCalDataNumber $day.MeetingGrossMinutes),(ConvertTo-TfiCalDataNumber $day.MeetingOccupiedMinutes),(ConvertTo-TfiCalDataNumber $day.MeetingConflictMinutes),(ConvertTo-TfiCalDataNumber $day.FocusProtectedMinutes),(ConvertTo-TfiCalDataNumber $day.RecurringMinutes),$day.Coverage,(ConvertTo-TfiCalDataNumber $day.FreeMinutes),(ConvertTo-TfiCalDataNumber $day.FreeBlocks),(ConvertTo-TfiCalDataNumber $day.LongestFreeMinutes),$day.Week,$day.Month))
        $cells=@((Format-TfiCalDate $day.Day),(Format-TfiCalNumber $day.GrossMinutes),(Format-TfiCalNumber $day.OccupiedMinutes),(Format-TfiCalNumber $day.ConflictMinutes),(Format-TfiCalNumber $day.WorkMinutes),(Format-TfiCalNumber $day.WithinWorkMinutes),(Format-TfiCalNumber $day.OutsideWorkMinutes),$(if ($null -eq $day.OccupancyPercent) {'Não aferido'} else {(Format-TfiCalNumber $day.OccupancyPercent)+'%'}),(Format-TfiCalNumber $day.FreeMinutes),(Format-TfiCalNumber $day.FreeBlocks),(Format-TfiCalNumber $day.LongestFreeMinutes),(Get-TfiCalLabel $day.Coverage))
        $null=$b.Append('<td>'+(@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')+'</td></tr>')
    }
    $null=$b.Append('</tbody></table></div></details><h3>Mapa horário de ocupação</h3><p>A cor representa até 60 minutos ocupados por hora. Em dias com cobertura parcial, uma célula sem cor indica que nenhum compromisso foi observado naquele horário.</p><div class="table" role="region" aria-label="Mapa horário de ocupação" tabindex="0"><table class="cal-heat"><thead><tr><th>Dia</th>')
    for ($h=0;$h -lt 24;$h++) {$null=$b.Append(('<th>{0:00}h</th>' -f $h))}
    $null=$b.Append('</tr></thead><tbody id="cal-heat">')
    foreach ($day in $Calendar.Days) {
        $null=$b.Append(('<tr data-day="{0}" data-week="{2}" data-month="{3}"><th>{1}</th>' -f $day.Day,(Format-TfiCalDate $day.Day),$day.Week,$day.Month))
        foreach ($minutes in $day.HourMinutes) {
            $level=[int][Math]::Min(4,[Math]::Ceiling($minutes/15.0))
            $null=$b.Append(('<td class="heat-{0}" title="{1} min">{1}</td>' -f $level,(Format-TfiCalNumber $minutes)))
        }
        $null=$b.Append('</tr>')
    }
    $detailRows=if (-not $hasAnalysis) {$Calendar.Detail}
    $null=$b.Append('</tbody></table></div><div'+$(if ($hasAnalysis) {' hidden'})+'><h3>Explorar compromissos</h3><p>A categoria, a resposta e os demais filtros abaixo mudam somente a lista e sua composição. Para mudar também os totais de ocupação, selecione outro período acima. A duração de cada compromisso é medida na janela inteira.</p><div class="filters" aria-label="Filtros de compromissos">')
    foreach ($dim in @('Category','Response','Organizer','Source','Eligibility')) {
        $label=switch ($dim) {'Category' {'Categoria'} 'Response' {'Resposta'} 'Organizer' {'Organizador'} 'Source' {'Proveniência'} 'Eligibility' {'Elegibilidade'}}
        $null=$b.Append(('<label>{0} <select id="cal-{1}"><option value="">Todos</option>' -f $label,$dim.ToLowerInvariant()))
        foreach ($value in @($detailRows | ForEach-Object {$_.$dim} | Sort-Object -Unique)) {
            $null=$b.Append(('<option value="{0}">{1}</option>' -f (ConvertTo-TfiMultiHtmlText $value),(ConvertTo-TfiMultiHtmlText (Get-TfiCalLabel $value))))
        }
        $null=$b.Append('</select></label>')
    }
    $null=$b.Append('</div><p id="cal-detail-total" role="status"></p><div class="charts"><article><h3>Compromissos por categoria</h3><div id="cal-composition" class="bars"></div></article></div><div class="table" role="region" aria-label="Lista de compromissos observados" tabindex="0"><table><thead><tr><th>Início</th><th>Fim</th><th>Minutos na janela</th><th>Categoria</th><th>Disponibilidade</th><th>Resposta</th><th>Papel</th><th>Organizador</th><th>Participantes (obrig./opc.)</th><th>Composição</th><th>Modalidade</th><th>Atenção</th><th>Recorrente / exceção</th><th>Dia inteiro</th><th>Proveniência</th><th>Representações observadas</th><th>Elegibilidade</th></tr></thead><tbody id="cal-detail">')
    foreach ($e in $detailRows) {
        $null=$b.Append(('<tr data-first="{0}" data-last="{1}" data-category="{2}" data-response="{3}" data-organizer="{4}" data-source="{5}" data-eligibility="{6}" data-minutes="{7}">' -f $e.FirstDay,$e.LastDay,$e.Category,$e.Response,$e.Organizer,$e.Source,$e.Eligibility,(ConvertTo-TfiCalDataNumber $e.Minutes)))
        $participants=(Format-TfiCalNumber $e.Required)+' / '+(Format-TfiCalNumber $e.Optional)
        $cells=@($e.StartLocal,$e.EndLocal,(Format-TfiCalNumber $e.Minutes),(Get-TfiCalLabel $e.Category),(Get-TfiCalLabel $e.Availability),(Get-TfiCalLabel $e.Response),(Get-TfiCalLabel $e.Role),(Get-TfiCalLabel $e.Organizer),$participants,(Get-TfiCalLabel $e.ParticipantScope),(Get-TfiCalLabel $e.Modality),(Get-TfiCalLabel $e.Attention),($(if ($e.Recurring) {'Sim'} else {'Não'})+' / '+$(if ($e.Exception) {'Sim'} else {'Não'})),$(if ($e.AllDay) {'Sim'} else {'Não'}),(Get-TfiCalLabel $e.Source),$e.Representations,(Get-TfiCalLabel $e.Eligibility))
        $null=$b.Append('<td>'+(@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')+'</td></tr>')
    }
    $null=$b.Append('</tbody></table></div></div>')
    $null=$b.Append((ConvertTo-TfiCalendarQuality $Calendar $coverage.ToString()))
    $null=$b.Append('</section>')
    $b.ToString()
}

function ConvertTo-TfiCalendarNoticeEvidence($Projection) {
    if ($Projection.Schema -cne 'TFI.Calendar.NoticeEvidence/1.0') {throw 'TFI_CAL_NOTICE_PROJECTION_CONTRACT'}
    if ($Projection.State -ceq 'Unavailable') {return '<p id="cal-notice-evidence" class="note">Projeção de evidências de notificações indisponível.</p>'}
    $labels=@{NoCandidate='Sem candidato';Contradictory='Evidência contraditória';MultipleCandidates='Múltiplos candidatos';StableObserved='Chave estável observada na captura';ContextualOnly='Contextual, não confirmada';Unknown='Desconhecida';TargetUnknown='Alvo não observado';TargetConflict='Conflito de representação atual';TargetCancelled='Ocorrência cancelada';TargetDeleted='Ocorrência excluída';TargetObserved='Ocorrência observada';NotEstablished='Não estabelecido'}
    $b=[Text.StringBuilder]::new()
    $n=0L;$c=0L
    foreach ($row in $Projection.Rows) {$n+=$row.Notices;$c+=$row.Candidates}
    $null=$b.Append(('<div id="cal-notice-evidence"><h3>Comunicações de agenda · evidência e estado do alvo</h3><p class="note">Fronteira de captura das fontes selecionadas, independente da janela de ocupação. {0} notificações observadas e {1} relações candidatas; unidades distintas. Chave estável é evidência histórica, não prova confirmação de presença. Nenhuma associação direta com mensagem persistida no Teams ou Outlook foi estabelecida.</p>' -f $n,$c))
    if ($Projection.State -ceq 'Empty') {$null=$b.Append('<p>Sem notificações materializadas nas fontes selecionadas; cobertura externa não aferida.</p>')}
    $null=$b.Append('<div class="table" role="region" aria-label="Evidências de notificações por superfície" tabindex="0"><table><thead><tr><th>Superfície</th><th>Natureza</th><th>Direção</th><th>Papel</th><th>Atenção</th><th>Evidência</th><th>Estado atual do alvo</th><th>Notificações</th><th>Candidatos</th></tr></thead><tbody id="cal-notice-evidence-rows">')
    foreach ($row in $Projection.Rows) {
        $cells=@((Get-TfiCalLabel $row.Surface),(Get-TfiCalLabel $row.Nature),(Get-TfiCalLabel $row.Direction),(Get-TfiCalLabel $row.Role),(Get-TfiCalLabel $row.Attention),$labels[$row.RelationState],$labels[$row.TargetState],$row.Notices,$row.Candidates)
        $null=$b.Append(('<tr data-notices="{0}" data-candidates="{1}"><td>{2}</td></tr>' -f $row.Notices,$row.Candidates,(@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')))
    }
    $null=$b.Append('</tbody></table></div></div>')
    $b.ToString()
}

function ConvertTo-TfiCalendarQuality($Calendar,[string]$SummaryCards='') {
    $b=[Text.StringBuilder]::new()
    $null=$b.Append('<details id="cal-coverage-details"><summary>Qualidade e cobertura da agenda</summary>')
    if ($SummaryCards) { $null=$b.Append($SummaryCards) }
    else {
        $s=$Calendar.Summary
        $null=$b.Append(('<p>Registro integral da publicação: {0} observações, {1} entregas, {2} revisões, {3} ocorrências vigentes na janela, {4} séries no estoque e {5} notificações distintas.</p>' -f
            $s.Observations,$s.Deliveries,$s.Revisions,$s.CurrentOccurrences,$s.DistinctSeries,$s.Notices))
    }
    $null=$b.Append(('<h3>Histórico de alterações e fontes</h3><p class="note">Método {0} · configuração {1}.</p><div class="charts">' -f (ConvertTo-TfiMultiHtmlText $Calendar.Method),$Calendar.ClassificationFingerprint.Substring(0,12)))
    foreach ($block in @(@{Title='Revisões por alteração';Rows=$Calendar.History;Fields=@('Kind','Change')},@{Title='Disposições de captura';Rows=$Calendar.Dispositions;Fields=@('Disposition')},@{Title='Notificações (não são reuniões)';Rows=$Calendar.Notices;Fields=@('Nature','Direction','Role','Priority','Attention')},@{Title='Evidências de relações (candidatos, não eventos)';Rows=$Calendar.Relations;Fields=@('Evidence')},@{Title='Proveniência de notificações';Rows=$Calendar.NoticeSources;Fields=@('Surface')})) {
        $null=$b.Append(('<article><h3>{0}</h3><table>' -f (ConvertTo-TfiMultiHtmlText $block.Title)))
        foreach ($row in $block.Rows) {
            $name=@(foreach ($field in $block.Fields) {Get-TfiCalLabel ([string]$row.$field)}) -join ' · '
            $null=$b.Append(('<tr><td>{0}</td><td>{1}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $name),$row.Value))
        }
        $null=$b.Append('</table></article>')
    }
    $null=$b.Append('</div>')
    if ($null -ne $Calendar.PSObject.Properties['NoticeEvidence'] -and $null -ne $Calendar.NoticeEvidence) { $null=$b.Append((ConvertTo-TfiCalendarNoticeEvidence $Calendar.NoticeEvidence)) }
    $null=$b.Append('<h3>Fronteiras de captura</h3><table><thead><tr><th>Fonte sintética</th><th>Estado</th><th>Posição / corpus</th><th>Observações</th></tr></thead><tbody>')
    foreach ($source in $Calendar.Sources) {
        $name=if ($source.Source -ceq 'cal-shared') {'Compartilhada (Outlook/Teams)'} else {'Independente (Teams)'}
        $null=$b.Append(('<tr><td>{0}</td><td>{1}</td><td>{2}/{3}</td><td>{4}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $name),(ConvertTo-TfiMultiHtmlText (Get-TfiCalLabel $source.State)),$source.Position,$source.Expected,$source.Observations))
    }
    $null=$b.Append('</tbody></table><p>Notificações e relações nunca criam/alteram eventos ou ocupação. Contagens por participante não significam pessoas distintas. Eventos de agenda têm sua própria contagem.</p></details>')
    $b.ToString()
}

function ConvertTo-TfiAnalyticalAgenda($Calendar) {
    $json=ConvertTo-Json -InputObject $Calendar.Analysis -Depth 9 -Compress
    $json=$json.Replace('&','\u0026').Replace('<','\u003c').Replace('>','\u003e').Replace([string][char]0x2028,'\u2028').Replace([string][char]0x2029,'\u2029')
    $form=@'
<section id="calendar" class="agenda-workspace" hidden>
<p>Compromissos observados no Outlook e no Teams. O calendário compartilhado conta uma vez; o filtro por canal usa as superfícies observadas, que podem se sobrepor.</p>
<form id="agenda-period" class="card agenda-controls">
<h2>Período e filtros</h2>
<p id="agenda-window" class="note"></p>
<div class="filterrow">
<label class="field">Visão<select id="agenda-mode"><option value="week">Semana</option><option value="day">Dia</option><option value="month">Mês</option></select></label>
<button id="agenda-prev" type="button">Anterior</button>
<label class="field date">Dia de referência<input id="agenda-anchor" type="date" lang="pt-BR"></label>
<button id="agenda-next" type="button">Próximo</button>
<label><input id="agenda-whole" type="checkbox" checked> Analisar a janela inteira</label>
</div>
<p class="note">Desmarque a janela inteira para analisar o dia, a semana ou o mês da grade. Um intervalo personalizado prevalece sobre o período da grade.</p>
<details id="agenda-range-details"><summary>Intervalo personalizado, com segundos</summary>
<div class="filterrow">
<label class="field date">De, data<input id="agenda-from-day" type="date" lang="pt-BR"></label>
<label class="field">Hora inicial<input id="agenda-from-time" type="time" step="1" value="00:00:00"></label>
<label class="field date">Até, fim exclusivo<input id="agenda-to-day" type="date" lang="pt-BR"></label>
<label class="field">Hora final<input id="agenda-to-time" type="time" step="1" value="00:00:00"></label>
<button id="agenda-clear-range" type="button">Retirar intervalo</button>
</div>
</details>
<div id="agenda-filters" class="filterrow"></div>
<button id="agenda-reset" type="button">Restaurar recorte e filtros</button>
<p id="agenda-error" role="alert" hidden></p>
</form>
<div id="agenda-coverage" class="banner" role="status"></div>
<h2>Ocupação observada</h2>
<p class="note">Bruto soma cada compromisso; único conta cada segundo ocupado uma vez; sobreposição exige pelo menos dois compromissos simultâneos. Disponibilidade global considera todos os eventos elegíveis da janela selecionada.</p>
<div id="agenda-kpis" class="grid kpis" aria-live="polite"></div>
<details id="agenda-metrics" class="card"><summary>Jornada, simultaneidade, fragmentação e recorrência</summary><div id="agenda-extra"></div><div id="agenda-conflicts" class="table" tabindex="0" role="region" aria-label="Faixas em sobreposição"></div></details>
<div class="card"><h2>Grade de compromissos</h2><p id="agenda-grid-caption" class="note"></p>
<p class="note">A grade usa o período visível. A lista alternativa abaixo usa o recorte analítico. O rótulo identifica finalidade, origem e status. Fundo salmão indica sobreposição de elegíveis; contorno tracejado e texto sinalizam conflito de representação. Use Enter ou Espaço para abrir o detalhe.</p>
<div id="agenda-grid" class="agenda-grid table" tabindex="0" role="region" aria-label="Grade da agenda"></div>
</div>
<div id="agenda-selected" class="card" role="region" aria-labelledby="agenda-selected-title" hidden><h2 id="agenda-selected-title" tabindex="-1">Detalhe do compromisso</h2><div id="agenda-selected-body"></div><button id="agenda-close-detail" type="button">Voltar à seleção</button></div>
<details id="agenda-list" class="card"><summary>Lista acessível de compromissos no recorte</summary><p id="agenda-list-caption" class="note"></p><div id="agenda-list-body" class="table" tabindex="0" role="region" aria-label="Lista de compromissos"></div><div id="agenda-list-pages"></div></details>
<div class="grid half agenda-charts">
<div class="card"><h2>Composição do recorte</h2><label class="field">Agrupar por<select id="agenda-dimension"></select></label><p class="note">A distribuição por status inclui registros históricos na janela. As demais distribuições contam compromissos vigentes. Duração bruta e única consideram os elegíveis de cada grupo. Não some as durações únicas de grupos sobrepostos.</p><div id="agenda-composition"></div></div>
<div class="card"><h2>Tendência diária e concentração</h2><p class="note">Tempo único selecionado por dia e por hora. Áreas excluídas pelo intervalo ficam sem valor.</p><div id="agenda-trend"></div><details><summary>Totais por semana e mês</summary><p class="note">A parcela divide o tempo único do período pelo tempo único observado no recorte. Semanas e meses são leituras separadas da mesma janela.</p><div id="agenda-periods" class="table" tabindex="0" role="region" aria-label="Tempo único por semana e mês"></div></details><details><summary>Mapa horário</summary><div class="table" tabindex="0" role="region" aria-label="Mapa horário da agenda" id="agenda-heat"></div></details></div>
</div>
<details id="agenda-policy-details" class="card"><summary>Personalizar jornada e análise</summary>
<p class="note">Preferências locais deste relatório. A jornada do publicador é o padrão. Ajustes não alteram aquisição, classificação ou registros persistidos.</p>
<form id="agenda-policy">
<label><input id="agenda-tentative" type="checkbox"> Incluir compromissos provisórios na análise</label>
<label>Limiar de janela longa (minutos)<input id="agenda-long" type="number" min="1" max="1440" value="60"></label>
<label>Limites das quatro faixas de blocos livres (três minutos crescentes, separados por vírgula)<input id="agenda-buckets" type="text" maxlength="18" value="15, 30, 60" required></label>
<label><input id="agenda-custom" type="checkbox"> Substituir jornada nesta análise</label>
<div id="agenda-policy-custom">
<label>Dias úteis (0 domingo a 6 sábado, separados por vírgula)<input id="agenda-weekdays" type="text" maxlength="15"></label>
<label>Até quatro intervalos HH:mm–HH:mm (use hífen, separados por vírgula)<input id="agenda-work" type="text" maxlength="48"></label>
<label>Feriados na janela (AAAA-MM-DD, separados por vírgula)<input id="agenda-holidays" type="text" maxlength="371"></label>
</div>
<button type="submit">Aplicar preferências</button><button id="agenda-default-policy" type="button">Restaurar jornada do publicador</button>
<p id="agenda-effective" class="note" role="status"></p>
</form>
</details>
<details id="agenda-plan-details" class="card"><summary>Projeções sintéticas de recorrência</summary><p class="note">Prévia de regras declaradas. As projeções não contam como compromisso observado, captura, ocupação ou disponibilidade.</p><div id="agenda-plans"></div></details>
'@
    $form+(ConvertTo-TfiCalendarQuality $Calendar)+'<script type="application/json" id="agenda-projection">'+$json+'</script></section>'
}
