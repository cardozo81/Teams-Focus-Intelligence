# M5-PERF-02 — Consolidação incremental segura

## Encerramento técnico do PERF-02 em 03/12/2026

A main recebeu por fast-forward o SHA executado `5f0034cc7fecae55d63bd1746c38ad50d47a0ef8`, árvore `588329910f115e550e49fb96ca4f93e40dabe528`, pai `e09a7e4598251176b646e1bc637263943368dcad`. Delta de 12 arquivos. Blobs conferidos: executor `ceb4deeff9f9f95f2074ef2c833ae7e0f7b4beb3` e oráculo `25777133a7de561a9ef798e8b7c5e208bd86df86`. SHA-256 do HTML da baseline conferido contra o manifesto.

Evidência humana em Windows 10.0.26300.0, Desktop 5.1.26100.9818 x64. Identidade de 65 arquivos, parser de 46, Consolidation 48/48, Incremental 28/28 e 62 comparações focais sem divergências. O responsável confirmou o término do estendido, com 36 comparações pareadas, 72 amostras, saída zero e workspace preservado, em aproximadamente 4h01min20s. As chamadas incrementais ordinárias medidas foram quentes, com zero envelopes reconstruídos. O inventário histórico soma 605 casos distintos em seus respectivos SHAs.

| Patamar | P95 unitário (s) | P95 lote 3 (s) | P95 lote 7 (s) | Estado final (bytes) |
|---:|---:|---:|---:|---:|
| 37 | 1,843 | 12,123 | 25,544 | 2.426.241 |
| 100 | 2,031 | 2,908 | 5,940 | 6.519.301 |
| 250 | 2,235 | 3,938 | 7,285 | 16.385.889 |
| 500 | 2,674 | 4,391 | 6,818 | 32.859.407 |

Três repetições por célula sobre o mesmo prefixo. Aos 500, mediana unitária de 407,582 s no integral e 2,211 s no incremental. Análise até atenção no corpus de 500: mediana 1.619,8828 ms, P95 3.201,0045 ms e máximo 3.616,2416 ms. O pico de aproximadamente 2,49 GiB pertence ao processo compartilhado do ensaio. No focal com 37, o P95 unitário incremental foi 1,678 s e a soma das duas fases contratuais respondeu por 90,8% do tempo externo das 53 chamadas ordinárias. As diferenças entre execuções e a amostra de três por célula limitam extrapolações.

Parecer técnico favorável à arquitetura incremental no escopo sintético. A meta preliminar de 2 s e a capacidade de uma jornada permanecem abertas. A publicação preserva a referência para revisão independente. Homologação B depende do responsável.

## Candidato para validação humana · 02/12/2026

Base de implementação `e09a7e4598251176b646e1bc637263943368dcad`. Referência técnica aprovada `083153dc969f9af30bcbf7d815dfc38cb9e18664`. Blob do oráculo `25777133a7de561a9ef798e8b7c5e208bd86df86`. O candidato local foi preparado para revisão por SHA exato. A execução, o ganho de desempenho e o aceite humano permanecem pendentes.

| Entregáveis preparados | Implementação ou evidência a produzir |
|---|---|
| PERF02-01 e 02 | Oráculo imutável e responsabilidades privadas de identidade, preparação do contexto, aplicação, atualização dos saldos e materialização |
| PERF02-03 a 07 | Contexto volátil por módulo, índices ordinais, revisões, tombstones e acumuladores reversíveis por grupo e janela |
| PERF02-08 e 09 | Posse exclusiva durante o lote, descarte em erro e recuperação integral do JSON v1 |
| PERF02-10 | Comparação com o blob aprovado para as mesmas entradas e data, com igualdade ordinal do estado, métricas, erros e contadores |
| PERF02-11 e 12 | Cronômetros monotônicos, CPU acumulada do processo em diferença, working set corrente e pico do processo |
| PERF02-13 e 14 | Corpus produzido pelos motores sintéticos, ensaios pareados progressivos e cenários de limites e recuperação |
| PERF02-15 a 17 | Executor seletivo, documentação de impacto e versionamento local para identificação do candidato |

### Etapas e leitura dos resultados

Usar Windows PowerShell Desktop 5.1 x64 sem elevação, em máquina de desenvolvimento, na raiz revisada. O executor `tests/engineering/Test-TfiPilotM5Perf02.ps1` exige `-ExpectedCommit` (40 dígitos) e uma única `-Stage`. Cada etapa confere SHA, escopo do delta, identidade física, UTF-8/BOM, parser nativo, oráculo e SHA-256 do protótipo. O SHA completo do candidato integra o relatório de entrega e o cabeçalho da execução. Novos documentos fora da lista revisada exigem análise de impacto.

| Ordem | Etapa | Critério |
|---|---|---|
| 1 | Preflight | Árvore aprovada de PERF-01, ancestralidade, origem, main, inventário e parser válidos |
| 2 | Consolidation | 48 casos históricos no candidato, incluindo integração de nove motores, lotes 7/3 e replay |
| 3 | Incremental | 28 casos novos, comparação diferencial, cache comprovadamente quente, invalidação, recuperação e integridade |
| 4 | Benchmark | Trajetórias de 37 observações com lotes 1/3/7, duas implementações, replay e reconstrução fria. Apurar o P95 das chegadas ordinárias por lote e o P95 de análise/classificação/atenção por observação |
| 5 | ExtendedBenchmark | Ensaio independente, selecionado expressamente. Patamares 37/100/250/500 ou recusa atômica por capacidade comprovada pelo oráculo, com recuperação do último prefixo |

O ensaio usa identidades produzidas pelo adaptador sintético e datas fixas. O focal acompanha novas chegadas, edições, exclusões, rajadas e reentrega do catálogo. O estendido aumenta o número de ciclos com identidades distintas. Para cada patamar V prepara um prefixo de V−7 observações e compara as próximas 1, 3 e 7 entradas, três vezes, sobre o mesmo prefixo. O campo Offset identifica o tamanho real do prefixo. As repetições são amostras temporais. A construção do corpus, a comparação dos resultados e a preparação de prefixos ficam fora do tempo pareado de consolidação.

`AMOSTRA` delimita a duração da chamada pública e as medidas de processo de cada implementação. O estado recusado tem tamanho indisponível na amostra. O candidato usa telemetria opcional nesse ensaio. `FASES` informa tempo de parede em ms por cronômetro interno. Rebuild inclui a aplicação dos envelopes históricos. Semantics inclui validação contratual e parte da identidade. Accumulators inclui Retraction. Materialization inclui OutputValidation. Os tempos aninhados não devem ser somados. Replay interno mede a decisão de reentrega, enquanto a fronteira externa Replay inclui toda a chamada. StateBytes fica nulo quando o lote falha. O estado de disponibilidade das medidas de processo consta na amostra interna.

`DISTRIBUICAO` agrupa implementação, etapa, patamar, lote e estado. Informa N, P50/P95 por posto superior, máximo, intervalo interquartil e CPU total. WorkingSetBytes mede memória residente no instante da leitura e PeakWorkingSetBytes é o pico desde o início do processo, compartilhado entre implementações. `ANALISE_ATENCAO` mede do início do ENG-05 ao retorno do ENG-07 no corpus, incluindo classificação aplicável. O processo compartilhado e os caches do SO limitam a inferência causal e a comparação com PERF-01. Apresentar o tamanho da amostra junto a cada percentil.

Devolver cabeçalho, SHA, contagens, tempos, marcador final, exit code e, nos ensaios, amostras e distribuições sanitizadas. Em falha, devolver a primeira etapa e o diagnóstico, preservar o JSON confirmado e retestar apenas o delta afetado. Zero divergências, perdas e duplicidades indevidas são requisitos funcionais. A meta de P95 de 2 s em cada fronteira é preliminar. Se excedida, registrar cenário e fases dominantes antes da decisão de desempenho. Um ensaio concluído pode ter excedido a meta.

A [arquitetura](../architecture/CONSOLIDATION.md) documenta compatibilidade, posse, limites e complexidade. Os dados abaixo registram a medição anterior e a especificação que originou o candidato.

## Decisão e evidências

Data: 02/12/2026. PERF-01 tecnicamente aprovado, não homologado operacionalmente. Referência funcional e de comparação: SHA `083153dc969f9af30bcbf7d815dfc38cb9e18664`; árvore `8dd8e9714426c0e6447c2544ac531edf124252d7`. Contracts 58/58 e Consolidation 48/48 no mesmo SHA, exit 0 e workspace preservado. 471 casos históricos de outras suítes não reexecutados. Não repetir Contracts por rotina.

| Medida | PERF-01 |
|---|---:|
| Contracts | 2.120 ms |
| Suíte Consolidation inteira | 776.884 ms |
| Integração comparável, duas passagens e replays | 693.792 ms |
| Consolidações ordinárias, 19 chamadas | 486.528 ms |
| Replay, consolidação, 2 chamadas | 66.434 ms |
| Motores combinados, 74 observações processadas em duas passagens | 127.771 ms |
| Mediana dos motores | 1.070 ms |
| P95 empírico (posto mais próximo) | 4.647 ms |
| Máximo dos motores | 4.720 ms |
| Pico da consolidação ordinária | 107.609 ms |

A consolidação ordinária equivale a 70,1% da integração; incluindo a consolidação dos replays, 79,7%. Baseline anterior aproximada: 1.017 s nos mesmos 19 intervalos ordinários, redução observada de 52,16%. O tempo antigo de 1.437,55 s é do executor seletivo inteiro e não tem fronteira idêntica ao intervalo novo de 693,792 s; não declarar comparação exata desses totais. Um ensaio por versão, sem controle de concorrência do SO, CPU, memória ou aquecimento. Não inferir causas dos picos.

| Observações acumuladas | Lote 7 anterior (s) | Lote 7 PERF-01 (s) | Lote 3 anterior (s) | Lote 3 PERF-01 (s) |
|---:|---:|---:|---:|---:|
| 3 | — | — | 9 | 12,678 |
| 6 | — | — | 16 | 18,641 |
| 7 | 17 | 7,058 | — | — |
| 9 | — | — | 21 | 23,147 |
| 12 | — | — | 27 | 9,315 |
| 14 | 32 | 10,761 | — | — |
| 15 | — | — | 35 | 10,895 |
| 18 | — | — | 40 | 13,066 |
| 21 | 44 | 14,344 | 43 | 13,799 |
| 24 | — | — | 50 | 15,832 |
| 25 | 103 | 18,330 | 51 | 16,713 |
| 28 | — | — | 58 | 19,122 |
| 31 | — | — | 114 | 73,814 |
| 32 | 68 | 22,717 | — | — |
| 34 | — | — | 134 | 53,800 |
| 37 | 77 | 107,609 | 78 | 24,887 |

## Problema arquitetural e escopo

ENG-09 0.1.0 reidrata StateJson, valida novamente envelopes e contribuições, reconstrói ledger, índices de revisão, estoque, janelas, grupos e membros, agrega cada grupo e serializa o histórico inteiro em cada chamada. O cache do ENG-Contracts reduziu custo unitário, não eliminou esse trabalho repetido. Mesmo com somente uma chegada por vez, o custo depende do histórico já admitido. O teto de 512 envelopes, 40.000 contribuições, 32 MiB e lote de 100 permanece; 37 observações não representam capacidade de jornada. Não aumentar limites ou introduzir paralelismo para disfarçar reconstrução. Não antecipar ENG-10/13, C, fonte real, persistência ou IA.

## Proposta técnica para candidato PERF-02

1. Extrair o caminho integral vigente como referência verificável (mesma saída, erro e bytes do estado v1). Manter a API pública e contratos v1 compatíveis. Separar validação e aplicação de um envelope da materialização de métricas; não criar uma segunda regra de negócio divergente.
2. Introduzir contexto incremental privado por instância de processamento, inicializado por reconstrução estrita. Não confiar em JSON externo nem usar só hash parcial, tamanho ou mtime. Cache quente somente para estado confirmado exato, catálogo/validador efetivos e escopo compatível; se não houver garantia, reconstruir integralmente. Validar todas as entradas novas. Nenhum estado mutável compartilhado com consumidores; sem persistência nova.
3. Atualizar índices de entregas/revisões, cabeças, estoque, grupos e acumuladores apenas para contribuições novas e retraídas; conservar protótipos dos grupos, revisões, contadores de métodos e estados de valores inclusive grupos vazios. Razões pela soma dos numeradores/denominadores; desconhecido/indisponível não vira zero. Ordenação e serialização determinísticas. Estado serializado integral pode continuar tendo custo O(n); medir separadamente, não prometer O(1) ponta a ponta.
4. Aplicar lote em candidato isolado ou journal reversível; erro em qualquer envelope, materialização ou limite não confirma estado, cursor ou efeitos. Replay e leitura não podem duplicar ou alterar estoque. Saída materializada sob demanda é evolução de orquestração; não quebrar a API existente. A confirmação do cursor junto ao estado compete à orquestração futura (#12).
5. Medir separadamente validação, reidratação, aplicação, materialização, serialização, replay e CPU/memória de processo; distinguir frio/quente. Instrumentar sem registrar conteúdo de mensagens. Metas preliminares para avaliação, não SLA: consolidação ordinária incremental p95 <= 2 s em cenário monocanal definido; caminho análise/atenção interno p95 <= 2 s; não usar total de motores atuais como latência real de alerta. Limite seguro, capacidade de sessão e atualização de relatório devem ser testados no M9. Se metas falharem, registrar causa e limites sem ocultar.

## Gate seletivo proposto

- Preservar Contracts 58/58 e demais evidências se dependências não mudarem. Revalidar os 48 casos do ENG-09, pois o motor inteiro é afetado, mais casos novos específicos do incremental. Não repetir Integration separadamente quando abrangida. Contagem final depende da implementação.
- Comparação diferencial entre caminho integral e incremental para mesmas entradas, timestamp e partição: resultados, NextStateJson, métricas, códigos de erro e atomicidade. Abranger lotes 1/3/7, replay integral, edição/exclusão e retração entre janelas/configurações, revisão histórica, tombstone, divergência de entrega, catálogo alterado/ausente, estado adulterado, capacidade, falha tardia e recuperação. Verificar isolamento de instâncias e mutação de resultados pelo chamador.
- Ensaios de crescimento com eventos sintéticos únicos e contribuições reais do pipeline; volumes pequenos e crescentes dentro dos limites, lotes e chegada unitária. Não multiplicar casos de teste para simular carga. Comparar mesmo processo/ambiente em frio e quente, repetir amostras focalizadas, registrar dispersão, CPU/RAM, tamanho de estado e p50/p95/máximo. Não executar 577 casos por rotina. Não reduzir invariantes para obter ganho artificial.
- Executor novo com base SHA explícita, inventário físico e integridade de src/config/contracts/synthetic-data/tests, delta permitido exato, tolerância documental delimitada a docs/design/baselines e Markdown após revisão; nunca ignorar scripts ou dependências executáveis arbitrariamente. Capturar progresso de pré-validação. Não alterar o executor do gate já aprovado.

## Encaminhamento

PERF-02 é recomendação técnica dentro da otimização M5, não implementação publicada neste registro. Preservar referência PERF-01 para comparação e preparar candidato atômico com código e testes próprios. Gate B exige aceite humano; C, M6–M9 e trilha multicanal posterior dependem de autorização. #10: HTML original íntegro, baseline já disponível em docs/design/baselines/TFI-UX-BASELINE-001; matriz de rastreabilidade M7A. #12: monitoramento contínuo, corte inicial configurável, sem releitura recorrente de histórico; especificação operacional e aceite permanecem previstos para M8/M9.
