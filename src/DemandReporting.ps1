function Get-TfiDemandDiagnostics($Store,$Run,$Snapshot,$Projection,$Review,$Publications,[double]$ReadMs,[double]$AnalysisMs) {
    $capacity=& (Get-Module TFI.Persistence) {
        param($s)
        $pending=Invoke-TfiSql $s.Connection 'SELECT coalesce(sum(confirmed-projected),0) FROM channel_instance' @{} Scalar
        Get-TfiCapacity $s $pending
    } $Store
    $sources=@(foreach ($source in $Run.Sources) {
        $channel=$source.Channel
        if ($channel -ceq 'Calendar') {$channel=if ($source.Instance -ceq 'cal-shared') {'SharedCalendar'} else {'IndependentCalendar'}}
        $times=@(foreach ($p in $source.Latency.PSObject.Properties) {
            $t=$p.Value
            [pscustomobject]@{Stage=$p.Name;Samples=$t.Count
                P50Ms=if ($t.Count -ge 2) {$t.P50} else {$null}
                P95Ms=if ($t.Count -ge 20) {$t.P95} else {$null}}
        })
        [pscustomobject]@{Source=$channel;State=$source.State;Acquisitions=$source.Acquisitions;Observations=$source.Observations
            Failures=$source.Failures;Timeouts=$source.Timeouts;BlockedRounds=$source.BlockedRounds;Stages=$times}
    })
    [pscustomobject]@{Schema='TFI.Demand.Operations/1.0';Rows=if ($Snapshot.Rows.Count -le 6000) {$Snapshot.Rows.Count} else {$null};
        RevisionLimit=6000;PayloadLimitBytes=4MB;Degradation=if ($Projection.State -cne 'Available') {$Projection.State} else {'None'}
        SqliteReadMs=[math]::Round($ReadMs,2);AnalysisMs=[math]::Round($AnalysisMs,2)
        PriorPublicationCount=$Publications.Count;PriorPublicationMs=if ($Publications.Count) {[math]::Round($Publications[$Publications.Count-1],2)} else {$null};
        DatabaseBytes=$capacity.DatabaseBytes;WalBytes=$capacity.WalBytes;Pending=$capacity.PendingObservations
        AdmissionBlocked=$capacity.AdmissionBlocked;PrivateBytes=$Run.Resources.SampledPeakPrivateBytes
        Sources=$sources;HumanReview=$Review;ReferenceQuality='SeparateSyntheticReference'}
}
function ConvertTo-TfiDemandSection($Projection) {
    if ($null -eq $Projection) {return ''}
    $json=ConvertTo-Json -InputObject $Projection -Depth 9 -Compress
    $json=$json.Replace('&','\u0026').Replace('<','\u003c').Replace('>','\u003e').Replace([string][char]0x2028,'\u2028').Replace([string][char]0x2029,'\u2029')
    if ([Text.Encoding]::UTF8.GetByteCount($json) -gt 4194304) {
        return '<details class="card quality"><summary>Acompanhamento de demandas</summary><p>Projeção indisponível. O limite do relatório foi excedido.</p></details>'
    }
    $form=@'
<details class="card quality" id="demand-panel">
<summary>Acompanhamento de demandas</summary>
<p class="note">Evidência de laboratório sintético. Uma entidade pode reunir mais de uma solicitação por vínculo explícito. Resposta observada, prazo transcorrido e conclusão são indicadores independentes. A comparação diária com agenda não mede produtividade.</p>
<div class="filters">
<label>De <input id="demand-from" type="date" aria-describedby="hint_demand-from"><small id="hint_demand-from">Dia de abertura ou evidência no recorte civil de São Paulo. Altera apenas a visualização.</small></label>
<label>Até <input id="demand-until" type="date" aria-describedby="hint_demand-until"><small id="hint_demand-until">Inclui o dia final. Recortes estreitos podem ocultar demandas antigas.</small></label>
<label>Canal da solicitação <select id="demand-channel" aria-describedby="hint_demand-channel"><option value="">Todos</option><option value="TeamsMessage">Teams Mensagens</option><option value="OutlookEmail">Outlook E-mail</option></select><small id="hint_demand-channel">Uma entidade vinculada pode aparecer em ambos os recortes, sem duplicar no total.</small></label>
<label>Prioridade <select id="demand-priority" aria-describedby="hint_demand-priority"><option value="">Todas</option><option>P0</option><option>P1</option><option>P2</option><option>P3</option><option>P4</option><option value="PX">Inconclusiva</option><option value="Unknown">Desconhecida</option></select><small id="hint_demand-priority">Prioridade da solicitação principal. Alterar o filtro não muda regras ou alertas.</small></label>
<label>Situação <select id="demand-phase" aria-describedby="hint_demand-phase"><option value="">Todas</option><option value="FollowUp">Acompanhamento necessário</option><option value="Response">Resposta observada</option><option value="Completion">Conclusão explícita</option><option value="Inconclusive">Inconclusiva</option></select><small id="hint_demand-phase">Filtra por evidência disponível, sem inferir execução pela ausência de resposta.</small></label>
<label>Evolução <select id="demand-period" aria-describedby="hint_demand-period"><option value="Day">Dia</option><option value="Week">Semana</option><option value="Month">Mês</option></select><small id="hint_demand-period">Agrupa aberturas por dia civil, segunda-feira ou início de mês.</small></label>
<button id="demand-reset" type="button">Restaurar recorte</button>
</div>
<p id="demand-status" role="status">Abra o painel para consultar a projeção.</p>
<div id="demand-results"></div>
<details class="card"><summary>Parâmetros do perfil analítico</summary>
<dl>
<dt id="hint_DemandProfile_Version">Versão</dt><dd>Identifica alterações do perfil. A projeção registra também o hash efetivo validado pelo PowerShell.</dd>
<dt id="hint_DemandProfile_WindowDays">Janela civil</dt><dd>Entre 1 e 366 dias desde a última evidência reportada. Uma janela menor reduz a cobertura de casos antigos.</dd>
<dt id="hint_DemandProfile_FollowUpHours">Horas para reavaliação</dt><dd>Entre 1 e 8760 horas desde a última evidência. Um valor menor inclui mais casos na triagem. Prazo transcorrido também dispara triagem local.</dd>
<dt id="hint_DemandProfile_DefaultPeriod">Período inicial</dt><dd>Dia, semana ou mês na abertura. Alterar muda somente o agrupamento visual.</dd>
<dt id="hint_DemandProfile_ShowReview">Fila de revisão</dt><dd>Exibe associações ambíguas, contraditórias e sem alvo verificado. Ocultar não resolve divergências nem altera decisões.</dd>
<dt id="hint_DemandProfile_TeamsTopics">Taxonomia Teams</dt><dd>Ativa famílias verificáveis do catálogo sintético. Remover uma família pode aumentar as abstenções. Grupo, canal e tema mantêm significados próprios.</dd>
</dl></details></details>
'@
    $form+'<script type="application/json" id="demand-projection">'+$json+'</script>'
}
