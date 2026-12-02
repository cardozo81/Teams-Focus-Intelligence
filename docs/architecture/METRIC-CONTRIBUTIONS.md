# ENG-08 · Metrics 0.1.0 — candidato M4

TFI-F1B-008 / M4: ENG-08 Metrics 0.1.0, candidato sintético, catálogo v1 de 76 definições e 41 casos previstos no gate seletivo. Base funcional aprovada M3 `0509220b91dfdb19d2e8f567eee1b502d229d462`; 479 casos anteriores em SHAs distintos preservados, não reexecutados. Sem alterações aos contratos v1, módulos anteriores ou fixtures anteriores. Gate Windows pendente; M5 condicionado ao resultado.

## Porta e responsabilidade

Get-TfiMetricCatalog retorna catálogo fechado versionado com ID, versão, escopo, unidade, base temporal, descrição, método de agregação, população, compartilhamento pessoal e evidência sintética. Get-TfiMetricContributions recebe CanonicalEvent v1, envelope de integridade do ENG-03, análise, classificação, atenção e SnapshotJson. As três derivações são exigidas para revisão elegível e nulas para duplicata, exclusão, rejeição ou inconclusão de integridade. Ausência de derivação elegível é erro estrutural, não zero. Correlaciona linhagem, revisão, relógio, configuração, método e consistência básica; não reanalisa texto, recalcula classificação, envia alertas ou autentica os objetos da composição confiável. Resultado contém State, Contributions (MetricContribution v1), StockAction (None/Replace/Retract), DeliveryId, PreviousRevision e Error. Cada contribuição tem ID determinístico; entradas e estado anteriores não são modificados. Erro retorna coleção vazia sem ação de estoque. O consumidor deve confirmar estados e cursor conjuntamente.

## Semântica e reconciliação

| Família | População / regra |
|---|---|
| DELIVERY_COUNT | Entregas admitidas distintas, incluindo novas entregas de revisões já conhecidas |
| DUPLICATE_COUNT | Novos DeliveryIds admitidos como duplicatas de revisão; não conta reprocessamento do mesmo DeliveryId |
| DISTINCT_REVISION_COUNT | Revisões distintas admitidas, inclusive inconclusivas |
| INTEGRITY_INCONCLUSIVE_COUNT | Revisões admitidas sem aplicação conclusiva |
| CAPTURED_COUNT / RECEIVED_COUNT / SENT_COUNT / DIRECTION_UNKNOWN_COUNT | Criações lógicas aceitas, direção explicitamente observável ou desconhecida |
| DIRECT_COUNT / GROUP_COUNT / CHANNEL_COUNT / CONVERSATION_UNKNOWN_COUNT | Tipo de conversa das criações aceitas |
| CORRECTION_COUNT / EDIT_COUNT / DELETE_COUNT | Correções aplicadas, subdivididas em edição/exclusão |
| REV_* | Histórico de revisões aplicadas com classificação, sinais, prioridades, método e decisões simuladas |
| CURRENT_* | Contribuições candidatas da última revisão aplicada não excluída; não somar revisões anteriores |
| *_EXCLUSIVE_GREETING_RATE | Saudações exclusivas comprovadas / todas as classificações produzidas, inclusive inconclusivas; fração comprovada, não prevalência semântica |
| *_INCONCLUSIVE_RATE | Classificações inconclusivas / classificações produzidas |

Cada razão fornece numerador e denominador; consolidar por razão das somas, nunca média simples. Unknown/Unavailable mantêm valor nulo; zero observado representa resultado negativo do método, não ausência semântica comprovada. Sinais lexicais de despedida, agradecimento, confirmação, urgência, assunto e referência não são categorias primárias novas. Método RulesOnly em volumetria significa projeção determinística, não classificação semântica. Prioridades e categorias são saídas de método; contagem de AttentionDecision simulado não mede emissão sonora/visual, atenção humana ou produtividade. P0 não implementa critério de alerta real. Sem métricas empíricas de IA, reuniões, cobertura independente ou tempo trabalhado. A cobertura não é inferida de volume.

## Identidade, período e integração M5

Janelas diárias civis semiabertas [início,fim), convertidas em UTC pelo fuso explícito do snapshot; TimeBasis=ObservedAtUtc. Sem imputar OccurredAtUtc: sua ausência possui contador próprio. Limite civil ambíguo/inválido ou fuso não disponível retorna erro. Granularidade diária nesta versão, sem promessa de recorte intradiário. Contribuições de estoque são vinculadas ao dia de observação da revisão vigente, não à data de criação; a substituição/retração em M5 precisa remover contribuições da revisão anterior inclusive em outra janela/configuração. Histórico não é apagado pela exclusão. PreviousRevision permite verificar atualização esperada. ID de contribuição incorpora partição, versões, métrica, escopo, janela, identidade/revisão e DeliveryId somente para DeliveryHistory. Repetição com o mesmo DeliveryId retorna Replay e zero novas contribuições; não distinguir reentrega exata de reprocessamento sem identidade de observação adicional. Rejeições sem admissão no ledger não entram nas métricas idempotentes; diagnosticar separadamente no futuro sem contagem inventada. M5 deve aplicar envelope atomicamente, deduplicar IDs, validar a revisão anterior e manter tombstone; não somar indiscriminadamente CURRENT_* nem mesclar versões incompatíveis. Esta entrega não implementa consolidado ou armazenamento operacional.

## Gate

41 casos previstos: importação isolada, 76 definições, contrato/linhagem, determinismo, dias civis, desconhecidos, duplicação, edição, exclusão, integridade, ausência de corpo, composição e replay. Catálogo sintético padrão: 37 observações, 36 DeliveryIds distintos, 34 criações, uma edição, uma exclusão, uma reentrega de mesmo ID e duas interrupções. 35 classificações históricas (1 saudação, 0 demandas, 34 inconclusivas); corpus positivo complementar preservado. Valores são expectativas, não execução realizada pelo ChatGPT. O gate de M5 verificará estoque vigente e invariância de lotes/partições e correções entre janelas. Risco de desempenho: validação individual de contribuições em PS5.1; medir antes de otimizar. Rollback por revert controlado.


M4 / TFI-F1B-008 aprovado tecnicamente em 02/12/2026 no SHA `4a86d62aef8ff8bfb0ad1a475a13e894ced22007`: Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818, 64 bits; identidade/codificação 49/49, parser 36/36 (21/21 na suíte), Metrics 41/41, exit 0, workspace preservado. Duas execuções equivalentes no mesmo SHA, contabilizadas uma vez. Integração: 37 observações, 36 entregas distintas, 34 criações, uma edição, uma exclusão, duas interrupções, 35 classificações (Greeting=1; Demand=0; Inconclusive=34), replay sem novas contribuições. 479 casos anteriores preservados em SHAs distintos sem reexecução; total acumulado 520. M5 liberado pelo mandato B, ainda não implementado nesta atualização documental; homologação humana B pendente.

ENG-09 candidato implementado em M5: [consolidação e validação do envelope](CONSOLIDATION.md), sem alterações no ENG-08 ou contratos; gate Windows pendente. Estado separado por partição, reprocessamento idempotente e substituição/retração entre janelas/configurações.
