# TFI-10 — Aceite residual, avaliação focal (04/12/2026)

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

Limites de triagem propostos: P95 de amostragem acima de 10 ms (0,5% do intervalo padrão de 2 s), ou mediana do delta de renderização acima do maior de 10 ms e 10% da mediana sem envelope => investigar; não SLA e não reprovar por ruído sem examinar distribuição. O teste não mede custo da coleta real, concorrência, carga sustentada, crescimento do banco nem diferença total entre releases: o caso sem envelope mantém o mesmo código de apresentação. Não repetir PERF/M9. Execução nativa pendente.

## Matriz de aceite e encaminhamento

| Critério | Evidência | Situação |
|---|---|---|
| UX-01 | 40 capturas geradas; CSS original preservado; inspeção das visões operacionais | Aceite pareado humano pendente; conteúdo da fixture não equivalente |
| UX-02 | 76 checks Windows (inclui reflow 320/390, teclado e foco), 1.372 ocorrências de contraste avaliadas em Linux | Revisão manual residual acima |
| UX-03 | Eixo civil e lacunas, filtros, preset e reload aprovados; comparação condicionada a cobertura | Implementado no perímetro; dependências de domínio registradas |
| UX-04 / OBS-01/02 | Inventário, 16 testes nativos, amostra pessoal e exibição | Implementado e validado no perímetro sintético |
| UX-05 / OBS-03 | Gates focais preservados; ObsCost preparado | Resultado de custo pendente |
| RF-018 / UX-06 / OBS-04 | Matriz C1, registros #10A–F e este parecer | Aceite final humano pendente |

Revisão pareada: abrir diretório de evidência Visual existente; conferir cada par baseline/operacional em 1366×768 e 1920×1080, inclusive conteúdo completo quando capturado. Examinar hierarquia, identidade, escalas, legibilidade, densidade, navegação, estados, drill-down e diferenças documentadas. Não exigir contagens idênticas: a baseline é fixture de 35 dias; recorte operacional materializado é de um dia. Registrar desvios aceitos e pendências reais. Não refazer as 40 capturas sem mudança de apresentação. Não alterar a distribuição apenas por revisão documental.

Dependências: #2 qualidade das heurísticas/dicionários (34/35 inconclusivas no corpus de engenharia não representativo); #8 inventário, preferência e relevância de grupos; #9 multicanal; #18/#19 Outlook e agendas; #1 IA opcional; #20/#12 coleta, cobertura, atualização real e desempenho em jornada. Comparações sem cobertura independente continuam indisponíveis. Limitação semântica não é defeito de reporting. Não antecipar implementação concorrente. Após decisão explícita de aceite, encerrar #10 conforme checklist e iniciar #2, sem reabrir #5/#11. Novo pacote já validado pessoalmente: não transferir sem aprovação TI específica. REAL-02 NO-GO.
