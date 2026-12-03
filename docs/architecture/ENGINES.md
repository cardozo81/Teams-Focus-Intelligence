# Catálogo de motores e serviços

## Decisão vigente — C1 (03/12/2026)

ENG-01–09 homologados no escopo sintético com ressalvas; PERSIST-02 homologado no SHA `de00b8e05acd380f387a5fb2c60b4c35b5a5fe75`. ENG-10 e ENG-13 autorizados para implementação sintética pela porta de consultas e baseline obrigatória, com M7A intermediário. [Mandato C1](../engineering/TFI-PILOT-001-C1.md). ENG-11/12 e operação contínua fora deste lote; IA desabilitada por padrão.

Responsabilidades lógicas; ENG-01 mínimo implementado em TFI.Collection, validação local 35/35 aprovada, homologado para avanço; ENG-04/Policy mínimo implementado em TFI.Configuration, validação local 52/52 aprovada, homologado para avanço; ENG-02 mínimo implementado em TFI.Normalization, validação local 51/51 aprovada, homologado para avanço; ENG-03 mínimo implementado em TFI.Integrity, validação local 62/62 aprovada e homologação para avanço concedida. TFI.Source.Synthetic é adaptador de entrada separado. IDs estáveis ENG-01 a ENG-13. Todos recebem entradas explícitas, retornam objetos estruturados, expõem limitações e admitem substitutos sintéticos. Dependências comuns permitidas: contratos, políticas aplicáveis e portas injetadas, nunca adaptadores concretos.

| ID / responsabilidade | Entrada → saída | Limite e teste futuro |
|---|---|---|
| ENG-01 Collection | Fonte e capacidade → eventos e estado | Só leitura autorizada; indisponibilidade, cursor e retomada |
| ENG-02 Normalization | Evento + perfil → evento canônico | Sem escrita; datas, campos desconhecidos e perfil fictício |
| ENG-03 Integrity | Evento + estado → decisão de integridade | Estado mínimo por porta; duplicatas, revisões, fora de ordem |
| ENG-04 Configuration | Configurações + escopo/vigência → snapshot | Própria por porta; precedência, limites, conflitos |
| ENG-05 MessageAnalysis | Evento canônico + decisão de integridade + snapshot → evidências | Sintético 0.1.0, sem texto persistido; [método e limites](MESSAGE-ANALYSIS.md), 62/62 aprovados localmente, homologado para avanço |
| ENG-06 Classification | Evidências + contexto canônico + snapshot → categorias | Candidato sintético 0.1.0, [método e limites](CLASSIFICATION.md); gate M2 aprovado (51/51); homologação B pendente; IA futura |
| ENG-07 Attention | Classificação + integridade + contexto + política → decisão | Candidato 0.1.0; [método](ATTENTION.md), gate M3 aprovado 43/43; sem alertas reais |
| ENG-08 Metrics | Evento/classificação + catálogo → contribuições | Não consulta origem; unidade, numerador, denominador |
| ENG-09 Consolidation | Contribuições + janela + qualidade → agregados | Estado próprio por porta; partição, idempotência e revisão |
| ENG-10 Insights | Indicadores → interpretação e evidências | Sem conteúdo bruto ou ranking; tendências e limitações |
| ENG-11 AI | Solicitação autorizada/minimizada → evidência e estado | Provedor por porta; quota, timeout, resposta inválida, desligamento |
| ENG-12 AIQuality | Predição + referência → avaliação | Referência independente; sem texto real persistido; comparação por tarefa |
| ENG-13 Reporting | Indicadores/insights autorizados → modelo/relatório interativo | Só saída própria; não recalcula domínio; renderização, filtros, cobertura e acessibilidade; TFI-RF-018 |

## Serviços transversais

Contracts: validação estrutural e compatibilidade. Policy: autorização, minimização e bloqueio seguro. Environment: capacidade e saúde sem coleta. Persistence: gravação atômica e recuperação. Lifecycle: retenção e expurgo delimitado. Audit: eventos sanitizados. Orchestration: composição, limites, falhas e coordenação. Adaptadores de saída: alerta, persistência concreta, apresentação e, futuramente, provedores autorizados.

## Parametrização

Restrições e capacidades são eliminatórias; política obrigatória não pode ser sobrescrita. Dentro dos limites: preferências específicas do canal, gerais, padrões de canal e produto. Política não obrigatória deve explicitar possibilidade de sobrescrita. Snapshot efetivo imutável por evento, com versões, vigência e origem; validar tipos, pesos, referências, regex com timeout, intervalos e compatibilidade. Alterações atômicas, auditáveis e prospectivas; sem código arbitrário ou autoalteração de regras pela IA.

## Classificação

Separar direção, origem, relevância, urgência, envolvimento, responsabilidade, necessidade de atuação, prioridade P0–P4/PX, método, evidência e confiança heurística. Menção não comprova demanda; mensagem direta não comprova urgência. Categorias primárias mutuamente exclusivas para volumetria, secundárias coexistentes. Saudação exclusiva exige mensagem inteira compatível; saudação com demanda é mista/demanda. Prever despedida, agradecimento, confirmação, comunicação social, institucional, técnica, estratégica, solicitação, demanda, decisão, redundância potencial e inconclusivos. Não inferir informações sensíveis ou improdutividade.

## Testes de isolamento

Importação sem efeitos, exports explícitos, erros estruturados pt-BR, dependências acíclicas, relógio/contexto injetados, entradas inválidas, versões e reexecução. Testes sintéticos sem rede nem clientes Microsoft. Agrupar responsabilidades físicas apenas com decisão documentada, sem perda de isolamento.

Ver [contratos candidatos](../data/DATA-MODEL.md) e [plano de testes](../engineering/TEST-PLAN.md).

Dicionários e aliases ajustáveis, regras compostas e precedência: requisito TFI-RF-016 e issue #2; configuração básica antes da classificação, sem categorias canônicas arbitrárias. [ENG-01 mínimo](COLLECTION.md).

[ENG-04/Policy mínimo](CONFIGURATION.md): resolução de camadas e snapshot em memória, sem matching/classificação. A configuração efetiva precede normalização; proteger identidade, vigência e versões na futura integração.

[ENG-02 mínimo](NORMALIZATION.md): snapshot e relógio explícitos, lote canônico integral, sem semântica ou persistência. A futura orquestração deve vincular a coleta ao mesmo snapshot por lote.

[ENG-03 mínimo](INTEGRITY.md): decisão v1 por entrega e ledger sintético explícito, sem texto; não aplicar contribuições nesta etapa. Orquestração deve coordenar estado, cursor e efeitos posteriores.

Orchestration/ENG-13: ponto de entrada fino e simples, atalhos próprios para acesso a configurações e relatórios, sem acoplar interface aos motores; TFI-RF-017 / issue #3.

ENG-13: ver [diretrizes de apresentação analítica](REPORTING.md) e issue #5. Requisito futuro, sem implementação antecipada.

ENG-08 Metrics 0.1.0: candidato sintético M4, [porta e catálogo](METRIC-CONTRIBUTIONS.md); 41 casos previstos, gate Windows pendente. ENG-09 não implementado.

## Responsabilidade transversal de IA

[Catálogo de tarefas e prompts](AI-TASKS-AND-PROMPTS.md) vincula consumidores ao ENG-11 por porta e ENG-12 por avaliação; nenhuma chamada direta a provedor. Extração de fatos, integridade, horários, cálculos, atenção final, áudio e renderização não dependem de IA. Qualificação de grupos/correlações exige especificação futura, não implementação B.

ENG-09 Consolidation 0.1.0: candidato sintético M5, [porta e estado limitado](CONSOLIDATION.md). Consome envelopes ENG-08 e catálogo, produz ConsolidatedMetric v1; gate Windows pendente, sem dependência de IA ou persistência operacional.
