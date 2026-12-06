function ConvertTo-TfiOpCellRow($Cells) {
    '<tr><td>'+(@($Cells | ForEach-Object {
        if ($null -eq $_) {'Não aferido'} else {ConvertTo-TfiMultiHtmlText $_}
    }) -join '</td><td>')+'</td></tr>'
}

function ConvertTo-TfiOperationalSimulationSection($Simulation) {
    $labels=@{TeamsMessage='Teams Mensagens';OutlookEmail='Outlook E-mail';TeamsAgenda='Teams Agenda';OutlookAgenda='Outlook Agenda'
        Observe='Observar';Prioritize='Priorizar';Mute='Silenciar'}
    $quiet=if ($Simulation.Quiet) {'ativo'} else {'inativo'}
    $rows=@(foreach ($row in $Simulation.Channels) {
        ConvertTo-TfiOpCellRow @($labels[$row.Channel],$labels[$row.Mode],$row.Signals,$row.Eligible)
    })
    '<details id="operational-simulation"><summary>Preferências e alertas simulados</summary><p>Simulação em {0} (SP). Horário de silêncio {1}. Nenhum alerta emitido.</p><div class="table" role="region" aria-label="Simulação por canal" tabindex="0"><table><thead><tr><th>Canal</th><th>Preferência</th><th>Sinais observados</th><th>Elegíveis no cenário</th></tr></thead><tbody>{2}</tbody></table></div><p class="note">Sinais sobre o estoque processado. As superfícies da agenda podem compartilhar a mesma ocorrência. Em grupos do Teams, a preferência de não acompanhar exclui o sinal da simulação.</p></details>' -f
        (ConvertTo-TfiMultiHtmlText $Simulation.LocalTime),$quiet,($rows -join '')
}

function ConvertTo-TfiOperationalHealthSection($Health,$Plan,$Simulation=$null) {
    if ($null -eq $Health) {return ''}
    $sourceNames=@{TeamsMessage='Teams Mensagens';OutlookEmail='Outlook E-mail';'cal-shared'='Agenda compartilhada · Teams e Outlook';'cal-independent'='Agenda independente · Teams'}
    $runNames=@{Running='Em execução';CorpusCompleted='Corpus sintético concluído';RoundLimit='Limite de ciclos atingido';OperatorStop='Encerrado pelo operador';RetryExhausted='Retentativas esgotadas'}
    $stages=@{Acquisition='Aquisição';Processing='Processamento';Commit='Confirmação';Projection='Projeção';ProcessingAndCommit='Processamento e confirmação'}
    $aiNames=@{Simulated='Simulada';Disabled='Desligada';Unavailable='Indisponível'}
    $culture=[Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $b=[Text.StringBuilder]::new()
    $null=$b.Append(('<section id="operational-health" class="card quality" hidden><h2>Saúde multicanal</h2><p>{0}. Motores determinísticos sintéticos. IA {1}. Som desligado.</p><p>Configuração ativa: <code>{2}</code></p>' -f
        (ConvertTo-TfiMultiHtmlText $runNames[$Health.State]),(ConvertTo-TfiMultiHtmlText $aiNames[$Health.AiState]),(ConvertTo-TfiMultiHtmlText $Plan.Fingerprint)))
    if ($null -ne $Health.AiBudget) {
        $null=$b.Append(('<p>Orçamento de IA do laboratório: {0} de {1} unidades simuladas contabilizadas. Saldo: {2}.</p>' -f
            $Health.AiBudget.Charged,$Health.AiBudget.Limit,$Health.AiBudget.Remaining))
    }
    $null=$b.Append('<div class="table" role="region" aria-label="Saúde por fonte física" tabindex="0"><table><thead><tr><th>Fonte física e canais</th><th>Estado</th><th>Disponibilidade</th><th>Cobertura</th><th>Última aquisição nesta execução (SP)</th><th>Confirmado</th><th>Processado</th><th>Backlog</th><th>Falhas</th><th>Retentativas</th><th>Recuperações</th><th>Timeouts</th><th>Retornos descartados</th><th>Ciclos bloqueados</th></tr></thead><tbody>')
    foreach ($source in $Health.Sources) {
        $acquired=if ($null -ne $source.LastSuccessfulAcquisitionUtc) {[TimeZoneInfo]::ConvertTimeFromUtc($source.LastSuccessfulAcquisitionUtc,$zone).ToString('dd/MM/yyyy HH:mm:ss',$culture)}
        $null=$b.Append((ConvertTo-TfiOpCellRow @($sourceNames[$source.Source],(Get-TfiMultichannelLabel $source.State),(Get-TfiMultichannelLabel $source.Availability),(Get-TfiMultichannelLabel $source.Coverage),$acquired,$source.Confirmed,$source.Processed,$source.Backlog,$source.Failures,$source.Retries,$source.Recoveries,$source.Timeouts,$source.Discarded,$source.BlockedRounds)))
    }
    $null=$b.Append('</tbody></table></div><p class="note">Fronteiras persistentes em observações. Tempos e contadores de execução são da sessão corrente. A conclusão do corpus finito encerra a sessão.</p>')
    $capacity=$Health.Capacity
    $admission=if ($capacity.AdmissionBlocked) {'bloqueada'} else {'disponível'}
    $null=$b.Append(('<p>Armazenamento SQLite: {0:N2} MiB de {1:N0} MiB configurados · capacidade livre no volume: {2:N0} MiB · admissão {3}.</p>' -f ($capacity.TotalBytes/1MB),($capacity.ConfiguredBytes/1MB),($capacity.FreeVolumeBytes/1MB),$admission))
    if ($null -ne $Health.Resources -and $Health.Resources.SampledPeakWorkingSetBytes -gt 0) {
        $null=$b.Append(('<p>CPU da sessão: {0:N1} ms · pico de memória residente amostrado: {1:N2} MiB · pico de memória privada amostrado: {2:N2} MiB. Pico de trabalhadores: {3} · pico de créditos: {4}.</p>' -f $Health.Resources.CpuMs,($Health.Resources.SampledPeakWorkingSetBytes/1MB),($Health.Resources.SampledPeakPrivateBytes/1MB),$Health.PeakSlots,$Health.PeakCredits))
    }
    $null=$b.Append('<details><summary>Latências por etapa</summary><div class="table" role="region" aria-label="Latências por etapa" tabindex="0"><table><thead><tr><th>Fonte física</th><th>Etapa</th><th>Amostras</th><th>P50 (ms)</th><th>P95 (ms)</th><th>P99 (ms)</th></tr></thead><tbody>')
    foreach ($source in $Health.Sources) {
        foreach ($measurement in $source.Latency) {
            $count=if ($measurement.LimitReached) {'10.000 (limite)'} else {$measurement.Count}
            $times=@(foreach ($name in @('P50','P95','P99')) {
                $number=$measurement.$name
                if ($null -eq $number) {'Não aferido'} else {$number.ToString('N1',$culture)}
            })
            $null=$b.Append((ConvertTo-TfiOpCellRow (@($sourceNames[$source.Source],$stages[$measurement.Stage],$count)+$times)))
        }
    }
    $null=$b.Append('</tbody></table></div><p class="note">Mínimos de 2, 20 e 100 amostras para P50, P95 e P99. Até as primeiras 10.000 amostras por etapa.</p></details>')
    if ($null -ne $Simulation) {$null=$b.Append((ConvertTo-TfiOperationalSimulationSection $Simulation))}
    $null=$b.Append('</section>')
    $b.ToString()
}
