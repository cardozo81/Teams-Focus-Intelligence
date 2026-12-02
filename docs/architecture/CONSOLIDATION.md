# ENG-09 · Consolidation 0.1.0 — candidato M5

TFI-F1B-009 / M5: ENG-09 Consolidation 0.1.0 implementado como candidato exclusivamente sintético; 48 asserções previstas na suíte própria, incluindo integração de nove motores, lotes 7/3 e replay. Base funcional M4 `4a86d62aef8ff8bfb0ad1a475a13e894ced22007`; 520 casos anteriores em onze suítes, SHAs distintos, preservados por delta, não reexecutados. Contratos v1, motores anteriores, configurações e fixtures inalterados. Gate Windows PS5.1 pendente. Entrega B ainda não homologada; C não autorizada.

## Porta pública e composição

- `Resolve-TfiConsolidationBatch -MetricResults <envelopes ENG-08> -StateJson <estado anterior ou nulo> -GeneratedAtUtc <UTC explícito> [-MaxEnvelopes 512]`.
- `Get-TfiConsolidatedMetrics -StateJson <estado candidato> -GeneratedAtUtc <UTC explícito>`: consulta sem admitir novos envelopes.
- Resultado: State, NextStateJson, Metrics (ConsolidatedMetric v1), AcceptedCount, ReplayCount, RejectedCount, CurrentMessageCount, LogicalIdentityCount, DistinctRevisionCount e Error (ContractError v1 ou nulo). Os contadores de entrada não são métricas da fonte. Entrada vazia sem estado não cria linhas fictícias.
- Em erro não retorna candidato parcial, métricas ou contagem vigente: o compositor conserva todos os estados e o cursor anteriores. Confirmação conjunta é responsabilidade do compositor; não há transação durável nesta fase.
- Dependências unidirecionais para TFI.Metrics (catálogo) e TFI.Contracts; carregamento somente na chamada. Não reinterpreta mensagens, não invoca IA, não acessa clientes nem persiste dados.

## Estado, identidade e reconciliação

O estado JSON contém versão do estado, catálogo e envelopes admitidos sanitizados. Reconstrói índices locais a cada chamada. Identidade de partição única por canal, modo, instância, adaptador, versão e superfície; uma fonte diferente requer estado separado. Validação do contrato, conjunto exato de IDs por ação, versão, unidade, base temporal, consistência de valores, método, hash determinístico de ContributionId conforme ENG-08, identidade lógica, revisão anterior e contadores de entrega/revisão. O hash não autentica a origem ou o snapshot; pressupõe composição interna confiável com os demais motores. Envelope Available reentregue com mesma identidade e conteúdo serializado (ordem superior normalizada) não altera estado. Envelope Replay exige DeliveryId já admitido; Rejected não é contribuição. Não inferir observações independentes a partir de DeliveryId. Estado incoerente ou capacidade excedida é rejeitado integralmente.

Replace inicial acrescenta estoque; Replace de revisão remove todas as contribuições CURRENT_* anteriores, inclusive em janela/configuração diferente. Retract remove o estoque e conserva marca de exclusão e histórico. Duplicatas e revisões inconclusivas não alteram estoque. Reprocessamento não reaplica contribuição; revisões contraditórias ou sem base de substituição são rejeitadas. A reconstrução preserva os envelopes históricos (inclusive os antigos candidatos de estoque, jamais somados como atuais). O resultado de estoque considera somente as revisões aplicadas vigentes.

## Semântica analítica

| Aspecto | Regra |
|---|---|
| Chave | Partição de origem + política + configuração + perfil + janela UTC + fuso + base temporal + ID/versão da métrica + unidade |
| Histórico | Contribuições DeliveryHistory e RevisionHistory admitidas, preservadas |
| Estoque | Apenas membros ativos Current; grupos anteriormente observados que ficaram vazios conservam linha de contagem zero com RetractedPopulation |
| Contagens | Soma de numeradores binários; nenhum denominador para Count |
| Razões | Soma de numeradores dividida pela soma dos denominadores; denominador vazio resulta NotApplicable e valores nulos, EmptyDenominator |
| Incerteza | Unknown/Unavailable não imputados; agregado integral nulo quando qualquer contribuição aplicável não está observada, Partial quando há mistura com observados |
| Cobertura | Unknown, sem taxa nem referência: volume e interrupção sintética não provam universo capturado |
| Período | Provisional sempre nesta versão; não há evidência independente de fechamento nem protocolo de reabertura |
| Completude | Unknown sem fonte independente; Partial/Unavailable quando sustentado pelos estados de valor; não declarar Complete |
| Método | Breakdown exclusivo da classificação por população REV_/CURRENT_; não pondera números; não é segmentação adicional do valor por método. Volumetria histórica sem classificação usa breakdown zero com limitação explícita |
| Revisão | Contador por grupo, incrementado uma vez por envelope que modifica seus membros, inclusive retração; replay não incrementa |
| IA | Disabled, NotEvaluated, sem referência; EvidenceType=Synthetic, SharingScope=Personal |

Janelas civis diárias semiabertas [início,fim), base ObservedAtUtc, limites UTC canônicos a sete casas e fuso explícito do ENG-08. Revalida limites civis usando TimeZoneInfo; rejeita limites ambíguos/inválidos. Não fixa offset -03. Data de geração é explícita e separada do período; igualdade byte a byte da visão exige o mesmo GeneratedAtUtc. Sem apresentação HTML neste marco. A futura interface exibirá dd/MM/yyyy HH:mm:ss no fuso de negócio America/Sao_Paulo (Windows E. South America Standard Time). Não transformar a fração de saudações comprovadas em prevalência semântica.

## Limites e riscos residuais

- Limites candidatos: 100 envelopes por chamada, até 512 envelopes admitidos (reduzível no teste), 40.000 contribuições, 32 MiB de estado serializado. Não há expurgo automático, persistência nem recuperação pós-reinício.
- Reconstrução e validação integral do estado têm custo crescente; o gate deverá verificar viabilidade na máquina de desenvolvimento. Não extrapolar desempenho para fontes reais. Não foi executado parser ou benchmark PowerShell neste ambiente remoto.
- O envelope ENG-08 não fornece horário de ocorrência/observação original ou identidade da observação, nem natureza da revisão inconclusiva, fechamento, evidência independente de cobertura, versão de classificação separada por contribuição ou prova criptográfica da configuração. Esta versão é restrita ao catálogo e classificação v1 de M4, sem inventar esses dados. Para extensões será necessária análise de contrato.
- Não implementa fontes reais, IA operacional, reuniões, inteligência de grupos, áudio, dashboard, persistência ou C. A referência 34/35 classificações inconclusivas (97,14%) continua risco central de utilidade, não falha aritmética nem medida de acurácia.

## Gate seletivo M5

Executar na raiz de desenvolvimento revisada, Windows PowerShell 5.1 não elevado:

```powershell
powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\engineering\Test-TfiPilotM5.ps1 -ExpectedCommit <SHA completo do candidato>
```

48 asserções previstas, incluindo contrato, ausência de conteúdo, estado vazio, idempotência, conflito, limites, falha atômica, histórico, exclusão, migração entre janelas/configurações, razões, desconhecidos, corpus complementar versionado e integração dos nove motores em lotes 7 e 3. Expectativas independentes: 37 observações, 36 entregas distintas, 34 identidades, 36 revisões, 34 criações, duas correções (uma edição/uma exclusão), 35 classificações históricas (1/0/34), 33 mensagens vigentes e duas interrupções. Uma reentrega observada de mesmo DeliveryId, DUPLICATE_COUNT=0 no catálogo padrão. Replay integral com 37 decisões Duplicate e zero novos envelopes admitidos, estoque e consolidados invariantes. Corpus complementar: 13 casos de atenção existentes, separados do catálogo padrão; não constitui validação empírica de acurácia. O gate mantém inventário, bytes, parser, ancestralidade, delta e workspace, preservando as 520 evidências anteriores sem reexecução. Critérios esperados, não resultados executados. Rollback por revert controlado do commit candidato, sem reset destrutivo ou force-push; revisão da entrega B somente após resultado do gate.
