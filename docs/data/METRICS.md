# Catálogo de indicadores e consolidação

Catálogo candidato; fórmulas iniciais não homologadas. Cada definição terá ID e versão, finalidade, unidade, população, numerador, denominador, dimensões, origem, evidência, limitações, agregação e escopo de compartilhamento. Salvo revisão institucional, indicadores são pessoais; gestão futura agregada por padrão.

| ID candidato | Definição inicial | Unidade e limitação |
|---|---|---|
| CAPTURED_COUNT | Contagem de eventos lógicos aceitos na janela | Mensagens observadas; não total real |
| RECEIVED_COUNT / SENT_COUNT | Contagem por direção observável | Desconhecidos separados |
| DIRECT_COUNT / GROUP_COUNT / CHANNEL_COUNT | Contagem por origem semântica observável | Não inferir origem não suportada |
| FORMAL_MENTION_COUNT / TEXT_REFERENCE_COUNT | Contagem por sinal observado/inferido | Menção não comprova demanda |
| EXCLUSIVE_GREETING_RATE | Saudações exclusivas / elegíveis classificados | Razão; saudação com demanda excluída do numerador |
| FAREWELL_COUNT / THANKS_COUNT / SIMPLE_ACK_COUNT | Contagem por categoria primária | Não confundir etiqueta com improdutividade |
| NATURE_COUNT | Contagem por classe primária, inclusive social, institucional, demanda, técnica, estratégica, mista e inconclusiva | Classes exclusivas; tags secundárias separadas |
| DEMAND_IDENTIFIED / DEMAND_CONFIRMED | Contagem de demandas inferidas / confirmadas | Métodos separados |
| FOCUS_WINDOW_COUNT / OUT_OF_HOURS_COUNT | Eventos elegíveis no período configurado | Exposição não equivale a interrupção |
| ALERT_COUNT / ALERT_EPISODE_COUNT | Alertas emitidos / episódios distintos | Episódios exigem identidade e método próprios |
| ALERT_PRECISION | Alertas pertinentes / alertas avaliados | Amostra, referência e viés informados |
| CONFIRMED_INTERRUPTION_COUNT | Contagem de interrupções confirmadas | Não estimar perda efetiva de produtividade |
| COLLECTION_COVERAGE | Eventos capturados elegíveis / referência independente elegível | Indisponível sem referência |
| INCONCLUSIVE_RATE | Inconclusivos / eventos elegíveis | Razão, versões e população |
| DUPLICATE_COUNT | Entregas identificadas como duplicadas | Não somar a mensagens únicas |

Prever ainda relevância, pressão comunicacional, ruído potencial, colaboração, oportunidades, participação confirmada, tendências, latência, CPU, RAM, disco, custos de IA e potencial de triagem recuperada. Não criar fórmula de produtividade ou índice único antes de definição e validação. Não medir tempo recuperado como observado sem evidência.

## Consolidação

ENG-08 calcula contribuição por evento; ENG-09 agrega/reconcilia. Chave: canal + modo + escopo/instância + métrica/versão + janela + unidade + dimensões. Preservar linhagem de adaptador, versão, configuração, política e perfil. Fontes do mesmo canal só combináveis se identidade, deduplicação e compatibilidade comprovadas. Jamais combinar Teams e Outlook, real e sintético ou coberturas incomparáveis.

Recomputar razões por numeradores/denominadores compatíveis; não somar percentuais nem calcular média simples. Métricas não aditivas exigem método específico. Denominador zero/desconhecido implica razão indisponível. Separar capturado, elegível, classificado, inconclusivo e descartado.

Janelas semiabertas, UTC e calendário/fuso explícitos. Fechamento e completude são dimensões independentes. Tratar períodos abertos, fechados, revisados, parciais, indisponíveis e expurgados sem imputar zero. Contribuições idempotentes por revisão, correção de atraso/edição/exclusão quando observável, escrita atômica; se evidência expurgada, marcar limitação.

Resultados incluem horários, método, participação IA, avaliação/referência de qualidade, revisão, cobertura, completude e limitações. Contagem por método primário exclusiva (humano > IA assistida > regras; inconclusivo explícito), com tags auxiliares separadas. Confiança da IA não pondera totais automaticamente. Insights por tendências e regras documentadas, sem comprovação de produtividade.

## Implementação mínima candidata M4

[ENG-08 Metrics 0.1.0](../architecture/METRIC-CONTRIBUTIONS.md) define 76 IDs versionados, separados por entrega admitida, revisão histórica e estoque vigente. As definições anteriores são propostas, não equivalência automática com os IDs implementados. Granularidade diária por observação com fuso explícito, razões com denominador, desconhecidos nulos. Exibição futura distingue população e escopo; não criar indicadores de reuniões/correlação/alertas reais antes de extensão autorizada. Confiança por relação e alertas efetivos terão metodologia própria, sem ponderar contagens por score nominal. M4 pendente de execução Windows; consolidação M5 não implementada.

[ENG-09 Consolidation 0.1.0](../architecture/CONSOLIDATION.md) candidato M5: reconciliação por razão das somas, separação de histórico/estoque, Unknown/Unavailable nulos e cobertura não inferida. Períodos provisórios, completude não presumida. Gate Windows pendente; nenhum resultado real ou homologação B.
