# TFI-WAVE-03A — matriz de gate seletivo e critérios de aprovação

05/12/2026. Especificação prévia de testes, não execução. [Contrato](TFI-WAVE-03A-CONTRATO.md). Fixar resultados esperados e corpus sintético versionado antes de escrever runtime; não ajustar expectativas para acomodar implementação. Os IDs abaixo são requisitos de prova, não contagem de casos aprovados.

| ID | Cenário | Invariante / resultado esperado |
|---|---|---|
| MC01-01 | Modo legado e uma fonte pelo novo supervisor | Mesmas decisões, revisões e contribuições por recorte; default não muda |
| MC01-02 | Cadastro inválido, fonte desabilitada, duplicação/caixa de InstanceId | Recusa antes de abrir/alterar estado conflitante; nenhuma aquisição para fonte desabilitada |
| MC01-03 | Duas instâncias com IDs literais iguais | Dois eventos lógicos e duas entregas independentes, sem colisão |
| MC01-04 | Editar, repetir e excluir somente A | B permanece idêntica; histórico e estoque de A reconciliados |
| MC01-05 | Cursor, FromUtc, configuração e perfil distintos | Aplicação e linhagem independentes; troca de perfil prospectiva |
| MC01-06 | Reinício e identidade alterada no cadastro | Retoma cursor correto; rejeita identidade conflitante |
| MC01-07 | Baseline A/B isoladas versus sequencial intercalado | Igualdade de domínio por partição, não apenas igualdade de totais |
| MC02-01 | Duas aquisições simultaneamente em progresso | Evidência real de sobreposição temporal; máximo de slots respeitado |
| MC02-02 | Fonte lenta e fonte rápida | Rápida progride enquanto lenta pendente, sem starvation; evidência com barreiras controladas, não apenas sleeps |
| MC02-03 | Fonte indisponível/erro recuperável | B progride; A conserva cursor, cobertura explícita, retentativa limitada |
| MC02-04 | Lote obsoleto, token/generation/cursor/identidade incorretos | Rejeição antes da escrita; sem perda silenciosa; aquisição retomável |
| MC02-05 | Saturação de fila local e orçamento global | Crédito reservado respeitado; backpressure; nenhuma escrita concorrente ou descarte |
| MC02-06 | Falha BeforeCommit e AfterCommit | Atomicidade e retomada da fronteira; nenhuma duplicação |
| MC02-07 | Falha BeforeCommit e AfterCommit de projeção | Estado crítico preservado, dreno idempotente; B não é alterada |
| MC02-08 | Timeout e retorno tardio | Quarentena, token invalidado, slot ainda contabilizado; lote tardio não aplicado |
| MC02-09 | Parada cooperativa e reinício | Sem novas admissões, fila durável preservada, lease liberado somente após escritor terminar |
| MC02-10 | Limite de disco compartilhado | Bloqueio global explicitamente reportado, não mascarado como falha da fonte nem como garantia de isolamento físico |
| MC02-11 | Repetições da execução paralela | Equivalência canônica por origem em cada repetição; nenhuma conexão SQLite no worker |
| MC03-01 | Relatório Todas/individual, métodos 1.2 e 1.3 | Origem antes de método; nenhuma soma incompatível; filtros, histórico/estoque, grupos sem cruzamento |
| MC03-02 | Fonte parcial, indisponível, vazia, desconhecida | Estados distintos; as-of/fronteira por origem; sem zeros fictícios |
| MC03-03 | Snapshots de tempos distintos e token obsoleto | Não apresentar visão global como atômica; reiniciar leitura de partição invalidada ou informar indisponibilidade |
| MC03-04 | Segurança e minimização | Raiz privada, ACL, lease, CSP e HTML sem conteúdo, segredo ou identificador de entrega; sem rede/IA/áudio real |
| MC03-05 | Benchmark controlado sequencial versus concorrente | Mesma população/configuração/ordem por fonte, resultados equivalentes e métricas completas |
| MC03-06 | Smoke operacional e inspeção visual | Ponto de entrada único, navegação offline, origem/cobertura, relatório anterior preservado quando publicação falha |

## Protocolo de medição e decisão

Três perfis fixados antes de executar: duas fontes balanceadas, uma fonte lenta com atraso sintético controlado, rajada com falha/retomada. Medir cenário igual no modo sequencial e concorrente, no mesmo hardware, perfil, corpus, armazenamento e política. Separar aquecimento de amostras medidas; repetir pelo menos três rodadas medidas por perfil, alternar ordem de modos e registrar quantidade de amostras, relógio, duração, throughput, P50/P95/máximo por etapa, CPU processual, pico de memória privada/working set, filas e reservas máximas, atrasos por fonte, bloqueios, erros e fila final. Não comparar tempos totais de corpora distintos nem apresentar ganho causal sem base. Registrar baseline antes de fixar limites quantitativos de regressão admissível; documentar os limites e o método de cálculo antes de medir o paralelo. Limites absolutos de slots, lote, créditos, espaço, integridade e isolamento são obrigatórios desde o início. Sem afirmação de ganho se a análise sequencial for gargalo. Se não houver benefício demonstrado ou se limites falharem, manter modo sequencial como padrão e não homologar concorrência como benefício de produto.

## Evidência mínima

Identidade SHA/árvore, arquivos e parser; delta restrito e prova de preservação das dependências homologadas; marcador de casos novos e distinção dos anteriores preservados; resultados por origem, equivalência canônica, falhas esperadas e observadas, benchmark e fila final; exit code zero; workspace preservado. Relatório gerado não substitui inspeção humana. Gate deverá ser executado em Windows PowerShell Desktop 5.1 x64 pessoal não elevado, sem som físico, fonte real ou IA. Implementação e comandos concretos ainda não publicados. Não repetir suítes inalteradas por rotina.
