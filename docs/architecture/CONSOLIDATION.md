# ENG-09 · Consolidation 0.1.0 — candidato M5

## Candidato PERF-03

Validar contribuições por envelope e saídas em blocos de até 128. A revisão de cada grupo e o instante de geração identificam a prova de saída dentro do contexto já validado. Apenas objetos recém-materializados são devolvidos. O estado serializado v1 conserva exclusivamente o cabeçalho e os envelopes. [Detalhes de integridade, capacidade e recuperação](../engineering/M5-PERF-03.md).

## Candidato local M5-PERF-02 · 02/12/2026

A porta pública continua a receber o estado confirmado pelo chamador, o lote e a data de geração. O parâmetro opcional `-Telemetry ([ref]$amostra)` entrega medidas de engenharia fora do resultado v1. O manifesto conserva a versão 0.1.0 e as duas exportações verificadas pela suíte vigente. O SHA identifica a implementação.

1. **Identidade.** Uma instância do módulo conserva no máximo um contexto. A leitura quente exige igualdade ordinal do JSON completo, identidade das dependências e regras equivalentes dos fusos usados. A chave inclui o catálogo de métricas efetivamente retornado, os caminhos dos módulos, SHA-256 do registro de contratos e dos dois módulos de implementação e as definições das funções efetivas do validador. A porta invoca comandos vinculados às instâncias importadas por caminho. Uma mudança de dependência durante a operação, detectada na segunda leitura, impede a confirmação. A composição pressupõe módulos de confiança e um único escritor sequencial. A verificação por conteúdo não autentica a origem de dados.
2. **Reconstrução.** Um estado externo, antigo, alternativo ou apresentado após reinício passa pela leitura integral v1. Cada envelope histórico atravessa as mesmas regras contratuais, de identidade, partição, revisão e reconciliação usadas para as chegadas. A representação numérica que se altera após ida e volta pelo JSON impede a reutilização desse contexto. O oráculo independente de engenharia é uma cópia byte a byte do ENG-09 de PERF-01, em `TFI.Consolidation.Perf01.psm1`. A instalação normal carrega apenas o módulo indicado no manifesto.
3. **Aplicação.** Os índices ordinais mantêm fingerprint por entrega, IDs de contribuição, revisões vistas, cabeças por identidade e estoque com tombstone. Cada entrada de estoque conserva a chave do grupo, o método, o estado do valor, o numerador e o denominador necessários para subtrair sua contribuição. A chave inclui janela e versões. A correção subtrai exatamente do grupo anterior e acrescenta ao novo. Contadores independentes preservam as populações observada, desconhecida e indisponível, a soma dos termos das razões e os métodos. Cada grupo tocado incrementa sua revisão uma vez por envelope. Os grupos vazios conservam o protótipo e a revisão.
4. **Confirmação.** A chamada retira o contexto quente do cache antes da primeira mutação. Trabalha com posse exclusiva até validar saídas, capacidade e dependências. Uma falha descarta o contexto em preparação. O JSON anterior continua válido para retentativa fria, inclusive quando a falha ocorreu após uma aplicação válida. O retorno ao chamador contém objetos de saída recém-criados. As estruturas privadas guardam valores escalares e fragmentos JSON imutáveis. A confirmação coordenada do cursor cabe ao futuro compositor.
5. **Materialização.** O motor ordena as chaves por comparação ordinal, cria a visão com a data solicitada e valida cada linha consolidada. Cada envelope aceito tem um fragmento JSON próprio. A montagem do estado une os fragmentos na ordem de admissão. Replay e consulta quente reutilizam a string anterior. A visão é materializada mesmo em lote vazio pela API vigente.

### Custo e capacidade

Sejam H as contribuições históricas, D as contribuições de novos envelopes e de estoques retraídos, G os grupos materializados e B os bytes do estado. O caminho PERF-01 revalidava H, reconstruía membros, percorria esses membros e serializava todo o histórico. No caminho quente, a atualização de índices e saldos custa O(D) esperado com tabelas hash e catálogo limitado. A saída custa O(G log G) para ordenar, mais a criação e validação de G linhas. A comparação de estados com conteúdo idêntico pode custar O(B), assim como unir os fragmentos após admissão. A identidade das dependências também tem custo por chamada. A reconstrução fria volta a visitar H. A memória inclui índices O(H), estoque vigente, grupos, fragmentos e JSON completo, com alocações transitórias adicionais na montagem ou recuperação.

O máximo permanece em 100 entradas por lote, 512 envelopes admitidos, 40.000 contribuições e 32 MiB de JSON emitido, contados em UTF-8. Com o máximo atual de 76 contribuições por envelope, 512 × 76 = 38.912. O limite independente de contribuições continua defensivo. O tamanho em bytes pode ser o primeiro teto efetivo. Estado cheio retorna erro atômico. Uma jornada prolongada exige desenho posterior de checkpoint, retenção e retomada com evidência de idempotência e preservação de revisões.

A identidade sintética e a configuração estão no estado e nas chaves de grupo. Os marcadores v1 de Replay contêm apenas DeliveryId, portanto a composição deve apresentá-los com o estado da fonte correta. Alternar fontes expulsa o contexto anterior e preserva seu JSON no chamador. O marco não implementa armazenamento durável ou coordenação concorrente.

As seções seguintes descrevem o candidato M5 original e sua evidência histórica. O roteiro vigente para este delta está no [gate PERF-02](../engineering/M5-PERF-02.md).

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
