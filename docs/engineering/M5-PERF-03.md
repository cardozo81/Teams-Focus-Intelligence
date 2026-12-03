# M5-PERF-03 · candidato de engenharia e parecer para B

## Encerramento técnico · 03/12/2026

Referência executada: commit `924a2248bd385ef2f225ea4f87ab91bd0e67622f`, árvore `9ac601c195ea9dcf27a48a086a87a618a9446e47`. Evidência humana em Windows 10.0.26300.0, Windows PowerShell Desktop 5.1.26100.9818 x64. Identidade e codificação de 68 arquivos, parser nativo de 49. Contracts 58/58, Consolidation 48/48, Incremental 28/28, Perf03 17/17, total 151/151. Etapas com exit 0, workspace preservado e equivalência focal ao oráculo confirmada. [Registro da execução e autorização](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/11#issuecomment-7378862908).

| Medida | Resultado |
|---|---:|
| Integração comparável PERF-01 / PERF-02 / PERF-03 | 693,792 s / 148,227 s / 124,016 s |
| P95 consolidação em lotes de três (20 amostras) | 2,217 s |
| P95 consolidação unitária próxima ao limite (31 amostras) | 3,193 s |
| P95 análise, classificação e atenção combinadas (corpus de 90 / 550) | 0,835 s / 10,379 s |
| Inicialização fria / recuperação | 491,069 s / 289,523 s |
| Pico residente do processo medido, informado no mandato | aprox. 1,11 GiB |

O prefixo de 511 observações confirmou 497 envelopes, com 33.554.197 bytes dos 33.554.432 disponíveis. A próxima entrada foi recusada com `TFI_CON_CAPACITY`, com 235 bytes de folga e recuperação íntegra do último prefixo. A medida combinada inclui três motores e exige perfilamento separado para atribuir causa.

PERF-03 aprovado funcionalmente com ressalvas operacionais. Homologação B pendente e entrega C sem autorização. Última referência técnica validada indicada acima. As seções seguintes registram o diagnóstico e o protocolo definidos antes da execução.

## Decisão e referências

PERF-02 publicado e execução técnica registrada no [encerramento](M5-PERF-02.md). O SHA `5f0034cc7fecae55d63bd1746c38ad50d47a0ef8` conserva a implementação medida. O commit documental `88b80d40978efbc8972a5f080f64fef8c7b93f56` é a base do PERF-03. O oráculo ENG-09 PERF-01 permanece no blob `25777133a7de561a9ef798e8b7c5e208bd86df86`.

O parecer é favorável à consolidação incremental no escopo sintético demonstrado no PERF-02. A homologação B permanece pendente. O PERF-03 está implementado e revisado estaticamente. Ganho, integridade funcional e capacidade efetiva do candidato aguardam o gate humano.

## Onde o tempo foi gasto

No diferencial focal do PERF-02, validar contribuições e linhas consolidadas consumiu em conjunto 90,8% da soma do tempo das 53 chamadas incrementais ordinárias. Na implementação escalar, cada linha relê o registro de contratos, localiza o esquema e percorre suas propriedades. O cache anterior evitava desserializar o catálogo inalterado. Origem, janela e configuração repetem os mesmos valores em várias contribuições do mesmo envelope. Nas saídas, toda linha era materializada e validada a cada chamada, inclusive em consultas e replays.

A nova opção de `Test-TfiContract`, `-MetricRows`, aceita de 1 a 128 elementos de MetricContribution ou ConsolidatedMetric. Escolhe o contrato uma vez no catálogo privado e confere o conteúdo integral do registro no início e no fim. O plano desaparece ao retornar. Para registros de propriedades de dados com a forma fechada esperada, a validação de um mesmo texto, no mesmo campo e no mesmo lote, pode ser reaproveitada por igualdade ordinal. Cada outro valor passa pelo nó de esquema correspondente. Objetos e arrays aninhados recebem validação. As invariantes entre campos são verificadas em cada linha. Formas alternativas e erros estruturais passam pelo percurso escalar para preservar os diagnósticos da primeira linha inválida. O consumidor fornece somente dados e o nome do contrato. Não há entrada para fornecer aprovações, planos ou esquemas substitutos.

No ENG-09, cada envelope novo é validado em lote antes das verificações de identidade e revisão. Cada grupo guarda a revisão e o instante de geração da sua última saída validada. A reutilização exige contexto quente íntegro, identidade das dependências e igualdade dos dois valores. A mudança de instante revalida as linhas mesmo com saldo idêntico. As saídas são sempre materializadas em objetos novos. A porta pública continua a fornecer a visão completa e a ordenação estável. Uma falha posterior à preparação de um grupo descarta o contexto inteiro. A telemetria separada conta linhas revalidadas e reutilizadas.

O PERF-03 concentra a mudança executável nos módulos Contracts e Consolidation. Os chamadores atuais de `-Value`, inclusive o oráculo, conservam a assinatura posicional, os retornos e o corpo da validação escalar. O caminho em lote tem seleção explícita. O manifesto mantém as duas exportações. Estado v1, contratos JSON, fixtures, catalogação de métricas e demais motores mantêm identidade Git. O SHA do candidato distingue a implementação.

O P95 análise/classificação/atenção passou de 0,366 s no focal de 37 para 3,201 s no corpus de 500. A inspeção do ENG-07 mostra leitura do StateJson e validação de cada AttentionDecision histórica antes de processar a próxima chegada. O caminho também valida o evento, o snapshot e a decisão corrente. Isso oferece uma hipótese para o crescimento. A medição combinada não permite atribuir a diferença inteira ao ENG-07. O PERF-03 mede novamente a fronteira combinada na produção do corpus. Uma alteração do estado do ENG-07 requer perfilamento específico, equivalência de decisões e um gate próprio.

## Capacidade e composição do estado

O v1 contém StateVersion, CatalogVersion e o array Envelopes. Somente entregas admitidas entram no arquivo lógico; os marcadores de replay e rejeição não ampliam o histórico. Cada envelope registra DeliveryId, StockAction, PreviousRevision e até 76 contribuições. As antigas linhas CURRENT permanecem no histórico de reconstrução depois de uma substituição. O estoque lógico usa apenas a revisão vigente.

| Estrutura | Representação atual | Consequência |
|---|---|---|
| Histórico analítico | Valores, numeradores, denominadores, método e status em cada contribuição serializada | Reconstrução independente, custo crescente por revisão admitida |
| Identidade e proveniência | ContributionId, identidade/revisão do evento, versões, origem e janela repetidas nas linhas | Permitem verificação e segregação. Há redundância entre linhas do mesmo envelope |
| Ledger e fingerprints | DeliveryId aparece no envelope. O mapa ordinal e seu SHA-256 ficam no contexto privado | Retirar envelopes do v1 elimina material necessário para provar reentregas depois da recuperação |
| Revisões e tombstones | Ações e ligação com a revisão anterior no histórico. Cabeças, índices e tombstones derivados em memória | Uma exclusão deve continuar impedindo ressurreição pelo replay de uma revisão anterior |
| Estoque e acumuladores | Índices, saldos por grupo, revisões das métricas e estoque retrátil em memória | Não há uma segunda cópia dessas tabelas dentro do JSON v1 |
| Representação em memória | Fragmentos JSON, índices, protótipos, estruturas temporárias e string completa | O tamanho serializado não mede RAM. O pico compartilhado de cerca de 2,49 GiB do diferencial inclui corpus, oráculo e runtime |

Como referência de estrutura, a contribuição de exemplo versionada em `contracts/v1/examples/synthetic-contracts.json` ocupa 714 bytes de JSON UTF-8 compacto. Chaves mais valores somam 162 bytes de origem, 154 de janela, 152 de versões, 71 de identidade e 149 de métrica. Delimitadores completam 26 bytes. A fixture tem IDs curtos e serve para ilustrar a composição. O ensaio emite `COMPOSICAO` com a atribuição efetiva do último estado confirmado, por família, incluindo envelope e resíduo estrutural.

No PERF-02, o crescimento observado entre 250 e 500 foi de 16.473.518 bytes, em média 65.894 bytes por observação adicional nesse trecho. Aos 500 restavam 695.025 bytes dos 33.554.432 disponíveis. Replay, edição, exclusão e distribuição de classificações mudam a inclinação. A razão entre a folga e essa média equivale a aproximadamente dez observações daquele mix. O número exato de observações admissíveis acima de 500 e a duração de uma jornada não foram demonstrados. Há ainda os limites de 512 envelopes, 40.000 contribuições e 100 entradas por chamada. O cenário Capacity busca a primeira recusa natural do trecho selecionado e exige recuperar o último estado confirmado e reproduzir a recusa na retentativa.

### Proposta para jornada prolongada sujeita a autorização

1. Definir um formato versionado com dicionários imutáveis de origem, janela e configuração. Manter histórico de revisões e contribuições referenciando esses dicionários. Provar migração v1 e reconstrução diferencial de métricas, revisões e erros antes de adotar compactação.
2. Separar journal ordenado por instância e checkpoint próprio verificado. Gravar geração, cursor confirmado, hash/versões das dependências, identidade, fronteira de sequência e checksum do estado na mesma transação. Recuperar um checkpoint íntegro e aplicar a cauda com deduplicação. Uma gravação incompleta deve deixar a geração anterior recuperável.
3. Conservar chaves de entrega e fingerprints, revisões vistas, cabeças, tombstones e os valores da revisão ativa necessários para retração, inclusive entre janelas/configurações. Documentar quais períodos permanecem provisórios. Compactar histórico analítico somente quando a equivalência de replay e da correção tardia puder ser demonstrada.
4. Vincular retenção ao horizonte de reentrega garantido pela fonte e à política institucional. Sem uma fronteira confiável, um TTL isolado pode reintroduzir duplicatas. Ao atingir o teto, manter o cursor confirmado, comunicar capacidade e aplicar contrapressão na futura orquestração. Descarte e persistência dependem de autorização específica.
5. Medir em jornada sintética autorizada chegadas distribuídas, ociosidade, rajadas, interrupção, reinício entre escrita e confirmação e revisões antigas. Seguir com uma fonte sequencial. Separar atenção crítica e consolidação futura exige confirmação coordenada dos efeitos por fonte. UX, filtros, UTC interno e apresentação em São Paulo seguem o roadmap vigente.

## Gate seletivo do candidato

Executar em máquina de desenvolvimento, Desktop 5.1 x64 sem elevação. `Test-TfiPilotM5Perf03.ps1` recebe SHA completo e uma etapa, valida origem/main/ancestralidade/árvore, escopo do delta, bytes, encoding e parser. O marcador final e exit zero da etapa devem ser enviados junto com o cabeçalho. Usar os comandos da entrega, que conferem o blob físico do executor antes de chamá-lo.

| Etapa | Casos e finalidade |
|---|---|
| Contracts | 58 casos da porta pública cujo vinculador de parâmetros mudou, inclusive catálogo e falha fechada |
| Consolidation | 48 casos no consumidor alterado, já com integração dos nove motores |
| Incremental | 28 casos do caminho quente, atomicidade, reconstrução e invalidação real do catálogo |
| Perf03 | 17 casos novos de lote versus escalar, erros, tipos, saídas, mutação e recuperação por capacidade |
| Operational | Uma combinação de History, BatchSize, Samples e Scenario por execução. Default 30 observações prévias, lote 1, 20 chamadas quentes. O filtro é por volume acumulado e chegadas sucessivas |

Os 471 casos das demais suítes continuam evidências históricas. O gate seleciona 134 casos anteriores diretamente afetados e 17 novos. Os 605 históricos não são executados em conjunto. Os executores e os resultados dos marcos anteriores são preservados. Em falha do parser, alteração adicional de dependência ou divergência do oráculo, revisar a seleção. A regressão final M9 continua prevista.

O ensaio operacional produz o corpus sintético real dos motores em um processo filho, que termina antes da medição do ENG-09. O transporte em memória usa UTF-8 e Base64 entre os processos de engenharia. A leitura inicial valida integralmente o prefixo. As chegadas quentes avançam a partir do último estado e variam o instante de geração. Cada chamada informa CPU do processo, working set corrente, pico de processo, bytes, fases monotônicas, cache e reconstruções. O processo medido inclui o runtime e as entradas do harness; a atribuição ao motor isolado ainda tem essa limitação. Preparação, recuperação e oráculo ficam fora dos quantis ordinários. O P95 usa posto superior. As 20 a 100 amostras são chamadas sucessivas sobre um corpus determinístico, sem inferência de SLA.

Hot mede somente a trajetória e a leitura fria inicial. Recovery acrescenta reimportação do módulo, igualdade do estado e da visão. Equivalence executa uma comparação com PERF-01 na última chegada depois de coletar as medidas. Capacity mede até a recusa e exige recuperação. Um cenário de capacidade que não alcance o limite encerra com evidência parcial e saída de falha. Exemplos: história 30 com Equivalence, história 480 e 20 chegadas unitárias para o trecho até 500, história 500 e até 40 chegadas com Capacity; lotes 3/7 e outros patamares selecionáveis. O custo de preparar centenas de observações continua relevante. Nenhum cenário dispara o diferencial de quatro horas.

## Parecer semântico e de homologação

Em 35 classificações históricas do corpus padrão, 34 foram inconclusivas. Isso caracteriza a cobertura das regras sobre esse corpus. Medir acurácia exige rótulos de referência independentes. O corpus complementar de 13 expectativas já exercita casos específicos e tem finalidade de regressão.

Antes do aceite de utilidade, montar uma amostra sintética separada da usada para criar regras. Estratificar solicitações, saudações, menções formais e textuais, ambiguidades, indisponibilidade e conversas diretas/de grupo. Fixar versões e submeter os casos a rotulação humana cega com adjudicação de divergências. Relatar por classe suporte, cobertura de decisões, abstenção, matriz de confusão entre decisões avaliáveis e falsos alertas/supressões. Preservar os denominadores e critérios de desconhecido. Mudanças de dicionários pedem versão própria, conjunto de avaliação reservado e aceite do responsável.

Recomenda-se revisão independente do delta e das evidências seletivas antes da decisão sobre B. O responsável decide a adequação do desempenho unitário e das limitações de capacidade e semântica. M6 e os demais marcos de C permanecem condicionados à homologação B e à autorização C. Rollback por revert do commit PERF-03 em main preserva o marco técnico publicado e o registro histórico do PERF-02.
