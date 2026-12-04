# TFI-10 — Aceite residual, avaliação focal (04/12/2026)

## #10 — Aceite humano consolidado com ressalvas e transição para #2 (04/12/2026)

O responsável respondeu “recomendações aprovadas” à recomendação explícita de encerramento da onda de reporting mediante aceite consolidado. Registra-se aceite de produto no perímetro sintético pessoal, com as ressalvas documentadas: fidelidade visual e desvios conhecidos (UX-01), evidências e limites da acessibilidade (UX-02), filtros/escalas e dependências de domínio (UX-03), RF-018/UX-06 e aceite específico OBS-04. Não se afirma inspeção humana das 40 capturas nem nova comparação pareada, auditoria assistiva integral ou certificação WCAG; 4 ocorrências não computáveis e 18 alvos pequenos permanecem limitações da avaliação, não violações comprovadas. Aceite não equivale a prova adicional. OBS-03 com identidade de execução não reconfirmada pelo cabeçalho ausente; limites focais atendidos pela evidência humana recebida. Preservar evidências, baseline imutável, ZIP pessoal e runtime; nenhum teste adicional por rotina. Encerrar #10 por aceite com ressalvas, sem reabrir #5/#11; corrigir achados materiais futuros sob escopo específico. Dependências seguem #2/#8/#9/#18/#19/#20/#12/#1. Nenhuma autorização institucional ou transferência corporativa inferida; REAL-02 NO-GO por Entra.

Próxima frente exclusiva autorizada: #2, evolução semântica determinística e personalização, começando por diagnóstico de configuração operacional (SEM-03A), reutilização segura SEM-02 e corpus comparativo focal. Não promover perfil opt-in automaticamente, não reclassificar histórico, não usar Codex ou coleta real. A referência funcional pessoal do relatório continua 6a7c6c01a10695094d0a0bd3b4f415b906f10812; a referência de encerramento documental anterior é 74581b0b33feb6de0c3df5f9e65659c932cfbca1. Implementação futura será candidata até gate próprio.

## Referências e evidências preservadas

- #10A/B: 16 PS + 20 JS no SHA 1a5073baa97b0845e490e95d1a0181e9378a5cb4.
- #10C/D/E: 76 verificações de navegador e 40 capturas de viewport no SHA 6a7c6c01a10695094d0a0bd3b4f415b906f10812; árvore 3db309518c351908c04776a8fe89ea35858f5ae4.
- #10F: ZIP de 66 arquivos, SHA-256 CB7EDC49F9EFD5D3D6A5E8F21378B969E6B3AE42BBF79501EC825D0CA2D14317, dois ciclos sobre a base 37/37, fila zero, compatibilidade pessoal e configurações preservadas. Sem remontagem.
- A evidência de ensaio humano não é execução independente do ChatGPT. O HTML operacional sintético recebido foi inspecionado em ambiente Linux em memória, sem captura real.

## Auditoria focal adicional de acessibilidade

Execução pelo ChatGPT sobre o HTML recebido, Chromium headless Linux, viewport 1366×768, período disponível 02/12/2026, dez visões, sem rede do contexto. Inspeção de texto direto visível com cor e fundo sólidos computáveis (WCAG 1.4.3: 4,5:1 ou 3:1 para texto grande), controles com nome textual/label/aria/title aparente, títulos H1, indicador de página ativa, IDs repetidos e dimensões de controles. Não é auditoria por leitor de tela, nem algoritmo integral de contraste de pixels, nem teste de todos os estados e combinações.

| Visão | Ocorrências de texto examinadas | Não avaliáveis pelo método | Alvos menores que 24 px em pelo menos um eixo |
|---|---:|---:|---:|
| Executiva | 129 | 2 | 3 |
| Análise | 434 | 2 | 0 |
| Grupos | 96 | 0 | 1 |
| Atenção | 141 | 0 | 1 |
| Histórico | 119 | 0 | 5 |
| Operação | 142 | 0 | 0 |
| Qualidade | 96 | 0 | 0 |
| IA | 73 | 0 | 0 |
| Evoluções | 71 | 0 | 0 |
| Aceite | 71 | 0 | 8 |
| Total de ocorrências, incluindo elementos comuns repetidos | 1.372 | 4 | 18 |

Nenhuma ocorrência abaixo do limiar de contraste entre as avaliáveis, nenhum controle aparentemente sem nome, nenhum ID repetido. SVG, controles desabilitados e fundos complexos excluídos da comparação de texto; quatro ocorrências adicionais não computáveis (fundo complexo). Alvos pequenos: cinco pontos SVG, cinco botões de cabeçalho de tabela e oito caixas de seleção. **Não equivale a 18 violações**: verificar espaçamento, rótulos clicáveis e controles equivalentes segundo 2.5.8; gráficos de série e matriz possuem alternativas tabulares. Não aumentar círculos indiscriminadamente para não sobrepor pontos nem alterar a baseline. Revisão humana de contraste em estados/fundos não avaliados, foco, espaçamento, equivalência, navegação por tecnologia assistiva e capturas pareadas continua pendente. Referência normativa: WCAG 2.2, https://www.w3.org/TR/WCAG22/ e https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.

## OBS-03 — Custo incremental isolado

Gate novo ObsCost em Invoke-TfiM8.ps1, com VisualLab apontando para laboratório pessoal sintético concluído 37/37 (monitor encerrado). Reutiliza snapshot somente leitura, sem executar coleta, reclassificação, projeção ou escrever relatório. 10 aquecimentos + 120 medições reais das chamadas de amostragem/envelope; 3 pares de aquecimento + 30 pares alternados AB/BA de conversão HTML do mesmo snapshot sem/com envelope, respectivamente, em uma mesma sessão. Não utiliza dados reais ou benchmarks como indicadores. StepMs=0 apenas na fixture do ensaio não publicado. Medir mediana, P95 por nearest-rank e máximo em ms, delta pareado assinado, diferença de bytes e contagens válidas. Números negativos no delta são possíveis por ruído. Conferir equivalência do modelo final exceto MonitorTelemetry. A ausência de CPU em janelas curtas não deve ser convertida em zero.

Limites de triagem propostos: P95 de amostragem acima de 10 ms (0,5% do intervalo padrão de 2 s), ou mediana do delta de renderização acima do maior de 10 ms e 10% da mediana sem envelope => investigar; não SLA e não reprovar por ruído sem examinar distribuição. O teste não mede custo da coleta real, concorrência, carga sustentada, crescimento do banco nem diferença total entre releases: o caso sem envelope mantém o mesmo código de apresentação. Não repetir PERF/M9. Execução nativa informada abaixo.


### Resultado humano recebido — 04/12/2026

OBS-03 concluído tecnicamente no perímetro sintético pessoal por evidência humana recebida em 04/12/2026: Windows 10.0.26300.0, PS Desktop 5.1.26100.9818 x64, .NET 534296, 84 arquivos conferidos, 9.267 ms, exit 0, workspace preservado; 37/37, backlog zero. P95 amostragem 8,1543 ms (limite 10 ms), 120/120 amostras válidas de memória e CPU; 30 pares, delta mediano -0,6028 ms, P95 21,2944 ms, máximo 23,2971 ms; +209 bytes HTML, modelos equivalentes exceto telemetria, SamplingReview=false e RenderReview=false. Mediana negativa não comprova ganho de velocidade; sem extrapolação a jornada real, concorrência ou SLA. A referência de preparação é `b8ba1b8c20dbc02e2579424899d93864e5fd98f7`, árvore `863277fbdf49c55063b078e5a7466b4c22e8425e`; a transcrição recebida não contém cabeçalho SHA/árvore da execução, portanto a identidade exata executada não foi reconfirmada independentemente. Não repetir testes para obter esse cabeçalho sem necessidade material. Nenhum teste Windows pelo ChatGPT.

| Medida | N | Mediana (ms) | P95 (ms) | Máximo (ms) |
|---|---:|---:|---:|---:|
| Amostragem e envelope | 120 | 6,1064 | 8,1543 | 8,3187 |
| Conversão sem envelope | 30 | 83,4884 | 111,0963 | 112,6335 |
| Conversão com envelope | 30 | 80,3621 | 96,0143 | 109,0105 |
| Delta pareado com − sem | 30 | -0,6028 | 21,2944 | 23,2971 |

Schema TFI.ObsCost/1.0; Scope SyntheticReadOnly37; Critical=37; Analytical=37; Backlog=0; ValidMemorySamples=120; ValidCpuSamples=120; AdditionalHtmlBytes=209; ModelEquivalentExceptTelemetry=true. Marcadores TFI_OBS_COST_OK, FIM ObsCost exit=0 duração_ms=9267 workspace=preservado e TFI_M8_GATES_OK. Limiar mediano de conversão = max(10 ms, 8,34884 ms) = 10 ms; ambos os critérios atendidos. A equivalência foi verificada nos modelos finais do ensaio (não em todos os pares); o custo medido é da conversão HTML, não do navegador. O P95 positivo do delta não é o critério mediano de triagem. Resultado documental, sem aceite humano presumido.

## Matriz de aceite e encaminhamento

| Critério | Evidência | Situação |
|---|---|---|
| UX-01 | 40 capturas geradas; CSS original preservado; inspeção das visões operacionais | Aceite pareado humano pendente; conteúdo da fixture não equivalente |
| UX-02 | 76 checks Windows (inclui reflow 320/390, teclado e foco), 1.372 ocorrências de contraste avaliadas em Linux | Revisão manual residual acima |
| UX-03 | Eixo civil e lacunas, filtros, preset e reload aprovados; comparação condicionada a cobertura | Implementado no perímetro; dependências de domínio registradas |
| UX-04 / OBS-01/02 | Inventário, 16 testes nativos, amostra pessoal e exibição | Implementado e validado no perímetro sintético |
| UX-05 / OBS-03 | Gates focais preservados; ObsCost concluído | Validado tecnicamente no perímetro pessoal sintético |
| RF-018 / UX-06 / OBS-04 | Matriz C1, registros #10A–F e este parecer | Aceite final humano pendente |

Revisão pareada: abrir diretório de evidência Visual existente; conferir cada par baseline/operacional em 1366×768 e 1920×1080, inclusive conteúdo completo quando capturado. Examinar hierarquia, identidade, escalas, legibilidade, densidade, navegação, estados, drill-down e diferenças documentadas. Não exigir contagens idênticas: a baseline é fixture de 35 dias; recorte operacional materializado é de um dia. Registrar desvios aceitos e pendências reais. Não refazer as 40 capturas sem mudança de apresentação. Não alterar a distribuição apenas por revisão documental.

Dependências: #2 qualidade das heurísticas/dicionários (34/35 inconclusivas no corpus de engenharia não representativo); #8 inventário, preferência e relevância de grupos; #9 multicanal; #18/#19 Outlook e agendas; #1 IA opcional; #20/#12 coleta, cobertura, atualização real e desempenho em jornada. Comparações sem cobertura independente continuam indisponíveis. Limitação semântica não é defeito de reporting. Não antecipar implementação concorrente. Após decisão explícita de aceite, encerrar #10 conforme checklist e iniciar #2, sem reabrir #5/#11. Novo pacote já validado pessoalmente: não transferir sem aprovação TI específica. REAL-02 NO-GO.

## RF-018 — consolidação focal para decisão humana

| Critério incorporado de #5/#10 | Evidência existente e limite | Decisão residual |
|---|---|---|
| Desktop first, identidade executiva, dez visões, tokens e hierarquia | #10C/D/E; CSS original preservado como prefixo, 40 capturas; inspeção de HTML operacional em duas resoluções | Aceitar comparação existente e desvios; não presumir inspeção pareada pelo ChatGPT |
| UX/UI/UC, navegação e uso | M7B/M8, 76 checks: teclado, foco, reflow, alternativa tabular, reload; navegação compacta horizontal em duas colunas até 920 px | Aceitar desvio adaptativo e avaliar foco, contraste não calculável, alvos pequenos, tecnologia assistiva |
| Filtros, presets, reset, histórico/estoque e detalhe agregado | Period 20/20, C1/M7B e Visual; escala por dia civil, lacunas, Período disponível; comparação condicionada a cobertura | Aceitar indisponibilidade de cruzamentos sem dimensão e comparação sem cobertura; não fabricar recortes |
| Qualidade de indicadores e governança | Matriz C1 por visão, fronteiras e denominadores, 37/37 fila zero; classificações inconclusivas preservadas | Aceitar limites do universo sintético; #2 qualidade semântica, #8 grupos, #9/#18/#19 outras fontes, #20/#12 real, #1 IA |
| Operação, atualização e segurança | 16 PS, 20 JS, 76 checks, CSP, ausência de rede na inspeção, parâmetros preservados; OBS-01/02/03 evidenciados | Aceite OBS-04 específico; sem promessa de jornada, SLA, telemetria externa ou transferência corporativa |
| IA opcional e rastreabilidade | Estado Disabled/NotEvaluated, catálogo documental, sem inferência fictícia; matriz por visão e gate C1/M8/M9 | Manter #1 futuro e aceite RF-018 pelo responsável |

Desvios documentados: navegação compacta adaptativa em vez de recolhimento inoperante; reset ao período disponível; lacunas temporais sem conexão; alternativas tabulares e foco restaurado; dados/estados operacionais substituem fixture de 35 dias, sem exigir igualdade numérica. Esta lista deriva dos registros anteriores, não é laudo pareado novo. A comparação visual humana e avaliação assistiva residual não foram realizadas nesta atividade. Alvos pequenos: 5 pontos SVG, 5 botões de cabeçalho e 8 checkboxes; alternativas tabulares existentes não demonstram automaticamente equivalência de toda interação, nem espaçamento/rótulo suficiente. Não declarar conformidade WCAG integral.

Decisão humana única proposta: registrar (1) aceite ou desvios materiais da comparação das capturas já existentes, (2) aceite das limitações de acessibilidade residual ou achados específicos que bloqueiem o uso, (3) aceite RF-018 no perímetro documentado, com dependências remetidas às issues próprias, e (4) aceite OBS-04 restrito ao custo focal e telemetria própria. Só então fechar #10. Se houver achado material, corrigir e testar exclusivamente o delta. Nenhuma nova execução solicitada para o custo.

Transição #2: consultar M5-SEM-01/02; o perfil SEM-02 é opt-in via LayerVersions.ProductDefault=sem02-product-1.0 e não padrão homologado. O monitor passa dicionários General/Teams à sessão; confirmar resolução efetiva de ProductDefaults e snapshots antes de propor mudança. SEM-02 Known: 17/20 demandas e 11/14 alertas, zero FP geral entre referências conhecidas; 24/44 abstenções, três demandas implícitas perdidas, P1 3/4; corpus sintético sem rotulação independente. Não interpretar 34/35 inconclusivas do catálogo operacional como taxa de erro. Após aceite #10, comparar perfil efetivo e candidato sobre corpus novo com referências fixadas antes da medição, preservar precisão/recall/F1, abstenção, prioridades, configuração prospectiva e histórico. Nenhuma implementação da #2 neste lote.
