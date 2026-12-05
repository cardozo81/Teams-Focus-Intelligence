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
    $b=[Text.StringBuilder]::new()
    $s=$Calendar.Summary
    $null=$b.Append('<section id="calendar" hidden><p>Compromissos do Outlook e do Teams no período. Quando os dois canais mostram o mesmo evento do calendário compartilhado, ele conta uma vez na ocupação.</p>')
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
    $null=$b.Append('</tbody></table></div><h3>Explorar compromissos</h3><p>A categoria, a resposta e os demais filtros abaixo mudam somente a lista e sua composição. Para mudar também os totais de ocupação, selecione outro período acima. A duração de cada compromisso é medida na janela inteira.</p><div class="filters" aria-label="Filtros de compromissos">')
    foreach ($dim in @('Category','Response','Organizer','Source','Eligibility')) {
        $label=switch ($dim) {'Category' {'Categoria'} 'Response' {'Resposta'} 'Organizer' {'Organizador'} 'Source' {'Proveniência'} 'Eligibility' {'Elegibilidade'}}
        $null=$b.Append(('<label>{0} <select id="cal-{1}"><option value="">Todos</option>' -f $label,$dim.ToLowerInvariant()))
        foreach ($value in @($Calendar.Detail | ForEach-Object {$_.$dim} | Sort-Object -Unique)) {
            $null=$b.Append(('<option value="{0}">{1}</option>' -f (ConvertTo-TfiMultiHtmlText $value),(ConvertTo-TfiMultiHtmlText (Get-TfiCalLabel $value))))
        }
        $null=$b.Append('</select></label>')
    }
    $null=$b.Append('</div><p id="cal-detail-total" role="status"></p><div class="charts"><article><h3>Compromissos por categoria</h3><div id="cal-composition" class="bars"></div></article></div><div class="table" role="region" aria-label="Lista de compromissos observados" tabindex="0"><table><thead><tr><th>Início</th><th>Fim</th><th>Minutos na janela</th><th>Categoria</th><th>Disponibilidade</th><th>Resposta</th><th>Papel</th><th>Organizador</th><th>Participantes (obrig./opc.)</th><th>Composição</th><th>Modalidade</th><th>Atenção</th><th>Recorrente / exceção</th><th>Dia inteiro</th><th>Proveniência</th><th>Representações observadas</th><th>Elegibilidade</th></tr></thead><tbody id="cal-detail">')
    foreach ($e in $Calendar.Detail) {
        $null=$b.Append(('<tr data-first="{0}" data-last="{1}" data-category="{2}" data-response="{3}" data-organizer="{4}" data-source="{5}" data-eligibility="{6}" data-minutes="{7}">' -f $e.FirstDay,$e.LastDay,$e.Category,$e.Response,$e.Organizer,$e.Source,$e.Eligibility,(ConvertTo-TfiCalDataNumber $e.Minutes)))
        $participants=(Format-TfiCalNumber $e.Required)+' / '+(Format-TfiCalNumber $e.Optional)
        $cells=@($e.StartLocal,$e.EndLocal,(Format-TfiCalNumber $e.Minutes),(Get-TfiCalLabel $e.Category),(Get-TfiCalLabel $e.Availability),(Get-TfiCalLabel $e.Response),(Get-TfiCalLabel $e.Role),(Get-TfiCalLabel $e.Organizer),$participants,(Get-TfiCalLabel $e.ParticipantScope),(Get-TfiCalLabel $e.Modality),(Get-TfiCalLabel $e.Attention),($(if ($e.Recurring) {'Sim'} else {'Não'})+' / '+$(if ($e.Exception) {'Sim'} else {'Não'})),$(if ($e.AllDay) {'Sim'} else {'Não'}),(Get-TfiCalLabel $e.Source),$e.Representations,(Get-TfiCalLabel $e.Eligibility))
        $null=$b.Append('<td>'+(@($cells | ForEach-Object {ConvertTo-TfiMultiHtmlText $_}) -join '</td><td>')+'</td></tr>')
    }
    $null=$b.Append('</tbody></table></div><details id="cal-coverage-details"><summary>Qualidade e cobertura da agenda</summary>')
    $null=$b.Append($coverage.ToString())
    $null=$b.Append(('<h3>Histórico de alterações e fontes</h3><p class="note">Método {0} · configuração {1}.</p><div class="charts">' -f (ConvertTo-TfiMultiHtmlText $Calendar.Method),$Calendar.ClassificationFingerprint.Substring(0,12)))
    foreach ($block in @(@{Title='Revisões por alteração';Rows=$Calendar.History;Fields=@('Kind','Change')},@{Title='Disposições de captura';Rows=$Calendar.Dispositions;Fields=@('Disposition')},@{Title='Notificações (não são reuniões)';Rows=$Calendar.Notices;Fields=@('Nature','Direction','Role','Priority','Attention')},@{Title='Evidências de relações (candidatos, não eventos)';Rows=$Calendar.Relations;Fields=@('Evidence')},@{Title='Proveniência de notificações';Rows=$Calendar.NoticeSources;Fields=@('Surface')})) {
        $null=$b.Append(('<article><h3>{0}</h3><table>' -f (ConvertTo-TfiMultiHtmlText $block.Title)))
        foreach ($row in $block.Rows) {
            $name=@(foreach ($field in $block.Fields) {Get-TfiCalLabel ([string]$row.$field)}) -join ' · '
            $null=$b.Append(('<tr><td>{0}</td><td>{1}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $name),$row.Value))
        }
        $null=$b.Append('</table></article>')
    }
    $null=$b.Append('</div><h3>Fronteiras de captura</h3><table><thead><tr><th>Fonte sintética</th><th>Estado</th><th>Posição / corpus</th><th>Observações</th></tr></thead><tbody>')
    foreach ($source in $Calendar.Sources) {
        $name=if ($source.Source -ceq 'cal-shared') {'Compartilhada (Outlook/Teams)'} else {'Independente (Teams)'}
        $null=$b.Append(('<tr><td>{0}</td><td>{1}</td><td>{2}/{3}</td><td>{4}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $name),(ConvertTo-TfiMultiHtmlText (Get-TfiCalLabel $source.State)),$source.Position,$source.Expected,$source.Observations))
    }
    $null=$b.Append('</tbody></table><p>Notificações e relações nunca criam/alteram eventos ou ocupação. Contagens por participante não significam pessoas distintas. Eventos de agenda têm sua própria contagem.</p></details></section>')
    $b.ToString()
}
