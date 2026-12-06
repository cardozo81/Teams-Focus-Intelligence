# TFI.Calendar.Analysis/1.0

Projeção opcional do relatório offline da [Onda 6B](../../../docs/engineering/TFI-WAVE-06B.md). A propriedade **Analysis** de **TFI.Calendar.Insights/1.0** é construída a partir do mesmo snapshot de leitura que fornece os indicadores canônicos. **TFI.Calendar/1.0** continua o contrato de aquisição. Esta projeção tem ciclo de vida restrito ao HTML publicado.

| Bloco | Campos e limites |
| --- | --- |
| Cabeçalho | Schema, Zone (America/Sao_Paulo), IncludeTentative, Workdays e até quatro WorkIntervals ordenados. |
| Days | 1 a 31 dias civis. Day, Week (segunda-feira), Month, Weekday, 25 limites horários UTC, até quatro intervalos de trabalho UTC, Holiday, SourceComplete e RepresentationConflict. |
| Events | Até 400 ocorrências canônicas e registros de status históricos com interseção na janela. Start e End são segundos Unix inteiros. Category, Response, Organizer, Source, Eligibility, Modality, Role, ParticipantScope, Status e Availability têm valores fechados. Flags Recurring, Exception, AllDay, Active, Tentative, RepresentationConflict, TeamsSeen e OutlookSeen. Series é um ordinal efêmero dentro da publicação e fica nulo para avulsos. |
| Projection | Até 512 entradas sintéticas. Start, End, Series e Version da regra, Exception, AllDay e Category limitada a Routine, Project ou Focus. ProjectionState indica avaliação disponível ou indisponível e ProjectionUnresolved conta limites horários recusados nesta publicação. |

As superfícies indicam onde houve observação de uma ocorrência da fonte canônica. Teams e Outlook podem apontar para a mesma ocorrência e as respectivas contagens por superfície podem se sobrepor. O painel usa **Active** para reproduzir a vigência canônica. Cancelamentos e exclusões sem conflito são histórico. A evidência de representação conflitante suspende a disponibilidade com a mesma política conservadora do cálculo canônico.

Todos os intervalos de cálculo seguem início inclusivo e fim exclusivo. **Start** e **End** representam o intervalo original anonimizado. O recorte acontece antes do sweep. Os dados incluem somente campos derivados necessários à interação. Chaves persistidas, nomes, descrições, identificadores de participantes e hashes de conteúdo ficam fora da projeção. A imutabilidade no cliente vem do congelamento após validação, e a publicação conserva CSP por hashes. O estado interativo pertence à aba e não grava no banco.

Quando o teto de publicação da análise é ultrapassado, a grade dá lugar à consulta diária canônica. Se falhar somente a expansão das regras, a parte observada permanece disponível com um estado explícito para as projeções.
