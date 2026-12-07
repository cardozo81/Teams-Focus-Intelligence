# Onda 7E.2 — eficiência de fronteiras e qualificação progressiva do pipeline

## Encerramento técnico 7E.2 — 07/12/2026

Gate nativo residual `ResidualAll` reportado pelo responsável em Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64, candidato `88568851a46f769815069351e6bdc8f816b67236`, árvore `9cbc46f032c439b2588279384e28e7a862a2be56`: exit 0, 22 verificações residuais e 202 casos preservados. Contracts=ResidualComplete, Scale=Complete, Pipeline=TimeBudget, Supervisor=Complete. Aquisição isolada 25.000/25.000 em 84,591 s; pipeline pareado 70/70 com hash canônico idêntico, 112,352 s base e 112,239 s candidato; 250 limitado a 98 em 312,207 s; 1.000 não executado. Supervisor sequencial 342 observações, 36 rodadas, HTML efetivo com hash conferido. Aceite técnico funcional no perímetro verificado, não homologação de capacidade integrada. Limites 6.000 revisões/4 MiB preservados; REAL-02 NO-GO; aceite visual 7D e revisão cega pendentes. Próxima onda 7E.3 autorizada: perfil causal por motor, otimização incremental, heartbeat, avanço por fonte, diagnóstico de estagnação e orçamento cooperativo efetivo do supervisor, sem interromper transações nem inventar progresso. Não repetir testes sem impacto.

| Perfil | Base (s) | Candidato (s) | Estado |
|---|---:|---:|---|
| Aquisição 1.000 | 4,526 | 4,049 | Complete |
| Aquisição 5.000 | Não pareado | 17,432 | Complete |
| Aquisição 10.000 | Não pareado | 34,003 | Complete |
| Aquisição 25.000 | Não pareado | 84,591 | Complete |
| Pipeline 70 | 112,352 | 112,239 | Complete |
| Pipeline 250 | Não pareado | 312,207 | TimeBudget: 98/250 |
| Pipeline 1.000 | Não executado | Não executado | Não aferido |

Aquisição sem duplicação, P95 por lote de 100: 399,319 ms (5k), 363,547 ms (10k), 371,013 ms (25k); 1k não aferido (10 amostras). Ganho pareado de 10,54% em aquisição 1k e 0,10% no pipeline 70; comparação histórica 7E.1 não é causal. Medianas em ms base → candidato, cinco amostras: lote 3 adaptador 36,046 → 28,090, coleta 49,907 → 53,097, normalização 88,389 → 96,399; lote 7 adaptador 43,082 → 40,092, coleta 74,160 → 63,939, normalização 140,560 → 138,081. Não alegar ganho universal. Hash canônico dos dois pipelines 70: `beb1ad477f784b6a01073f531f57fa1bbed402fadb280d2da911a74e90b6ff0d`.

Evidências locais reportadas pelo responsável (arquivos não acessados pelo agente), diretório `%TEMP%/tfi-wave07e2-19f3ea45f9e54a399b6640e869f5ce42`:

- prior-validation.json: DF70690BA1B6F7EB4A14CAAEEA1F3398CD0F332455717709E75A08FFA5D755F8
- boundary-timings.json: A3F2239D63AA0212BEE22EB0B88EA2E45CDE2E521EB516049BE99CD02EFB3316
- acquisition-summary.json: 1DE7F419F6F9858B2284023867A5DCABBCB7797331A2DF867F3E9A67D71AE60B
- pipeline-summary.json: B9ADC1840EC5418543C674F1EA9CC849F523BFFBAEE6690CC910F570A5947711
- supervisor-candidate.json: BD352FCABC6BEE104CC0EA4F4F1D0F3842FB3FA44B42E0BDF5F7BED811697A98
- gate-summary.json: 7338BE7966805BD56E5A768ED13711EE6013ED465A916620AAC013DFD45EB818
- HTML multichannel.html: E362BFBDC27AF22C0F14D46F10ABC5768E8915945ECFA9BBC7B3426EF17F5A68

Durante o supervisor, o responsável confirmou a identidade do filho pelo modo Supervisor e CPU acumulada de 527,89 → 569,23 s; posteriormente o gate concluiu. Não há duração total do supervisor no trecho de log. O parâmetro BudgetSeconds não limita diretamente essa fase no probe; MaxPolls não é deadline de tempo. Corrigir observabilidade e orçamento na 7E.3 sem reduzir a cobertura nem tratar CPU como prova de avanço. Solicitar somente os artefatos já produzidos quando necessários ao diagnóstico causal, não nova execução 7E.2. O fechamento documental não altera executáveis.

## Mandato e estado

O responsável autorizou ciclos grandes sucessivos, com autonomia para decisões de baixo risco, intervenção humana somente quando a segurança ou a evidência exigir. Codex indisponível na última informação recebida; escritor exclusivo ChatGPT/GitHub. Base funcional 7E.1 aprovada `68772a5995ec362b4dac7e32baa6290a7710e71e`, árvore `8d459a2d5504c598ad1f92da383e2290c6bb237e`. Candidato separado, sem promoção à main antes de evidência nativa. REAL-02 NO-GO. Não reabrir ondas homologadas sem impacto.

## Lote funcional

- Adaptador: cache privado de catálogo por conteúdo integral lido a cada chamada, hash da mesma leitura e reconferência antes de retorno. Sem confiar em mtime/tamanho ou devolver cache antigo em caso de leitura/parse falho. Nenhum cache de evento, cursor, configuração ou autorização. Plano literal/relógio da rajada calculado uma vez por passo gerado; identidade, revisões, entregas, repetição, salto de prefixo e política de erro mantidos.
- Contratos: `-SourceRows -OrdinaryProof` é prova positiva, por chamada, apenas para linhas PSCustomObject de 19 NoteProperties e valores escalares ordinários. Não é transferência de confiança entre motores; quando a prova é inaplicável devolve IsValid falso, sem diagnóstico de dado inválido. SourceRows sem switch, MetricRows e API escalar preservados. Catálogo v1 inalterado.
- Coleta e normalização: a partir de três e até 100 eventos, cada fronteira pode obter sua própria prova integral. Falha de dado/inaplicabilidade usa a validação escalar original, preservando prioridade dos diagnósticos; falha interna TFI_VALIDATOR bloqueia a fronteira sem reaproveitar prova; forma, política, linhagem, capacidades, tempo, canonical e limites não são removidos. Não tratar objeto arbitrário ou getter como fonte de prova antecipada.
- Engenharia: probe diferencial com checkout 7E.1 e candidato em processos separados. Compara 25 cenários em quatro granularidades, resultados de coleta/normalização positivos e negativos, UTC, shape, getter e precedência de erro. Mede etapas separadas em lotes usuais de 3 e 7, com cinco amostras por etapa e tamanho. Benchmark de aquisição em 1k pareado (uma amostra por versão) e 5k/10k/25k progressivos. Pipeline nativo Teams: aquisição real, coleta, normalização, integridade, análise, classificação, atenção, métricas, commit SQLite e projeção; 70 pareado, 250/1000 candidatos se houver margem. Compara estado durável canônico, não identidade de laboratório nem telemetry dinâmica. Entrada multicanal real do monitor em laboratório novo com 250 Teams + 58 Outlook + 34 observações físicas de agenda e HTML efetivo. Não confundir observações de agenda com compromissos únicos.
- Capacidade: manter teto do monitor de 6.000 revisões e 4 MiB, sem migração ou aumento indiscriminado de limites. Perfis de aquisição e pipeline parcial por orçamento preservam evidência explícita; não são aprovação de escala. A entrada multicanal normal usa MaxPolls 180, não orçamento rígido de tempo; o limite de fonte continua 7 por lote. Dados sintéticos e relógio de ensaio fixo no pipeline direto.

## Segurança e critérios

Alterações tocam fronteiras compartilhadas, logo o gate nativo é necessário antes da main. Nenhum gate histórico completo repetido; somente suites diretamente afetadas (contratos, adaptador, coleta e normalização), contrastes novos e ensaio integrado. Guardas de identidade, parser nativo PS5.1, BOM, isolamento por processo, arquivos novos exclusivos e SHA-256. Resultados de um orçamento parcial não podem ser convertidos em conclusão; interromper escalada se não completar o degrau anterior. P95 somente com 20 amostras; microbenchmark de cinco pares divulga amostra e máximo, não P95. A análise anterior de perfil escalar/lote é reaproveitável por hash, sem repetir aquele artefato. A comparação histórica 7E.1 não é causal nem SLA. Nenhum benchmark novo foi executado na preparação remota. O gate usa `-Phase` para reteste residual, preserva laboratórios novos e evidências. Não usar dados reais, provedor externo, som, credencial, migração, force-push ou escritor concorrente.

## Próximos ciclos já autorizados, condicionados às evidências

7E.3: otimizar o estágio dominante medido, qualificar escala real do caminho integrado e dimensionar limites por origem. 7F: atualização incremental de relatório, partições/janelas analíticas, capacidade e degradação observável; comprovar equivalência e atualização tardia, sem alterar semântica. 8A: fechamento de lacunas sintéticas, operação local e empacotamento validado. 8B: preparação de homologação, revisão de issues, documentação e operação supervisionada, sem ativar fonte real. Aceite visual 7D e referência cega humana permanecem pendentes e não são presumidos. A autorização de ciclos de engenharia não autoriza REAL-02 ou operações institucionais.

## Residual de engenharia — 07/12/2026

Execução humana no candidato `823427d292154926eb47385bc9ef30f26e1a8101`, árvore `6465db6d9bcde96314e94507e3838c28be681b4a`, Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64. Quatro suites aprovadas: contratos 58, simulador 50, coleta 35, normalização 51 (194 casos), além de oito contrastes focais de cache e prova ordinária. Gate interrompido depois dessas aprovações, na leitura de validation-profile.json anteriormente conferido por hash, com PropertyNotFound em Where-Object Mode. Exit 1. Hipótese: array JSON retornado como objeto único no PS5.1 e encapsulado por @(...). Nenhuma evidência de falha funcional nos quatro módulos de execução; paridade diferencial, escala, pipeline e supervisor não executados.

Hotfix restrito ao gate e a este registro. Separar desserialização da enumeração, conferir forma das dez amostras, cinco rodadas únicas por modo. `-Phase ResidualAll` preserva 194+8 resultados humanos anteriores, mediante verificação da identidade e delta de dois arquivos, e inicia na leitura do perfil, seguindo paridade, escala, pipeline e supervisor. `ResidualContracts` executa somente o residual de contratos/paridade. A saída ResidualComplete identifica explicitamente conclusão combinada; não é alegação de nova execução das suites. Não excluir evidências nem reexecutar casos sem impacto. A correção ainda precisa de execução nativa. Main permanece na 7E.1 até validação efetiva.
