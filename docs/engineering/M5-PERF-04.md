# M5-PERF-04 · perfil de atenção e candidato incremental

A base técnica validada é `924a2248bd385ef2f225ea4f87ab91bd0e67622f`, árvore `9ac601c195ea9dcf27a48a086a87a618a9446e47`. O arquivo `TFI.Attention.Perf03.psm1` reproduz o blob `8ea18c2d9c4ae38ff77fc0283e4e85b20131adca` do ENG-07 nessa base. O gate compara essa identidade contra a base e confere bytes físicos, ancestralidade, origem, branch, caminho, codificação e parser. [Autorização e evidências anteriores](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/11#issuecomment-7378862908).

## Matriz de impacto e seleção

| Arquivo | Componente e função | Comportamento, dependências diretas e transitivas | Casos novos e existentes selecionados | Evidência anterior preservada |
|---|---|---|---|---|
| `src/modules/TFI.Attention/TFI.Attention.Perf03.psm1` | ENG-07, oráculo isolado | Mesma implementação da base. Importação por caminho explícito e Contracts v1 com catálogo físico | Identidade do blob, parser e perfil emparelhado | Suíte histórica do oráculo no SHA PERF-03 |
| `tests/engineering/Perf04.Fixtures.ps1`, `Measure-TfiM5Perf04Profile.ps1` | Diagnóstico sintético | Produção por Configuration, Normalization, Integrity, MessageAnalysis e Classification. Usa ENG-07 do PERF-03, ENG-08 e ENG-09 para medir consumidores. Fixtures de contratos, perfil de atenção, políticas e dicionários fixados pela árvore | Controles pareados sem escrita, atenção vazia e com prefixo, parse e serialização, validação isolada e custo de atualizar somente o instante de geração | 151 casos PERF-03, capacidade, campanhas de desempenho anteriores e resultados de cada motor |
| `tests/engineering/Test-TfiPilotM5Perf04.ps1` | Infraestrutura do gate | Executa filhos em Desktop 5.1 de 64 bits e confere escopo, identidade, caminho físico, codificação e parser | Preflight e etapa Profile | Executores anteriores e o gate de regressão M9 |
| `src/modules/TFI.Attention/TFI.Attention.psm1` | ENG-07, histórico e decisões | Cache de cabeças e alertas, reconstrução, serialização v1 e telemetria opcional. Entradas de Configuration, Normalization, Integrity, MessageAnalysis e Classification, validadas em Contracts v1. Consumidores ENG-08/09 e composição sintética | 43 casos de Attention e 23 diferenciais: estado, mutação da saída, replay, revisão tardia e com lacuna, deleção, configuração, partição, invalidação do catálogo, capacidade focal, falha e reimportação | Suítes de produtores, Contracts, demais casos de Consolidation, Incremental e Perf03 |
| `tests/unit/Test-TfiAttentionIncremental.ps1` | Oráculo e casos focais | Exercita a mesma entrada com os dois motores. Simula dependência mutável no módulo de contratos em memória e restaura a função. Nenhuma alteração ao catálogo físico | 23 comparações e asserções com o oráculo | Fixtures e asserções anteriores |
| `tests/engineering/Measure-TfiM5Perf04.ps1` | Integração e benchmark | Igualdade por chegada, estado e partição. Medições antes/depois, ENG-08/09 em trajetória curta, confirmação e replay | 11 casos existentes do seletor Consolidation Integration, mais trajetórias operacionais a partir de 0/100/250/500 decisões | Casos unitários ENG-08 independentes e capacidade ENG-09 do PERF-03 |

Os casos preservados mantêm o SHA de origem. A seleção abrange o ENG-07 e a integração dependente. O perfil emparelha a mesma entrada de revisão sem baseline, que retorna inconclusiva sem serializar estado novo. A diferença com e sem prefixo inclui leitura do JSON fornecido em memória, desserialização, validações históricas e criação de cabeças. O parser, serializador e contrato isolados fornecem escalas de referência. Os custos desses ensaios não são parcelas aditivas. O ENG-09 compara duas consultas quentes do mesmo estado com instante fixo e alterado.

## Diagnóstico confirmado antes da implementação

O perfil em Desktop 5.1 x64 foi executado no checkout de engenharia `0046fae9f1e7cf4e2b093a3b2bbc67c7f758a6f7`. A árvore `3eba0734ad5ccb2b19852b2a22ed01a78c30f1bb` foi conferida com o commit publicado [de instrumentação](https://github.com/cardozo81/Teams-Focus-Intelligence/commit/a7384b804afdafc9fa98cba74ad986e65d62db5b). Cinco amostras, com as duas ordens de execução, usam a mesma revisão inconclusiva sem serialização de saída.

| Controle | P50 (ms) | P95 (ms) |
|---|---:|---:|
| ENG-07, histórico vazio | 42,425 | 74,703 |
| ENG-07, prefixo de 100 | 756,086 | 852,435 |
| Diferença por par | 709,193 | 810,010 |
| Parser isolado do prefixo | 4,433 | 18,057 |
| Serializador isolado do prefixo | 3,104 | 13,743 |
| Validação isolada de um AttentionDecision | 5,763 | 23,510 |
| ENG-05 MessageAnalysis | 62,139 | 74,937 |
| ENG-06 Classification | 55,746 | 58,008 |
| ENG-09, validação de saída com horário repetido | 0 | 0 |
| ENG-09, validação de saída somente com horário alterado | 780,856 | 920,496 |

O controle confirma custo de reprocessamento do histórico de atenção mesmo sem escrever uma resposta nova. No candidato, a reconstrução de 100 registros atribuiu 654,597 ms à validação histórica, 10,789 ms à desserialização e 35,348 ms à manutenção dos índices naquele ensaio frio. O custo ordinário combina ainda validação das entradas, snapshot, política e decisão corrente.

Alterar somente `GeneratedAtUtc` fez o ENG-09 revalidar 76 linhas do mesmo estado, todas reutilizadas com data fixa. O perfil demonstra custo residual de consulta. Uma chegada unitária pode mudar revisões e partições de grupos, o que exige medir a parcela reaproveitável no caminho real. A reutilização segura por invariantes também precisa provar a cobertura do campo temporal e de qualquer restrição transversal do contrato efetivo. Alteração do ENG-09 postergada até evidência focal desse benefício e uma forma pequena de preservar o validador integral. Os limites do PERF-03 seguem como referência de capacidade.

## Implementação e integridade

Um contexto privado por instância carregada mantém o último estado aceito do chamador, cabeças de revisão e um índice ordinal de alertas por identidade ou episódio, versões e prioridade. Estado igual significa o texto integral comparado ordinalmente. A prova também exige mesma partição, snapshot exato, instância do validador e conteúdo efetivo do catálogo e funções de validação. O snapshot e as entradas correntes passam pela validação vigente a cada chegada. O limite de revisões é conferido inclusive no caminho quente.

No caminho frio, cada registro é validado, associado à origem e verificado contra a sequência e os tombstones. Um estado externo validado em consulta ou replay pode aquecer os índices. A próxima atualização ainda normaliza a série antes de habilitar anexação. Para estado v1 emitido pelo motor, a nova decisão é serializada como fragmento e anexada ao prefixo conhecido. O retorno preserva o contrato v1, a ordenação e a igualdade de bytes com o oráculo. A cópia integral da string permanece proporcional ao tamanho do estado. O cache é descartável e a saída contém objetos destacados do índice.

O caminho preserva o último estado confirmado no chamador. Falhas de validação interrompem a chamada antes da publicação. Um erro durante a atualização de índices perde a aceleração e permite reconstrução a partir do estado anterior. O catálogo e o código efetivo do validador são conferidos antes da reutilização e na conclusão bem-sucedida. A validação de um estado externo preserva o modelo v1 de confiança na composição e verifica forma, linhagem e semântica. Autenticidade histórica e resistência a alterações concorrentes da instalação dependem da infraestrutura autorizada de execução e persistência. Alternância entre históricos válidos pode forçar reconstrução por causa do único contexto residente. Revisões e alertas históricos permanecem no estado conforme a política v1.

## Evidência funcional seletiva

Windows 10.0.26300.0, Windows PowerShell Desktop 5.1.26100.9818 x64, sem elevação, em checkout de desenvolvimento dedicado. Execução com `Test-TfiPilotM5Perf04.ps1 -ExpectedCommit <SHA> -ExpectedTree <árvore> -Stage <etapa>`. Identidade e codificação de 70 arquivos e parser 53 no perfil. Identidade e codificação de 72 arquivos e parser 55 nas provas funcionais e operacionais. Etapas concluídas com exit 0 e checkout preservado.

| Etapa | Resultado |
|---|---|
| Attention | 43/43, com 37 duplicatas no replay integral |
| Differential | 23/23, com igualdade ordinal de estado, decisão e erro, e reconstrução nos casos esperados |
| Integration | 11/11, com equivalência dos lotes 7/3 e 37 reentregas no replay sem novas contribuições |
| PERF-03 histórico | 151/151 na base. Seletor desta atividade reexecutou 11 casos de integração. Outros 140 casos, capacidade e oráculo ENG-09 preservados como evidência anterior |

Os testes funcionais foram executados sobre `23e624f4d37405b073e450c71da4e55e9ee34ed5`, árvore `fb8af421ed852ad7568056bc3c6f1d5dbf96edab`, idêntica à do [candidato de implementação](https://github.com/cardozo81/Teams-Focus-Intelligence/commit/e16d12a87ca40fbceaafc7b16256f8844101e94d). O delta seguinte até a árvore do benchmark alterou apenas o executor operacional novo e adicionou as transições medidas. Estados, motor, contratos, fixtures e executores funcionais permaneceram idênticos. A publicação documental altera somente Markdown. A regressão M9 permanece no roadmap.

## Benchmark operacional

Execução em `b9e39935cb0e63832d52d4e3f32c543832b2ef3d`, árvore `af27b3a6349ab38758a6b99de89cab5bbf470d7c` conferida com o [candidato de medição](https://github.com/cardozo81/Teams-Focus-Intelligence/commit/2730d698c082a877df9ee9ebedf4432139a18dee). Foram 81 chegadas ordinárias com comparação byte a byte ao oráculo, quatro partidas frias e quatro transições focais. Os patamares de 100, 250 e 500 usam registros válidos derivados da mesma decisão determinística, com identidades únicas, para variar só o histórico de atenção. O ledger ENG-03 do trecho de chegadas contém somente as chegadas novas. A série curta integra contribuições reais dos motores e consolidação. Preparação da fixture, normalização e os ensaios frios ficam fora dos quantis ordinários. P95 usa posto superior. O caminho crítico é a soma das medidas de integridade, análise, classificação e atenção por entrada já normalizada. Na rajada de três, o P95 da soma sequencial das três chegadas foi 674,403 ms.

| Decisões prévias | Lote | Chegadas | ENG-07 oráculo P50 / P95 / máx. (ms) | ENG-07 candidato P50 / P95 / máx. (ms) | Caminho crítico candidato P50 / P95 / máx. (ms) |
|---:|---:|---:|---:|---:|---:|
| 0 | 1 | 20 | 125,847 / 172,029 / 228,372 | 56,040 / 83,413 / 104,582 | 203,068 / 246,161 / 295,957 |
| 100 | 3 | 21 | 777,132 / 911,462 / 914,818 | 57,466 / 78,514 / 87,512 | 206,358 / 229,187 / 232,908 |
| 250 | 1 | 20 | 1714,051 / 1957,108 / 2143,580 | 57,050 / 82,524 / 88,853 | 204,105 / 223,241 / 228,100 |
| 500 | 1 | 20 | 3121,906 / 3368,764 / 3491,345 | 61,601 / 86,325 / 97,154 | 212,408 / 255,432 / 258,397 |

| Decisões prévias | Frio oráculo / candidato (ms) | Bytes de atenção no fim | Provas históricas reaproveitadas na última chegada | CPU candidato P95 (ms) | Maior residente amostrado / pico do processo (MiB) |
|---:|---:|---:|---:|---:|---:|
| 0 | 84,130 / 195,156 | 11.440 | 20 | 125,000 | 170,930 / 199,148 |
| 100 | 738,451 / 849,575 | 66.673 | 121 | 109,375 | 151,520 / 198,930 |
| 250 | 1742,462 / 1928,499 | 148.190 | 270 | 93,750 | 145,617 / 199,184 |
| 500 | 3324,519 / 3457,993 | 284.940 | 520 | 109,375 | 150,367 / 198,953 |

A memória é do processo filho inteiro, que também executou o oráculo, a composição e o coletor de medidas. Aos 500 registros, o frio do candidato revalidou os 500 históricos, com 3.140,393 ms na validação histórica, 31,972 ms na desserialização e 130,587 ms nos índices. No quente, o P95 da serialização foi 3,208 ms. As 81 chegadas usaram sete validações contratuais correntes cada, com zero reconstruções históricas. No controle focal o replay ficou em 50,904 ms, a edição em 54,540 ms e a exclusão em 46,347 ms, todos sem reconstrução. Trocar configuração forçou a reconstrução de 23 registros, em 223,165 ms. A suíte diferencial verificou também o reaproveitamento da decisão anterior para suprimir novo alerta.

O P95 do caminho crítico ficou abaixo de 1 s nas quatro trajetórias sintéticas. Na consolidação unitária curta (19 chamadas quentes), P50 de 1.175,649 ms e P95/máximo de 1.414,114 ms. O replay no término da trajetória e o replay integral da integração mantiveram a contagem confirmada sem novas contribuições. A integração de 37 observações em lotes 7/3 marcou 127,633 s. O registro do PERF-03 foi 124,016 s. Parte desta execução coincidiu com a suíte Attention em outro processo, e os valores de integração são evidência funcional e observacional. O pareamento do ENG-07 fornece a comparação de desempenho controlada.

O P95 anterior de 3,193 s da consolidação unitária próxima ao teto é a referência para esse patamar. Os limites de 33.554.432 bytes do ENG-09 e de 10.000 revisões/16 Mi caracteres do ENG-07 continuam vigentes. A recuperação fria do ENG-07 tem custo crescente, e o aumento do JSON v1 mantém custo de cópia no caminho quente. A capacidade de uma jornada inteira, desempenho perto do teto do ENG-09, acurácia empírica e aprovação operacional ampla permanecem pendentes.

## Critérios e continuidade

- Para a revisão técnica do candidato, conferir ancestralidade, árvore, blobs, parser e as etapas seletivas. Exigir equivalência de estado, decisões e erros ao oráculo, zero contribuições reaplicadas e zero alertas simulados indevidamente repetidos nos cenários exercitados.
- Para aceite operacional da meta de atenção, reproduzir P95 de até 1 s no caminho crítico com chegadas ordinárias. Para a meta de consolidação, distinguir o trecho curto do trecho próximo ao limite e exigir P95 de até 2 s no patamar que o produto decidir aceitar. Registrar frio, retomada, memória e tamanho do estado por cenário.
- A revisão independente e a decisão de B permanecem com o responsável. A próxima atividade recomendada é avaliar a adequação dos limites de consolidação à jornada e, sob mandato próprio, submeter a persistência à prova descrita na [ADR-089](../architecture/ADR-089-PERSISTENCIA-LOCAL.md). C permanece sem autorização.
- Rollback do executável por revert, em ordem inversa, do [executor de transições](https://github.com/cardozo81/Teams-Focus-Intelligence/commit/2730d698c082a877df9ee9ebedf4432139a18dee) e do [candidato incremental](https://github.com/cardozo81/Teams-Focus-Intelligence/commit/e16d12a87ca40fbceaafc7b16256f8844101e94d). Se for necessário retirar também o diagnóstico, reverter a instrumentação em seguida. Preservar os registros de validação humana do PERF-03 e a trilha de evidências.

## Reprodução seletiva

Em máquina de desenvolvimento, Desktop 5.1 x64 sem elevação, execute a etapa pendente na raiz limpa com o SHA e a árvore completos fornecidos na entrega. Confira o blob físico do executor antes de invocá-lo. Etapas disponíveis: `Preflight`, `Profile`, `Attention`, `Differential`, `Integration` e `Operational`. Para o benchmark, fixe `-History 0 -BatchSize 1 -Samples 20`, `-History 100 -BatchSize 3 -Samples 7`, `-History 250 -BatchSize 1 -Samples 20` ou `-History 500 -BatchSize 1 -Samples 20`, uma combinação por invocação. Registre cabeçalho, marcador final, exit e workspace, sem coletar dados de clientes.

## Confirmação humana no SHA publicado e revisão independente · 03/12/2026

Confirmação adicional fornecida pelo responsável em 03/12/2026: etapa `Differential` no SHA publicado `f649393b0f6f9d145fd6a39b499bb8f59543c567`, árvore remota `af370229797b18a3a068bfa6f5490850a9664c92`. Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64; identidade/codificação de 77 arquivos, parser nativo de 55. `PERF04_DIFERENCIAL_OK 23`, 23/23, suíte 14.131 ms, etapa completa 34.249 ms, exit 0, workspace preservado. Esta confirmação repete a mesma suíte, não eleva o total seletivo de 77/77. Sem nova execução solicitada.

Revisão estática independente do ChatGPT: comparação remota com PERF-03 confirmou seis commits à frente, zero atrás e 16 caminhos alterados (nove documentais, sete de código/ensaios). Oráculo ENG-07 com blob idêntico à base `8ea18c2d9c4ae38ff77fc0283e4e85b20131adca`; contratos, configurações, demais motores e baseline UX sem delta. Árvores remotas dos candidatos funcional e de medição correspondem às reportadas. Revisados módulo ENG-07, patch incremental, suíte diferencial e fronteira de validação de contratos: cache exige identidade ordinal do estado/snapshot/partição, módulo e conteúdo efetivo do catálogo; caminho frio valida histórico; índices privados guardam escalares, preservam tombstone e política/identidade/episódio; P1 não é suprimido por P2; publicação de índice ocorre após validação/serialização e desvinculação do cache. Sem falha material identificada nessa revisão do caminho sequencial sintético. Parecer favorável ao encerramento técnico focal de PERF-04, não à operação contínua. Limites: sem execução pelo ChatGPT, sem prova de concorrência, sem auditoria exaustiva de todas as variantes de entradas/ambiente; recuperação durável e autenticidade do histórico fora do alcance do cache.

Próxima atividade recomendada dentro de B: avaliação semântica focalizada, independente do corpus de ajuste, por perfil padrão e perfil sintético complementar. Fixar expectativas e versão antes da execução, medir categorias, P1/P2, falsos positivos/negativos, abstenção, precisão/recall com denominadores e indisponibilidade explícitos; incluir demanda explícita/implícita, saudação exclusiva/mista, mensagens sociais/informativas, pergunta, urgência, menção/alias, foco, direção desconhecida, ambiguidade e pares negativos. Não alterar motores nem contratos para obter taxa favorável. Preservar corpus original. Gate B depende de decisão humana de utilidade e limitações; C não autorizada. Não abrir PERF-05 sem falha material: P95 quente ENG-07 com 500 decisões 86,325 ms; ENG-09 perto do teto 3,193 s e capacidade de 497 envelopes no cenário medido continuam ressalvas. Recomenda-se prova de persistência local separadamente autorizada após B e antes de M6/consumidores analíticos, com ADR-089 como hipótese, não adoção. A eventual mudança de roadmap e migração operacional dependem de autorização; persistência demonstrada antes de M8.
