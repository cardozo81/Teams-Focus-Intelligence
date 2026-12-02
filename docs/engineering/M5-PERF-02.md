# M5-PERF-02 — Consolidação incremental segura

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
