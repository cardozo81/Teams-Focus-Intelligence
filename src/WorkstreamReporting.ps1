# Projeção aditiva de evidências existentes. Não consulta texto, banco ou fontes.
function New-TfiWorkstreamProjection($Teams,$Outlook,$Calendar) {
    $cap=12000
    $result=[ordered]@{Schema='TFI.Workstream/1.0';Zone='America/Sao_Paulo'
        Teams=[ordered]@{State='Unavailable';Reason='NotPublished';Rows=@();Groups=@();GroupState='Unavailable'}
        Outlook=[ordered]@{State='Unavailable';Reason='NotPublished';Rows=@();Topics=@();TopicState='Unavailable';TopicFingerprint=$null}
        Calendar=[ordered]@{State='Unavailable';Reason='NotPublished';Days=@();Notices=@();NoticeState='Unavailable'}}
    $metrics=@('CURRENT_CLASSIFIED_COUNT','CURRENT_DEMAND_COUNT','CURRENT_INCONCLUSIVE_COUNT')
    if ($null -ne $Teams -and $Teams.Schema -ceq 'TFI.Insights/1.0' -and $Teams.State -cin @('Available','Empty','Partial')) {
        try {
            $rows=@($Teams.Rows | Where-Object {$_.Metric -cin $metrics})
            $groups=@($Teams.Detail | Where-Object {$_.Metric -cin $metrics})
            if ($rows.Count -gt $cap) { $result.Teams.Reason='Capacity' }
            else {
                $result.Teams.Rows=@(foreach ($r in $rows) {
                    [ordered]@{Day=$r.Day;Partition=$r.Configuration;Policy=$r.Policy;Profile=$r.Profile;Catalog=$r.Catalog
                        Metric=$r.Metric;Status=$r.Status;Value=$r.Value}
                })
                $result.Teams.State=$Teams.State
                $result.Teams.Reason='None'
                if ($groups.Count -le $cap) {
                    # Mesmo identificador recebe o mesmo ordinal apenas neste snapshot; não exportar o identificador.
                    $ids=@($groups | Where-Object {$null -ne $_.Group -and $_.Group -ne ''} | ForEach-Object {$_.Group} | Sort-Object -Unique -CaseSensitive)
                    $aliases=[Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
                    for ($i=0;$i -lt $ids.Count;$i++) {$aliases.Add([string]$ids[$i],($i+1))}
                    $result.Teams.Groups=@(foreach ($r in $groups) {
                        [ordered]@{Day=$r.Day;Partition=$r.Configuration;Policy=$r.Policy;Profile=$r.Profile;Catalog=$r.Catalog
                            Metric=$r.Metric;Status=$r.Status;Value=$r.Value;Category=$r.Category;Priority=$r.Priority;Group=if ($null -eq $r.Group -or $r.Group -eq '') {0} else {$aliases[[string]$r.Group]}}
                    })
                    $result.Teams.GroupState='Available'
                } else { $result.Teams.GroupState='Capacity' }
            }
        } catch { $result.Teams=[ordered]@{State='Unavailable';Reason='ProjectionFailed';Rows=@();Groups=@();GroupState='Unavailable'} }
    }
    if ($null -ne $Outlook -and $Outlook.Schema -ceq 'TFI.Outlook.Insights/1.1' -and $null -ne $Outlook.PSObject.Properties['Action'] -and $null -ne $Outlook.Action) {
        try {
            if ($Outlook.Action.State -cin @('Available','Empty')) {
                $rows=@($Outlook.Action.Rows | Where-Object basis -CEQ 'Current')
                if ($rows.Count -gt $cap) {$result.Outlook.Reason='Capacity'}
                else {
                    $result.Outlook.Rows=@(foreach ($r in $rows) {
                        [ordered]@{Day=$r.business_day;Partition=($r.method+':'+$r.config_fingerprint);Method=$r.method
                            State=$r.action_state;Deadline=$r.deadline_state;Category=$r.category;Priority=$r.priority;Count=$r.value}
                    })
                    $result.Outlook.State=$Outlook.Action.State
                    $result.Outlook.Reason='None'
                }
            } else {$result.Outlook.Reason='ProjectionUnavailable'}
        } catch {$result.Outlook=[ordered]@{State='Unavailable';Reason='ProjectionFailed';Rows=@();Topics=@();TopicState='Unavailable';TopicFingerprint=$null}}
    }
    if ($result.Outlook.State -cin @('Available','Empty') -and $null -ne $Outlook.PSObject.Properties['Topics']) {
        try {
            $topics=$Outlook.Topics
            if ($null -ne $topics -and $topics.Schema -ceq 'TFI.Outlook.TopicEvidence/1.0' -and $topics.State -cin @('Available','Empty') -and $topics.Rows.Count -le 300) {
                $result.Outlook.Topics=@(foreach ($r in $topics.Rows) {[ordered]@{Day=$r.Day;Partition=$r.Partition;State=$r.State;Topic=$r.Topic;Count=$r.Count;Demand=$r.Demand}})
                $result.Outlook.TopicFingerprint=$topics.ProfileFingerprint
                $result.Outlook.TopicState=$topics.State
            }
        } catch {$result.Outlook.Topics=@();$result.Outlook.TopicFingerprint=$null;$result.Outlook.TopicState='Unavailable'}
    }
    if ($null -ne $Calendar -and $Calendar.Schema -ceq 'TFI.Calendar.Insights/1.0') {
        try {
            $days=@($Calendar.Days)
            if ($days.Count -gt 366) {$result.Calendar.Reason='Capacity'}
            else {
                $result.Calendar.Days=@(foreach ($r in $days) {
                    [ordered]@{Day=$r.Day;Coverage=$r.Coverage;Occupied=$r.OccupiedMinutes;Meeting=$r.MeetingOccupiedMinutes
                        Work=$r.WorkMinutes;Within=$r.WithinWorkMinutes;Free=$r.FreeMinutes;Percent=$r.OccupancyPercent}
                })
                $result.Calendar.State=if ($Calendar.Coverage -ceq 'ControlledComplete') {'Available'} else {'Partial'}
                $result.Calendar.Reason='None'
                if ($null -ne $Calendar.PSObject.Properties['NoticeEvidence'] -and $null -ne $Calendar.NoticeEvidence -and $Calendar.NoticeEvidence.State -cin @('Available','Empty')) {
                    $nr=@($Calendar.NoticeEvidence.Rows)
                    if ($nr.Count -le $cap) {
                        $result.Calendar.Notices=@(foreach ($r in $nr) {
                            [ordered]@{Surface=$r.Surface;Relation=$r.RelationState;Target=$r.TargetState;Notices=$r.Notices;Candidates=$r.Candidates}
                        })
                        $result.Calendar.NoticeState=$Calendar.NoticeEvidence.State
                    } else {$result.Calendar.NoticeState='Capacity'}
                }
            }
        } catch {$result.Calendar=[ordered]@{State='Unavailable';Reason='ProjectionFailed';Days=@();Notices=@();NoticeState='Unavailable'}}
    }
    [pscustomobject]$result
}
function ConvertTo-TfiWorkstreamSection($Teams,$Outlook,$Calendar) {
    $projection=New-TfiWorkstreamProjection $Teams $Outlook $Calendar
    $json=ConvertTo-Json -InputObject $projection -Depth 8 -Compress
    $json=$json.Replace('&','\u0026').Replace('<','\u003c').Replace('>','\u003e').Replace([string][char]0x2028,'\u2028').Replace([string][char]0x2029,'\u2029')
    if ([Text.Encoding]::UTF8.GetByteCount($json) -gt 4194304) {
        return '<details class="card quality"><summary>Atuação e coexistência multicanal</summary><p>Projeção indisponível: limite de apresentação excedido. Nenhuma amostra parcial apresentada.</p></details>'
    }
    $form=@'
<details class="card quality" id="workstream-panel"><summary>Atuação e coexistência multicanal</summary>
<p class="note">Estoque vigente de comunicação por dia de observação da revisão; agenda por dia do compromisso em São Paulo. O recorte é independente dos demais filtros do relatório. Temas Outlook são candidatos lexicais de corpus sintético verificado; não identificam a mesma tarefa. Não há associação de identidades entre canais, responsabilidade, tarefa concluída ou produtividade inferidas. Ausência de registro não comprova zero.</p>
<div class="filters">
<label>De (dd/mm/aaaa) <input id="ws-from" type="text" maxlength="10" inputmode="numeric" aria-describedby="hint_ws-from"><small id="hint_ws-from">Dia inicial inclusivo; vazio utiliza os dias materializados.</small></label>
<label>Até (dd/mm/aaaa) <input id="ws-until" type="text" maxlength="10" inputmode="numeric" aria-describedby="hint_ws-until"><small id="hint_ws-until">Dia final inclusivo; não altera a captura nem o banco.</small></label>
<label>Configuração Teams <select id="ws-teams" aria-describedby="hint_ws-teams"></select><small id="hint_ws-teams">Uma partição por vez; não somar versões incompatíveis.</small></label>
<label>Método/configuração Outlook <select id="ws-outlook" aria-describedby="hint_ws-outlook"></select><small id="hint_ws-outlook">Método legado não comprova pedido explícito.</small></label>
<label>Limiar de demanda por canal <input id="ws-demand" type="number" min="1" max="10000" step="1" value="3" aria-describedby="hint_ws-demand"><small id="hint_ws-demand">Sinal de triagem local. Compara cada canal separadamente; não emite alerta.</small></label>
<label>Limiar de ocupação da jornada (%) <input id="ws-occupancy" type="number" min="0" max="100" step="1" value="75" aria-describedby="hint_ws-occupancy"><small id="hint_ws-occupancy">Só aplicado com cobertura controlada e jornada positiva; não mede produtividade.</small></label>
<button id="ws-reset" type="button">Restaurar recorte</button></div>
<p id="ws-status" role="status">Aguardando análise local.</p>
<div id="ws-results"></div>
</details>
'@
    $form+'<script type="application/json" id="workstream-projection">'+$json+'</script>'
}
