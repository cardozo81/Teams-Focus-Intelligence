# Onda 7E — aquisição sintética em escala (candidato de engenharia)

## Onda 7E.1 — gate focal de aquisição aprovado — 07/12/2026

Gate nativo do candidato `0fe06870c5d487c00b1b7f98aad3ae1fd2b747e1`, árvore `27e7ce496af510999aa31e444e175adaa740fe9d`, aprovado pelo responsável em Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64: 50 casos da suíte diretamente afetada, 30 contrastes focais, 1.000/1.000 revisões e entregas em 21,446 s e 5.000/5.000 em 94,753 s, orçamento 120 s por perfil, `TFI_7E_GATE_OK phase=All`, exit 0. Validação em lote SourceRows preserva contratos v1 e fronteira MetricRows. A execução isolada do adaptador Teams SIM-024 não prova desempenho do pipeline. 10k/25k de aquisição, perfil causal e carga integrada seguem em aberto; não ampliar limites do monitor sem prova. Aceite visual 7D e revisão cega pendentes; REAL-02 NO-GO. Não repetir os contrastes aprovados sem impacto.

| Perfil | Revisões / entregas | Lotes | P50 lote (ms) | P95 lote (ms) | Tempo total (ms) | CPU (ms) | Memória privada final (bytes) |
|---|---:|---:|---:|---:|---:|---:|---:|
| 1k | 1000 / 1000 | 10 | 2099,2862 | Não aferido | 21446,4672 | 16828,125 | 110432256 |
| 5k | 5000 / 5000 | 50 | 1937,2193 | 2297,9388 | 94752,7562 | 77453,125 | 100442112 |

O perfil de 1k na 7D levou 29,52 s; comparação histórica indica redução aproximada de 27,3% do tempo, sem pareamento controlado. Na 7D, 5k foi interrompido em 3.200/120 s; agora completou 5.000 em 94,753 s. Não há baseline completa de 5k ou valor de P95 comparável em 1k. Não atribuir causalidade exclusiva ao validador sem analisar o JSON de perfil escalar/lote, cujos valores não foram fornecidos.

Evidências reportadas pelo responsável no diretório temporário `tfi-wave07e-8fe93b4c2d954e01ba608b22f85e33e1`, worktree destacado preservado. Hashes informados no log (arquivos locais não acessados neste chat):

- validation-profile.json: F86444CE6C407AC9A2796BDABF58199C558A51F80671F14BCE8D2F1F61E0CAD6
- acquisition-1000.json: 36A098A28350CCCB3BCA26917DA85BBAFED08AA24B425DDB39CAF65EA4287819
- acquisition-5000.json: E9AF59A944D105CDC5F55229FAA928EA898E1202C6A3B0BD3E71B800FE6D0AC6

O erro de `else` digitado isoladamente ocorreu no prompt depois do exit 0 e da mensagem de aprovação, não no gate. Não invalida a execução. Próxima etapa: aproveitar perfil existente, isolar custo restante por etapa (geração, validação, importação e leitura do catálogo), dimensionar perfil de 10k, e preparar benchmark focal do pipeline com carga incremental compatível com os limites reais. Não repetir 1k/5k nem suite anterior por rotina. Gate original permanece fixado no commit candidato e seu pai; documentação posterior não é alvo daquele gate.

Base 7D verificada `4c8ce40bc32929c8a7187be8a9a9978e10d6179d`, árvore `dbb27a92b5dd9a85e33b1ed836c6aa45dfa117ec`. Codex indisponível; candidato isolado, sem promover à main antes do gate nativo. Aceite visual 7D e revisão cega humana permanecem pendentes. REAL-02 NO-GO.

## Diagnóstico estático e hipótese

Get-TfiSyntheticBatch valida cada SourceEvent por Test-TfiContract escalar, relendo o catálogo integral, localizando a definição e reconstruindo as estruturas de validação a cada evento. O validador existente de MetricRows já oferece validação por lote, catálogo conferido no início e fim, plano por chamada e provas textuais locais. A hipótese é reduzir o custo repetido de catálogo, resolução, planos e strings comuns em rajadas. Não é perfil causal medido; o custo também pode estar na geração de eventos, importação ou demais etapas.

O candidato oferece parâmetro separado SourceRows para SourceEvent (1–100), sem ampliar MetricRows nem alterar schema v1, versão de fonte, cursor, identidade, invariantes ou validador escalar. O adaptador valida integralmente o segmento de eventos retornável antes de emitir qualquer cursor/evento; segmento vazio de indisponibilidade não chama o validador em lote. Erros continuam TFI_SYN_CONTRACT no adaptador. Diagnósticos por primeiro item inválido usam o percurso escalar já existente no plano. Catálogo integral é conferido antes/depois, sem cache de prova entre chamadas. A mudança não autoriza coleta real.

## Gate focal

`tests/engineering/Test-TfiWave07EAcquisition.ps1 -ExpectedSha <SHA> -ExpectedTree <TREE>`, em Windows PowerShell Desktop 5.1 x64, checkout candidato limpo. Fases Contracts/Acquisition/All. Delta restrito aos quatro arquivos. Parser nativo, BOM, suíte do adaptador diretamente afetado, paridade escalar/lote sobre cenários mistos, rajada, tipos, UTC, texto, exclusão, shape, fallback, limites e fronteira MetricRows; mede cinco pares de validação de 100 eventos com aquecimento e ordem alternada. Não confundir com aquisição. Aquisição mede somente adaptador Teams sintético SIM-024, 1k/5k por padrão, lote 100, orçamento por perfil 120 s verificado entre lotes (um lote pode ultrapassar o limite), progresso/identidade/entregas, CPU e memória privada ao final. 10k/25k opcionais somente após perfis menores; 50k fora do escopo. Percentil P95 nulo para menos de 20 lotes. Arquivos JSON exclusivos e hashes em TEMP; preservar fases concluídas e repetir apenas residual. Não executar gates 7A–7D.

## Fronteiras

Comparar com 7D (1k 29,52 s, 5k interrompido em 3.200/120 s); comparação histórica não é benchmark pareado do pipeline. Medir resultado nativo antes de declarar ganho. O monitor mantém 6.000/4 MiB; sem alteração SQLite, migração, relatório, IA, fonte real, governança ou coleta corporativa. Pipeline integrado sob carga ainda exige gate próprio e não é validado por este candidato. Nenhuma homologação da 7E. Não promover à main sem evidências nativas e verificação de delta/identidade. Sem escritor concorrente; se Codex retornar, transferir explicitamente o mandato.
