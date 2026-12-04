# TFI-PILOT-001-C3 — M9: homologação integrada do piloto sintético

## M9A aprovado / M9B liberado — 03/12/2026

Execução humana no SHA `6683ead67343b9162e757b5155e5da5baf7a2219`, árvore `b4309669d4004f6ca5fc9eb23e37b902fd4ef643`, Windows 10.0.26300.0, PS Desktop 5.1.26100.9818 x64, .NET 534296; gate de 133 arquivos e 94 parsers aprovado, três TXT CRLF equivalentes. Foundation 24, Collection 35, Configuration 52, Normalization 51, Integrity 62, MessageAnalysis 62, Classification 51, Attention 43, Metrics 41, Consolidation 48, Incremental 28, AttentionIncremental 23 e Perf03 17: todos exit 0, workspace preservado; marcador TFI_M9A_PARCIAL_OK suites=13 casos=537. Soma dos tempos das suítes 478.046 ms (não duração total do gate). Contracts 58 e Synthetic 50 aprovados na referência `52d8071b3b59f46c0ec03541cd1ff4e891dc70b9`, árvore df28b10a979a78cfd5eae82c609ae669ede8759f; delta exclusivo de Foundation e Markdown, dependências das duas suítes preservadas. Total 645/645, 15/15 suítes em duas execuções, runtime idêntico, não execução única. Correção Foundation confirmada. Reconciliação: 37 observações, 36 entregas distintas, 34 identidades, 36 revisões, 34 criações, 1 edição, 1 exclusão, 33 vigentes, 35 classificações históricas (1 saudação, 0 demandas, 34 inconclusivas), 2 interrupções. Lotes 7/3 equivalentes, replay 37 duplicatas, zero contribuições novas. Inconclusivas não são prova de acurácia; avaliação SEM permanece M9D. Tempos de integração JSON não são SLA de persistência operacional. Parecer GO M9A; sem repetir suítes.

M9B autorizado com executor existente Invoke-TfiPersistence02.ps1, sem novo código. Selecionar Schema (16), Vertical (487), Complement (10), Recovery (24), Capacity (17): 554 verificações previstas, e Interop (17) apenas se o pacote Embedded já autorizado estiver disponível e íntegro na raiz C:\IA-PROJETOS\dependencies\TFI-PERSIST-01 (hash congelado no runtime 4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea). Total 571 se Interop executado. Não instalar, reparar ou baixar dependência; se indisponível, registrar bloqueio Interop e não declarar M9B integral. O próprio provedor confere ACL, caminho, hash, arquitetura e identidade carregada. Processos isolados e laboratórios inéditos, sem apagar base. Affected já coberto em M9A; Benchmark reservado M9C. Exigir saída CASOS por etapa/passo, exit 0, workspace preservado; em falha retomar somente pendentes/afetados. Não repetir prova histórica PERSIST-01. Próxima etapa M9C após revisão M9B. Nenhuma execução Windows pelo ChatGPT, sem Codex.

## M9A — correção de expectativa histórica da fundação (03/12/2026)

Execução humana no SHA `52d8071b3b59f46c0ec03541cd1ff4e891dc70b9`, árvore `df28b10a979a78cfd5eae82c609ae669ede8759f`: Windows 10.0.26300.0, PS Desktop 5.1.26100.9818 x64, .NET 534296. Gate 133 arquivos e 94 parsers aprovado; três TXT documentais com CRLF equivalentes aos blobs LF, confirmando a causa da divergência anterior. Contracts 58/58, exit 0, 2.552 ms; Synthetic 50/50, exit 0, 6.657 ms; workspace preservado. Foundation interrompida na asserção de versões/exports. Causa estática identificada: expectativa fixa Contracts 0.1.1, anterior à atualização homologada PERF-01 para 0.1.2. Manifesto atual exporta exatamente as mesmas duas funções exigidas; adaptador permanece 0.1.0 com uma exportação. Atualizar somente a expectativa exata de versão para 0.1.2, sem afrouxar asserções, alterar manifests, motores, fixtures, ou contagem de casos. Revisadas as versões e listas de exports exigidas pelas nove suítes unitárias de Collection a Consolidation contra seus manifests atuais, sem divergências nessa verificação estática. Preservar 108 casos de Contracts e Synthetic por identidade das dependências; Foundation parcial não contabilizada. Retomar as 13 suítes restantes (537 casos previstos) usando -Suites; marcador parcial esperado TFI_M9A_PARCIAL_OK suites=13 casos=537. Reconciliar as duas execuções por identidade do runtime, das suítes e suas dependências; não alegar execução única de 645 casos. Sem Codex. Validação Windows da correção pendente.

## M9A — correção focal do gate de identidade (03/12/2026)

Execução humana em `fab66711360e2dc51fad7020d8f3797cfca131b5`, árvore `fab057e056a95c986aeb60ea32107fd672c86fbd`: sincronização e homologação M8 confirmadas, gate interrompido antes de qualquer suíte em TFI_M9_BYTES para SHA256SUMS.txt da baseline. Revisão remota: os três TXT documentais estão em LF, sem BOM; .gitattributes não fixa eol para TXT, ao contrário de executáveis e HTML. Hipótese específica: checkout CRLF, ainda não comprovada nos bytes locais. Correção restrita ao executor: tentativa de equivalência somente para os três TXT explicitamente nominados, apenas CRLF uniforme → LF em memória, UTF-8 estrito sem BOM, reconstrução e comparação do hash Git integral com a árvore. Qualquer outra alteração é rejeitada. Não usar filtros externos, não reescrever arquivos, não alterar atributos ou baseline, manter identidade física estrita nos demais arquivos e SHA-256 do HTML. Marcador explicita normalizações aceitas. Nenhuma suíte M9A foi executada; retomar as 15, 645 casos previstos. M8 preservado, sem Codex. Confirmação nativa pendente.

## Gate 0 cumprido — M9 liberado (03/12/2026)

Responsável confirmou explicitamente o funcionamento dos atalhos H/R/C/D/A e a continuidade do monitoramento após fechamento do navegador, e aprovou integralmente o aceite em 03/12/2026. Encerramento S e retomada já comprovados por 621 polls, 37/37, fila zero, relatório Available, StopReason Requested; reinício de um poll com mesmos totais, versão e caminhos, StopReason PollLimit. [Evidência operacional](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/16#issuecomment-7392852818). 54 verificações distintas dos gates M8, 65 aprovações acumuladas incluindo Refresh repetido, em referências próprias. Referência funcional homologada M8: `e22eff71a1409beb7655d2e024267cd9e856df02`, árvore `12c3de8ba059cc5d147a40cb3a91e0d527288bad`. Aceite humano informado, não uma execução independente do ChatGPT; o output interativo não exibia SHA local nem duração exata. Ressalvas C1 (comparação visual integral, auditoria WCAG AA, eixo temporal ordinal) e de capacidade/estabilidade sob carga permanecem. Não comprova coleta real ou operação corporativa.

Decisão anterior condicionada cumprida; M9A autorizado. O executor de 15 suítes / 645 casos permanece intacto. M9B–E aguardam respectivos gates. Codex reservado. A seção Decisão abaixo conserva o histórico da autorização inicial.

## Decisão

Responsável aprovou a recomendação de homologar M8 após confirmação operacional restante e autorizar M9 em lote consolidado, ChatGPT/GitHub escritor único, Codex reservado, sem novas funcionalidades. Referência funcional M8 `e22eff71a1409beb7655d2e024267cd9e856df02`, árvore 12c3de8ba059cc5d147a40cb3a91e0d527288bad; 54 verificações distintas, 65 aprovações incluindo Refresh repetido. Aceite informado: 621 polls, 37/37, fila zero, relatório Available, StopReason Requested; retomada por um poll com mesmos totais, versão e caminhos, StopReason PollLimit. [Evidência #16](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/16#issuecomment-7392852818). O output não confirma H/R/C/D/A nem abertura/fechamento do navegador. Homologação M8 e execução M9 condicionadas à confirmação explícita desses comportamentos, sem repetir se já observados. Última referência formalmente homologada permanece C1 até essa condição. Preparação do M9 autorizada; não confundir aprovação da recomendação com evidência do teste humano.

## Blocos e gates

| Bloco | Escopo |
|---|---|
| M9A | Regressão de contratos, fonte, fundação, ENG-01–09 e suítes diferenciais: 15 suítes, 645 casos previstos na árvore fixa. Executor Invoke-TfiM9A.ps1 em processos isolados, identidade física, encoding/parser, marcadores e stop-on-failure. |
| M9B | PERSIST-02 Schema, Vertical, Complement, Recovery, Capacity, Interop; evidências PERSIST-01 da prova de tecnologia preservadas, não reinstalar DLL; confirmar disponibilidade e autorização existente antes de interop. Falhas injetadas, segurança de raiz/links, integridade, backup/restore e atomicidade. |
| M9C | Benchmark persistente já existente, medições da operação (CPU, memória, disco/WAL, latência, fila), execução ociosa e carga sintética representativa. Distinguir volume de mensagens de número de testes. Não tratar 621 polls de catálogo finito como carga prolongada. Definir protocolo e critérios antes de medir; preservar benchmarks históricos como comparação, não repetir todas as explorações PERF. |
| M9D | C1 M6/M7A/M7B/Fix, reconciliação, HTML, segurança/offline, UI e M8 Monitor/Integration/Refresh/Personalization. SEM-01/02: executores históricos restringem delta ao marco original e não rodam diretamente na árvore final. Preparar adaptação separada com identidade fixa, mesmas fixtures/rótulos e critérios, sem alterar expectativas ou relaxar guardas originais. Registrar utilidade/abstenção/limitações sem confundir medição com homologação. |
| M9E | Manifesto final, comparação de evidências, aceite visual/operacional humano, riscos e parecer. Sem coleta real, IA operacional, novos canais, paralelismo ou implantação. |

Ordem sequencial: confirmar M8 → M9A → M9B → M9C → M9D → M9E. Preparar os executores restantes conforme dependências revisadas, sem novos motores. O gate integral final deve cobrir as suítes funcionais previstas em TFI-PILOT-001, sem repetir invólucros históricos que apenas reexecutam as mesmas suítes. Se houver correção, revisar impacto e preservar resultados comprovadamente válidos; não somar evidências como uma regressão de árvore única se o executável mudou. Falha material bloqueia avanço. Nenhum teste Windows foi executado pelo ChatGPT.

## M9A — inventário

- Contracts: 58 — `tests/contracts/Test-TfiContracts.ps1`
- Synthetic: 50 — `tests/synthetic/Test-TfiSynthetic.ps1`
- Foundation: 24 — `tests/integration/Test-TfiFoundation.ps1`
- Collection: 35 — `tests/unit/Test-TfiCollection.ps1`
- Configuration: 52 — `tests/unit/Test-TfiConfiguration.ps1`
- Normalization: 51 — `tests/unit/Test-TfiNormalization.ps1`
- Integrity: 62 — `tests/unit/Test-TfiIntegrity.ps1`
- MessageAnalysis: 62 — `tests/unit/Test-TfiMessageAnalysis.ps1`
- Classification: 51 — `tests/unit/Test-TfiClassification.ps1`
- Attention: 43 — `tests/unit/Test-TfiAttention.ps1`
- Metrics: 41 — `tests/unit/Test-TfiMetrics.ps1`
- Consolidation: 48 — `tests/unit/Test-TfiConsolidation.ps1`
- Incremental: 28 — `tests/unit/Test-TfiConsolidationIncremental.ps1`
- AttentionIncremental: 23 — `tests/unit/Test-TfiAttentionIncremental.ps1`
- Perf03: 17 — `tests/unit/Test-TfiPerf03.ps1`

Total previsto 645 casos em 15 processos; não é volume de eventos simultâneos. Execução inicial integral uma vez; em falha, usar -Suites somente para pendências/afetados na referência conferida. Marcador TFI_M9A_PARCIAL_OK não equivale à aprovação integral. O switch OperationalAcceptanceConfirmed representa declaração humana verdadeira, não teste automático. Não utilizar se o aceite não ocorreu. Não iniciar M9B antes da revisão dos resultados M9A.

Seguir AGENTS.md, EXECUTION-ENVIRONMENTS, TFI-PILOT-001, TEST-PLAN, ADR-089, #3 #9 #10 #12 #15 #16. Ambiente pessoal Windows PS5.1 x64, RemoteSigned sem elevação, sem acesso a clientes, sem rede operacional, raiz própria autorizada. Não criar branches, PRs, force-push, alterar políticas ou apagar laboratórios. Rollback por revert revisado; manter evidências e configurações locais.