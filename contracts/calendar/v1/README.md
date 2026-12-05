# TFI.Calendar/1.0 — contrato sintético de agenda

## Identidade e proveniência

A superfície lógica Outlook Agenda/Teams Agenda não determina por si só a origem física. Catálogo fechado em synthetic-data/calendar/corpus.v1.json. cal-shared declara shared-calendar e duas representações autorizadas dentro do corpus; cal-independent declara independent-calendar. Chave lógica de revisão: (calendar_key, occurrence, revision); série e event_key não substituem ocorrência. Uma série com duas ocorrências ocupa dois intervalos distintos. Identidades iguais entre calendários independentes não se fundem. Chave de entrega (source, delivery), observação (source, seq); cursor e geração por fonte. A confirmação atomicamente persiste entrega, revisão quando nova, observação, relação/notificação e fronteira. Hash de payload exclui superfície, entrega e data de observação; revisão de payload divergente na mesma chave gera Conflict, sem sobrescrever. Replay exige payload igual; entrega conflitante rejeita lote. Corte FromUtc de observação inclusivo; horizonte de relatório por data local não altera cursor. O catálogo é finito, não uma fonte real.

## Envelopes e política

TFI.Calendar.Corpus/1.0: Sources[{Id,Calendar,Events[]}]. Envelope DeliveryId, ObservedUtc (UTC segundos), Surface (OutlookAgenda/TeamsAgenda ou OutlookEmail/TeamsMessage), Kind Event/Notice, Event e Notice mutuamente exclusivos. Evento: Calendar, Occurrence, EventKey, Series, Revision, Kind Created/Updated/Cancelled/Deleted, StartUtc/EndUtc, OriginalZone, AllDay, Exception, PurposeText sintético, Modality, Availability, Response, Role, OrganizerScope, ParticipantScope, RequiredCount/OptionalCount (null quando desconhecido), ChangeKind. Recorrências expandidas pelo fixture, não motor de expansão RRULE. Finalidade calculada por TFI.Calendar.Classification/1.0, regras literais, categoria única ou Inconclusive; imutável por laboratório. ChangeKind declarado pelo fixture, não inferência de diff arbitrário de fonte. Persistir só campos derivados e identidade técnica mínima; não armazenar PurposeText. Não inferir pessoas distintas a partir de contagens de convidados.

Notificação: Nature Invite/Update/Cancel/Reminder/Forward/Share/Response, Role, Direction, Relations[{Calendar,Occurrence,Evidence}]. Evidence Stable/Contextual/Contradictory/Unknown. Uma candidata estável precisa de ocorrência previamente observada sem conflito, mesmo calendário; não revisitar relacionamento anterior com conhecimento futuro. Candidatos contextuais/contraditórios não são identidade, não geram ações. Notificações simuladas são feed próprio, não prova de correlação com IDs de mensagens Outlook/Teams já persistidos. Atenção Review/Informational/Inconclusive, eventos também Suppress; nenhum alerta físico ou alteração de calendário. IA desligada.

## Métricas e fronteiras

TFI.Calendar.Insights/1.0: Summary, Days, Detail, Groups, Sources, History, Dispositions, Notices, Relations, NoticeSources; method, classificação, cobertura e janela. Estoque de status cancelado/excluído histórico separado das ocorrências vigentes na janela. Revisões históricas não somadas à ocupação. Intervalos UTC, fim exclusivo; recorte São Paulo por dia e jornada. Bruto = soma das durações elegíveis recortadas; único = medida da união; conflito = medida do conjunto com >=2 eventos simultâneos (não bruto menos único em sobreposição tripla). Ocupação jornada = união dentro da jornada / duração de jornada se denominador positivo e cobertura controlada completa do recorte; fora = união diária menos dentro. Foco e recorrência são subconjuntos sobrepostos, não aditivos. Livre teórico e blocos só se cobertura conhecida. Disponibilidade Busy/OutOfOffice elegível com resposta conhecida não recusada; provisórios por opt-in; Free excluído; desconhecido/conflito não convertido em ausência. Corte não nulo torna cobertura parcial por conservadorismo. Divergência de representação vigente suspende percentuais e livre de toda janela. Nenhum indicador de presença/produtividade.

## Viabilidade ainda condicionada (CAL-01)

| Capacidade | Sintético | Outlook clássico/novo e Teams reais |
| --- | --- | --- |
| Identidade calendário compartilhado | declarada e contrastada | desconhecida, exige prova autorizada |
| Evento/série/ocorrência, exceções, status e participantes | campos controlados | cobertura e semântica desconhecidas por cliente |
| Aquisição incremental/cursor | catálogo fixo e transações | interface, cursores, delta e permissões a investigar |
| Fuso/horário | UTC, São Paulo, limites explícitos | cobertura de fuso e dia inteiro a homologar |
| Notificações e vínculo | feed simulado com evidência explícita | identidade e correlação autorizada ainda não provadas |

Não selecionar COM, Graph ou arquivo local sem gate de viabilidade/autorização. Não sondar aplicações, ler cache/credenciais, escrever ou enviar convites. REAL-02 NO-GO.

