# Onda 7E — aquisição sintética em escala (candidato de engenharia)

Base 7D verificada `4c8ce40bc32929c8a7187be8a9a9978e10d6179d`, árvore `dbb27a92b5dd9a85e33b1ed836c6aa45dfa117ec`. Codex indisponível; candidato isolado, sem promover à main antes do gate nativo. Aceite visual 7D e revisão cega humana permanecem pendentes. REAL-02 NO-GO.

## Diagnóstico estático e hipótese

Get-TfiSyntheticBatch valida cada SourceEvent por Test-TfiContract escalar, relendo o catálogo integral, localizando a definição e reconstruindo as estruturas de validação a cada evento. O validador existente de MetricRows já oferece validação por lote, catálogo conferido no início e fim, plano por chamada e provas textuais locais. A hipótese é reduzir o custo repetido de catálogo, resolução, planos e strings comuns em rajadas. Não é perfil causal medido; o custo também pode estar na geração de eventos, importação ou demais etapas.

O candidato oferece parâmetro separado SourceRows para SourceEvent (1–100), sem ampliar MetricRows nem alterar schema v1, versão de fonte, cursor, identidade, invariantes ou validador escalar. O adaptador valida integralmente o segmento de eventos retornável antes de emitir qualquer cursor/evento; segmento vazio de indisponibilidade não chama o validador em lote. Erros continuam TFI_SYN_CONTRACT no adaptador. Diagnósticos por primeiro item inválido usam o percurso escalar já existente no plano. Catálogo integral é conferido antes/depois, sem cache de prova entre chamadas. A mudança não autoriza coleta real.

## Gate focal

`tests/engineering/Test-TfiWave07EAcquisition.ps1 -ExpectedSha <SHA> -ExpectedTree <TREE>`, em Windows PowerShell Desktop 5.1 x64, checkout candidato limpo. Fases Contracts/Acquisition/All. Delta restrito aos quatro arquivos. Parser nativo, BOM, suíte do adaptador diretamente afetado, paridade escalar/lote sobre cenários mistos, rajada, tipos, UTC, texto, exclusão, shape, fallback, limites e fronteira MetricRows; mede cinco pares de validação de 100 eventos com aquecimento e ordem alternada. Não confundir com aquisição. Aquisição mede somente adaptador Teams sintético SIM-024, 1k/5k por padrão, lote 100, orçamento por perfil 120 s verificado entre lotes (um lote pode ultrapassar o limite), progresso/identidade/entregas, CPU e memória privada ao final. 10k/25k opcionais somente após perfis menores; 50k fora do escopo. Percentil P95 nulo para menos de 20 lotes. Arquivos JSON exclusivos e hashes em TEMP; preservar fases concluídas e repetir apenas residual. Não executar gates 7A–7D.

## Fronteiras

Comparar com 7D (1k 29,52 s, 5k interrompido em 3.200/120 s); comparação histórica não é benchmark pareado do pipeline. Medir resultado nativo antes de declarar ganho. O monitor mantém 6.000/4 MiB; sem alteração SQLite, migração, relatório, IA, fonte real, governança ou coleta corporativa. Pipeline integrado sob carga ainda exige gate próprio e não é validado por este candidato. Nenhuma homologação da 7E. Não promover à main sem evidências nativas e verificação de delta/identidade. Sem escritor concorrente; se Codex retornar, transferir explicitamente o mandato.
