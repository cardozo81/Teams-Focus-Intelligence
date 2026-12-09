function Get-TfiAiReportLabel([string]$Name,[bool]$English) {
    if ($English) { return $Name }
    $labels=@{
        'Artificial intelligence'='Inteligência artificial';'Core only'='Núcleo determinístico';'Simulated'='Simulada';'Unavailable'='Indisponível'
        'No quality evaluation for the current configuration.'='Qualidade não avaliada na configuração atual.'
        'Synthetic evidence and resource units. The deterministic engine remains authoritative.'='Os resultados e os custos são simulados. As regras do TFI continuam tomando as decisões de atenção.'
        'Current run summary'='Resumo da configuração atual';'Validated evidence'='Evidências validadas';'Abstentions'='Abstenções';'Effective configuration'='Configuração em uso';'Available today'='Saldo diário';'Available this month'='Saldo mensal'
        'Simulation units'='Unidades monetárias simuladas';'Historical operations by configuration'='Histórico operacional por configuração'
        'No eligible work has been recorded.'='Ainda não há registros de trabalho elegível.'
        'Channel and task'='Canal e finalidade';'Configuration'='Configuração';'Profile'='Perfil';'Prompt'='Prompt';'Model and effort'='Modelo e esforço'
        'First activation in São Paulo'='Primeira ativação em São Paulo'
        'State'='Estado';'Revisions'='Revisões';'Attempts'='Tentativas';'Input'='Tokens de entrada';'Output'='Tokens de saída'
        'Estimated'='Estimado';'Ledger total'='Total contabilizado';'Reported simulation'='Custo devolvido pelo simulador';'Mean ms'='Latência média (ms)';'Divergences'='Divergências'
        'Success per attempt'='Tentativas com evidência validada';'Fallback per decision'='Fallback por decisão';'Abstention per attempt'='Abstenção por tentativa'
        'Synthetic quality corpus'='Corpus sintético de qualidade';'Support'='Amostra';'Core'='Núcleo';'Assisted'='Assistido'
        'Correctness delta (cases)'='Diferença de acertos (casos)';'Regressions'='Regressões';'Rejected probes'='Sondas rejeitadas'
        'Class'='Classe';'Precision'='Precisão';'Recall'='Revocação';'Matrix'='Matriz';'Expected'='Esperado';'Predicted'='Predito'
        'Coverage'='Cobertura';'Mean cost'='Custo médio';'Quality abstention'='Abstenção na avaliação'
        'TeamsMessage'='Teams · Mensagens';'OutlookEmail'='Outlook · E-mail';'TeamsAgenda'='Teams · Agenda';'OutlookAgenda'='Outlook · Agenda'
        'MessageSemantics'='Semântica de mensagem';'CalendarSemantics'='Semântica de agenda'
        'Succeeded'='Evidência validada';'Abstained'='Abstenção';'Timeout'='Tempo limite';'TokenLimit'='Limite de unidades'
        'CredentialMissing'='Credencial fictícia ausente';'CredentialInvalid'='Credencial fictícia inválida'
        'InvalidResponse'='Resposta inválida';'Cancelled'='Cancelado';'Budget'='Saldo insuficiente';'Quota'='Cota atingida'
        'RateLimit'='Limite por minuto';'CircuitOpen'='Circuito aberto';'Interrupted'='Reserva interrompida';'Pending'='Pendente'
        'Reserved'='Reservado';'ConfigurationChanged'='Configuração alterada'
        'Demand'='Demanda';'Informational'='Informativo';'Individual'='Individual';'Coordination'='Coordenação';'Unknown'='Desconhecido'
        'Fallback excludes pending work and preserves all deterministic decisions.'='O fallback exclui itens pendentes e preserva todas as decisões determinísticas.'
        'Costs are simulated. A lost or invalid reply can retain the conservative reservation. Rates use their stated denominators.'='Os custos são simulados. Resposta perdida ou inválida pode manter a reserva conservadora. Cada taxa mostra seu denominador.'
    }
    if ($labels.ContainsKey($Name)) { return $labels[$Name] }
    $Name
}

function ConvertTo-TfiAiHtmlRow($Cells,[string]$Tag='td') {
    '<tr><'+$Tag+'>'+(@($Cells | ForEach-Object { ConvertTo-TfiMultiHtmlText $_ }) -join ("</"+$Tag+"><"+$Tag+">"))+'</'+$Tag+'></tr>'
}

function Format-TfiAiHtmlNumber($Value,[Globalization.CultureInfo]$Culture,[string]$Format='0.0') {
    if ($null -eq $Value) { return '—' }
    ([double]$Value).ToString($Format,$Culture)
}

function ConvertTo-TfiAiSection($Ai) {
    $culture=[Globalization.CultureInfo]::GetCultureInfo($Ai.PresentationLocale)
    $en=$Ai.PresentationLocale -ceq 'en-US'
    $label={param([string]$s) Get-TfiAiReportLabel $s $en}
    $td={param($c) ConvertTo-TfiAiHtmlRow $c}
    $th={param($c) ConvertTo-TfiAiHtmlRow @($c | ForEach-Object { & $label $_ }) 'th'}
    $body=[Text.StringBuilder]::new()
    $state=if ($Ai.State -ceq 'Disabled') {'Core only'} else {$Ai.State}
    $null=$body.Append(('<section id="complementary-ai" data-channel="ai" lang="{0}" hidden><p class="banner" role="status"><b>{1}</b> · {2}</p>' -f $Ai.PresentationLocale,
        (& $label $state),(& $label 'Synthetic evidence and resource units. The deterministic engine remains authoritative.')))
    if ($null -eq $Ai.PSObject.Properties['Rows']) {
        $null=$body.Append('<p>'+(& $label 'No quality evaluation for the current configuration.')+'</p>')
        if ($null -ne $Ai.PSObject.Properties['ExternalEvaluation']) {$null=$body.Append((ConvertTo-TfiAiExternalEvaluationSection $Ai.ExternalEvaluation))}
        $null=$body.Append('</section>')
        return $body.ToString()
    }
    if ($Ai.State -ceq 'Simulated') {
        $attempts=0L;$supported=0L;$abstained=0L
        foreach ($row in $Ai.Rows) {
            if ($row.configuration -cne $Ai.Configuration) { continue }
            $attempts+=$row.calls
            if ($row.state -ceq 'Succeeded') { $supported+=$row.total }
            if ($row.state -ceq 'Abstained') { $abstained+=$row.total }
        }
        $null=$body.Append('<h3>'+(& $label 'Current run summary')+'</h3><div class="cards">')
        foreach ($metric in @(@('Attempts',$attempts),@('Validated evidence',$supported),@('Abstentions',$abstained))) {
            $null=$body.Append(('<article><h3>{0}</h3><strong>{1}</strong></article>' -f (& $label $metric[0]),(Format-TfiAiHtmlNumber $metric[1] $culture 'N0')))
        }
        $null=$body.Append('</div><div class="cards">')
        foreach ($metric in @(@('Available today',$Ai.DailyAvailable),@('Available this month',$Ai.MonthlyAvailable))) {
            $null=$body.Append(('<article><h3>{0}</h3><strong>{1}</strong><small>{2}</small></article>' -f (& $label $metric[0]),
                (Format-TfiAiHtmlNumber $metric[1] $culture 'N0'),(& $label 'Simulation units')))
        }
        $null=$body.Append('</div><h3>'+(& $label 'Effective configuration')+'</h3><p><code>'+(ConvertTo-TfiMultiHtmlText $Ai.Configuration)+'</code></p>')
        $null=$body.Append('<div class="table"><table><thead>'+(& $th @('Channel and task','Profile','Model and effort','Prompt'))+'</thead><tbody>')
        foreach ($route in $Ai.Routes) {
            $null=$body.Append((& $td @(((& $label $route.Channel)+' · '+(& $label $route.Task)),
                ($route.Profile+' · '+$route.Deployment),($route.Provider+' / '+$route.Model+' '+$route.ModelVersion+' · '+$route.RequestedEffort),
                ($route.PromptId+' '+$route.PromptVersion+' · '+$route.PromptLocale+' · '+$route.PromptFingerprint))))
        }
        $null=$body.Append('</tbody></table></div>')
    }
    if ($Ai.Rows.Count -eq 0) {
        $null=$body.Append('<p>'+(& $label 'No eligible work has been recorded.')+'</p>')
    } else {
        $null=$body.Append('<h3>'+(& $label 'Historical operations by configuration')+'</h3><p>'+
            (& $label 'Costs are simulated. A lost or invalid reply can retain the conservative reservation. Rates use their stated denominators.')+' '+
            (& $label 'Fallback excludes pending work and preserves all deterministic decisions.')+'</p>')
        $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
        foreach ($configuration in $Ai.Configurations) {
            $activated=[TimeZoneInfo]::ConvertTime([datetimeoffset]::Parse($configuration.ActivatedUtc,[Globalization.CultureInfo]::InvariantCulture),$zone)
            $null=$body.Append('<details><summary>'+(& $label 'Configuration')+' <code>'+(ConvertTo-TfiMultiHtmlText $configuration.Fingerprint)+
                '</code></summary><p>'+(& $label 'First activation in São Paulo')+' '+$activated.ToString('dd/MM/yyyy HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)+'</p>')
            foreach ($route in $configuration.Routes) {
                $rows=@($Ai.Rows | Where-Object { $_.configuration -ceq $configuration.Fingerprint -and $_.channel -ceq $route.Channel })
                if ($rows.Count -eq 0) { continue }
                $null=$body.Append(('<h4>{0} · {1} · {2}</h4>' -f (& $label $route.Channel),(& $label $route.Task),
                    (ConvertTo-TfiMultiHtmlText ($route.Provider+' / '+$route.Model+' '+$route.ModelVersion+' · '+$route.Profile+' · '+$route.RequestedEffort+' · '+$route.PromptId+' '+$route.PromptVersion))))
                $calls=0L;$success=0L;$abstention=0L;$decisions=0L
                foreach ($row in $rows) {
                    $calls+=$row.calls
                    if ($row.state -ceq 'Succeeded') { $success+=$row.total }
                    if ($row.state -ceq 'Abstained') { $abstention+=$row.total }
                    if ($row.state -cnotin @('Pending','Reserved')) { $decisions+=$row.total }
                }
                $null=$body.Append('<div class="charts">')
                foreach ($metric in @(@('Success per attempt',$success,$calls),@('Fallback per decision',($decisions-$success),$decisions),@('Abstention per attempt',$abstention,$calls))) {
                    $ratio=Get-TfiAiRatio $metric[1] $metric[2]
                    $meter=if ($null -ne $ratio) {'<meter min="0" max="1" aria-label="'+(ConvertTo-TfiMultiHtmlText (& $label $metric[0]))+'" value="'+([double]$ratio).ToString('0.0000',[Globalization.CultureInfo]::InvariantCulture)+'"></meter>'} else {''}
                    $null=$body.Append(('<article><h5>{0}</h5>{1}<span>{2}/{3}</span></article>' -f (& $label $metric[0]),$meter,[long]$metric[1],[long]$metric[2]))
                }
                $null=$body.Append('</div><div class="table"><table><thead>'+(& $th @('State','Revisions','Attempts','Input','Output','Estimated','Reported simulation','Ledger total','Mean ms','Divergences'))+'</thead><tbody>')
                foreach ($row in $rows) {
                    $stateLabel=& $label $row.state
                    if ($null -ne $row.effective_effort) { $stateLabel+=' · '+$row.effective_effort }
                    $null=$body.Append((& $td @($stateLabel,$row.total,$row.calls,$row.input_tokens,$row.output_tokens,$row.estimated,
                        (Format-TfiAiHtmlNumber $row.simulated_cost $culture 'N0'),$row.charged,
                        (Format-TfiAiHtmlNumber (Get-TfiAiRatio $row.latency_total $row.latency_count) $culture),([string]$row.divergences+'/'+$row.comparable))))
                }
                $null=$body.Append('</tbody></table></div>')
            }
            $null=$body.Append('</details>')
        }
    }
    if ($Ai.Quality.Count -eq 0) {
        $null=$body.Append('<p>'+(& $label 'No quality evaluation for the current configuration.')+'</p>')
    } else {
        $null=$body.Append('<h3>'+(& $label 'Synthetic quality corpus')+'</h3>')
        foreach ($q in $Ai.Quality) {
            $null=$body.Append(('<details><summary>{0} · {1} · {2} · {3} · {4} {5}</summary><p>{6} {7} · {8} {9}</p>' -f
                (& $label $q.Channel),(ConvertTo-TfiMultiHtmlText ($q.Provider+'/'+$q.Model+' '+$q.ModelVersion)),
                (ConvertTo-TfiMultiHtmlText ($q.Profile+' · '+$q.RequestedEffort)),(& $label $q.Task),
                (ConvertTo-TfiMultiHtmlText $q.PromptId),(ConvertTo-TfiMultiHtmlText $q.PromptVersion),
                (& $label 'Support'),$q.Samples,(& $label 'Correctness delta (cases)'),$q.CorrectnessDelta))
            $null=$body.Append('<div class="table"><table><thead>'+(& $th @('Core','Assisted','Quality abstention','Regressions','Rejected probes','Mean ms','Mean cost'))+'</thead><tbody>')
            $null=$body.Append((& $td @(
                (Format-TfiAiHtmlNumber $q.Core.Coverage $culture 'P1'),(Format-TfiAiHtmlNumber $q.Assisted.Coverage $culture 'P1'),
                (Format-TfiAiHtmlNumber $q.Abstention $culture 'P1'),$q.Regressions,$q.RejectedProbes,
                (Format-TfiAiHtmlNumber $q.SimulatedMeanMs $culture),(Format-TfiAiHtmlNumber $q.SimulatedMeanCost $culture))))
            $null=$body.Append('</tbody></table></div><p>'+(& $label 'Coverage')+' · '+(& $label 'Support')+' '+$q.Samples+'</p>')
            foreach ($comparison in @(@('Core',$q.Core),@('Assisted',$q.Assisted))) {
                $null=$body.Append('<h4>'+(& $label $comparison[0])+'</h4><div class="table"><table><thead>'+
                    (& $th @('Class','Precision','Recall','F1','FP','FN'))+'</thead><tbody>')
                foreach ($m in $comparison[1].ByClass) {
                    $null=$body.Append((& $td @((& $label $m.Label),(Format-TfiAiHtmlNumber $m.Precision $culture 'P1'),
                        (Format-TfiAiHtmlNumber $m.Recall $culture 'P1'),(Format-TfiAiHtmlNumber $m.F1 $culture 'P1'),$m.FP,$m.FN)))
                }
                $null=$body.Append('</tbody></table></div><details><summary>'+(& $label 'Matrix')+'</summary><table><thead>'+
                    (& $th @('Expected','Predicted','Support'))+'</thead><tbody>')
                foreach ($cell in $comparison[1].Matrix) {
                    $null=$body.Append((& $td @((& $label $cell.Expected),(& $label $cell.Predicted),$cell.Count)))
                }
                $null=$body.Append('</tbody></table></details>')
            }
            $null=$body.Append('</details>')
        }
    }
    if ($null -ne $Ai.PSObject.Properties['ExternalEvaluation']) {$null=$body.Append((ConvertTo-TfiAiExternalEvaluationSection $Ai.ExternalEvaluation))}
    $null=$body.Append('</section>')
    $body.ToString()
}

function ConvertTo-TfiAiExternalEvaluationSection($External) {
    if ($null -eq $External) {return ''}
    $b=[Text.StringBuilder]::new()
    $null=$b.Append('<div class="card quality" id="external-ai-executions"><h3>Execuções de IA externa — avaliação em corpus sintético</h3><p class="note">Chamadas comerciais opcionais sobre sinais categóricos fictícios. Sem dados corporativos, sem enriquecimento de decisões canônicas, sem soma com a IA simulada.</p>')
    if ($External.Phase -ceq 'Unavailable') { $null=$b.Append('<p class="empty">Diagnóstico indisponível. Não interpretar como ausência de chamadas.</p></div>');return $b.ToString() }
    $fmt={param($v) if ($null -eq $v) {'—'} else {$v}}
    $null=$b.Append(('<p>Fase: <b>{0}</b> · revisão {1} · autorização de consumo nesta sessão: {2}</p><p>Configuração externa (sem segredos): <code>{3}</code><br>Bundle operacional: <code>{4}</code></p>' -f
        (ConvertTo-TfiMultiHtmlText $External.Phase),(ConvertTo-TfiMultiHtmlText $External.Revision),$(if($External.Authorized){'Sim'}else{'Não'}),(ConvertTo-TfiMultiHtmlText $External.Fingerprint),(ConvertTo-TfiMultiHtmlText $External.BundleFingerprint)))
    $rows=@($External.Rows)
    $calls=@($rows | Where-Object {$_.reserved_micro_usd -gt 0}).Count
    $network=@($rows | Where-Object {$_.network_attempted -eq 1}).Count
    $uncertain=@($rows | Where-Object {$_.state -ceq 'Reserved'}).Count
    $success=@($rows | Where-Object {$_.state -ceq 'Succeeded'}).Count
    $abstained=@($rows | Where-Object {$_.state -ceq 'Abstained'}).Count
    $null=$b.Append('<div class="cards">')
    foreach ($metric in @(@('Elegíveis',$External.Eligible),@('Selecionados (máx. 256)',$External.Selected),@('Registros',$rows.Count),@('Reservas',$calls),@('Rede tentada',$network),@('Entrega desconhecida',$uncertain),@('Evidências validadas',$success),@('Abstenções',$abstained))) {
        $null=$b.Append(('<article><h3>{0}</h3><strong>{1}</strong></article>' -f (ConvertTo-TfiMultiHtmlText $metric[0]),(ConvertTo-TfiMultiHtmlText $metric[1])))
    }
    $null=$b.Append('</div>')
    $culture=[Globalization.CultureInfo]::InvariantCulture
    $usd={param($n) ([decimal]$n/1000000).ToString('0.000000',$culture)}
    $null=$b.Append(('<p>Limite local declarado: USD {0} · reservas mantidas: USD {1} · saldo de reserva: USD {2} · limite de chamadas: {3}.</p><p class="note">Reserva informada pelo usuário, não tarifa calculada nem fatura. Cobrança efetiva desconhecida, inclusive quando a resposta se perde. Orçamento restrito a este laboratório. Não há retentativa ou fallback.</p>' -f
        (& $usd $External.BudgetMicroUsd),(& $usd $External.ReservedMicroUsd),(& $usd $External.RemainingMicroUsd),$External.MaxCalls))
    if ($External.Eligible -gt $External.Selected) {$null=$b.Append(('<p class="note">{0} trabalhos fora da seleção limitada.</p>' -f ($External.Eligible-$External.Selected)))}
    $null=$b.Append('<details open><summary>Rotas efetivas desta avaliação</summary><div class="table"><table><thead>'+ (ConvertTo-TfiAiHtmlRow @('Canal','Rotina','Provedor','Conexão','Modelo','Destino','Habilitado','Timeout ms','Limite saída','Reserva micro-USD') 'th')+'</thead><tbody>')
    foreach ($r in $External.Plan.Routes) {
        $destination=if ($null -ne $r.PSObject.Properties['Endpoint']) {$r.Endpoint} else {'Não registrado nesta revisão'}
        $null=$b.Append((ConvertTo-TfiAiHtmlRow @($r.Channel,$r.Task,$r.Provider,$r.ConnectionId,$r.Model,$destination,$r.Enabled,$r.TimeoutMs,$r.MaxOutputTokens,$r.ReservationMicroUsd)))
    }
    $null=$b.Append('</tbody></table></div></details><h4>Histórico de tentativas e decisões de admissão</h4><p class="note">Horários UTC; saída reportada não inclui necessariamente todos os tokens faturáveis. Reserva sem conclusão indica entrega e custo desconhecidos.</p>')
    $null=$b.Append('<div class="filters"><label>Provedor <select id="external-ai-provider"><option value="">Todos</option></select></label><label>Canal <select id="external-ai-channel"><option value="">Todos</option></select></label><label>Estado <select id="external-ai-state"><option value="">Todos</option></select></label><label>Conexão <select id="external-ai-connection"><option value="">Todas</option></select></label><label>Modelo <select id="external-ai-model"><option value="">Todos</option></select></label><button type="button" id="external-ai-reset">Limpar filtros</button></div><p id="external-ai-filter-count" role="status"></p>')
    $null=$b.Append('<div class="table" role="region" aria-label="Execuções de IA externa" tabindex="0"><table><thead>'+(ConvertTo-TfiAiHtmlRow @('Tentativa','Início UTC','Conclusão UTC','Canal','Rotina','Provedor','Conexão','Modelo','Estado','HTTP','Rede','Latência ms','Entrada','Saída reportada','Reserva micro-USD','Evidência') 'th')+'</thead><tbody id="external-ai-rows">')
    foreach ($r in $rows) {
        $networkLabel=if ($null -eq $r.network_attempted) {'Desconhecida'} elseif ($r.network_attempted -eq 1) {'Tentada'} else {'Não'}
        $state=if ($r.state -ceq 'Reserved') {'Reserved / DeliveryUnknown'} else {$r.state}
        $null=$b.Append((ConvertTo-TfiAiHtmlRow @($r.attempt_id,$r.started_utc,(& $fmt $r.finished_utc),$r.channel,$r.task,(& $fmt $r.provider),(& $fmt $r.connection_id),(& $fmt $r.model),$state,(& $fmt $r.http_status),$networkLabel,(& $fmt $r.latency_ms),(& $fmt $r.input_tokens),(& $fmt $r.output_tokens),$r.reserved_micro_usd,(& $fmt $r.value))))
    }
    $null=$b.Append('</tbody></table></div></div>')
    $b.ToString()
}
