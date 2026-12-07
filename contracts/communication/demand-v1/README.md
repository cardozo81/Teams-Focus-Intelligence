# TFI.Demand.Profile/1.0 e TFI.Demand.Projection/1.0

Projeções efêmeras de leitura de laboratório sintético schema 6. A entrada do monitor recebe o perfil de forma explícita e o valida nativamente. O perfil 1.0 contém `Version`, `WindowDays` (1–366), `FollowUpHours` (1–8760), `DefaultPeriod` (Day, Week, Month), `ShowReview` e `TeamsTopics` (vocabulário fechado). A operação calcula SHA-256 do perfil normalizado. Os bundles 1.0/1.1 não incluem esses campos.

A identidade de revisão usa canal/superfície, instância ou calendário, item, revisão e hash. A linha de comunicação separa solicitação identificada, potencial, inconclusiva e sem sinal de demanda. A entidade nasce na primeira revisão com sinal e preserva revisões de cada solicitação vinculada. A representação pública usa ordinal por snapshot. Os IDs de fonte, corpo, assunto, participante, conversa e fingerprints de revisão ficam fora do HTML.

| Relação | Evidência e disposição |
|---|---|
| `SameWork` | Referência explícita confirmada entre duas solicitações. A âncora precisa ser direta. Cadeias, ciclos, alternativas e contradições exigem revisão. |
| `Association` | Evidência de relação que não muda identidade. Representações de uma ocorrência compartilham identidade de calendário/ocorrência, com superfícies observadas separadas. |
| `Completion` | Declaração sintética explícita, posterior ou simultânea à solicitação, em revisão ainda vigente. Disputa de conclusão impede atribuição. Resposta é evidência independente. |
| `Recurrence` | Referência explícita ligando solicitações distintas. O indicador não funde trabalhos. |
| Resposta Outlook | Vínculo persistido com revisão pai observada e intervalo positivo. A revisão vigente da resposta entra na projeção. |

Estados de associação `Proven`, `Candidate`, `Multiple`, `Contradictory` e `NoEvidence` têm confiança nominal, sem probabilidade calibrada. O HTML publica projeção, trilha de revisão redigida e estados. Relação sem origem observada fica fora dos denominadores. Múltiplas superfícies e comunicações não somam tempo. Cobertura e fronteiras são próprias por origem.

Tempo UTC para comparações. Dia civil, granularidade semanal iniciada na segunda e apresentações usam America/Sao_Paulo. Teams usa instante da observação da revisão, Outlook o instante de ocorrência disponível no histórico, agenda a observação da representação. Prazo civil tem fim exclusivo ao próximo dia/minuto. A janela do perfil usa o dia da última evidência. O filtro do relatório afeta a apresentação. O painel de coexistência compara a última evidência por dia com a ocupação única já calculada pela agenda, mantendo a cobertura parcial e a ausência de dados.

O relógio e a cobertura fazem parte do snapshot. Sem persistência adicional, migração, escore de produtividade, provedor de IA ou fonte real.
