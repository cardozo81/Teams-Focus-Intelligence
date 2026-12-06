# TFI — Onda 6B | Agenda analítica e inteligência ocupacional

Em 05/12/2026, o responsável autorizou a entrega sintética na main com escritor exclusivo. A base é **db220bcdb65d2c75a090c56287c780860e86ce99**, árvore **115adfdcb3929e1b3cc42f753c7a3927b8a6ac13**. A revisão multicanal dessa base tem aceite visual humano. O gate técnico humano da Agenda 6B foi concluído; o aceite visual subjetivo próprio permanece sem evidência. **REAL-02 NO-GO.**

## Encerramento técnico humano — 06/12/2026

O responsável forneceu o resultado residual do SHA `fc9ece03091a4bef47c06335a0d5f2930ffd4b7b`, árvore `106c8ebeb63869df766a2859e03aea29902c06d1`: `TFI_6B_RESIDUAL_ENV` (5 HTMLs, Chrome 158.0.8127.108), `TFI_6B_TEARDOWN_TEST_OK cases=8`, `TFI_6B_BROWSER_OK checks=40 CSP=ok HTTP=0`, `TFI_6B_TEARDOWN_OK`, `TFI_6B_RESIDUAL_OK` e `EXIT RESIDUAL: 0`. HTML SHA-256 `8d894d62d29cceb5f4931da4f7859dbf8af4eb878cba59c7be179e1547fc938f`. O gate anterior no candidato 651baa60a2b82d4e7db0fabedb5e951ff5e0063f registrou 44 verificações do motor; a falha de limpeza do Chrome e a asserção incorreta do fallback foram corrigidas no hotfix. Não repetir esses gates.

| Ocorrências | Motor P50 / P95 (ms), 12 aquecimentos / 60 amostras | Chrome P50 / P95 (ms), 6 aquecimentos / 20 amostras |
|---:|---:|---:|
| 34 | 0,3315 / 0,5509 | 14,1 / 20,3 |
| 120 | 0,5537 / 0,9215 | 14,9 / 19,9 |
| 400 | 1,6387 / 3,0827 | 20,4 / 28,3 |

Gate técnico humano concluído no perímetro sintético. Aceite visual subjetivo específico 6B não reportado. #19 aberta: recorrência geral, correlação com mensagens persistidas, avaliação independente, tecnologia assistiva, escala e fontes reais. REAL-02 NO-GO.

## Arquitetura e limites

O TFI preserva as 13 visões e o menu unificado. **Agenda e ocupação**, no domínio Agenda, usa os ativos e componentes locais de TFI.Reporting. Outlook Agenda e Teams Agenda são superfícies observadas. Calendário compartilhado e independente são proveniências. A análise identifica canonicamente cada ocorrência no snapshot e a conta uma vez. As duas superfícies podem mostrar a mesma ocorrência. A agenda, as notificações, as mensagens e as evidências de IA conservam seus denominadores.

**Get-TfiCalendarInsights** anexa **Analysis** ao contrato anterior, com [estrutura de apresentação versionada](../../contracts/calendar/analysis-v1/README.md). Conserva os indicadores de origem. O publicador normal inclui o JSON inerte, JavaScript e CSS locais com CSP por hashes. A projeção traz segundos Unix, limites já resolvidos de dia/hora/expediente em São Paulo e atributos categóricos mínimos. Alterações do painel são gravadas no estado da aba para F5. A aquisição, a classificação, os cursores, o banco e o livro de IA continuam a operar nos mesmos contratos. O texto original, as chaves persistidas, os identificadores de pessoas e as credenciais ficam fora da projeção.

O sweep trabalha com pontos UTC agrupados e intervalo **[início, fim)**. A duração bruta soma os segundos elegíveis recortados. A ocupação única é a união. Sobreposição conta a duração com simultaneidade maior ou igual a dois. Sobrecarga é bruto menos único, contabilizada à parte. Reunião, foco e recorrência têm interseções possíveis. A série que cruza a meia-noite conserva a ocorrência, com segmentos de exibição em cada dia. Média e mediana usam as durações recortadas dos compromissos vigentes selecionados. A semana começa na segunda-feira.

Na jornada, o percentual do recorte divide o único selecionado dentro da jornada pelos segundos válidos de expediente. O percentual e o livre globais usam todos os elegíveis dentro da jornada, inclusive os ocultos pelo filtro. Blocos se encerram no horário de intervalo e à meia-noite. A presença de conflito de representação, fonte incompleta ou desconhecidos impeditivos mantém percentuais e livre não aferidos. Jornada zero com cobertura completa é não aplicável. Dias fora da janela publicada aparecem como não observados. Ajustes locais aceitam até quatro intervalos de jornada ordenados, dias úteis, feriados dentro da janela, provisórios, um limiar de janela longa e três limites crescentes para quatro faixas de fragmentação. Pode-se restaurar a configuração publicada. Tempo agendado não mede presença, trabalho realizado ou produtividade.

## Recorrências controladas

**TFI.Calendar.Plans/1.0** suporta regras diárias, semanais com vários dias, mensais pelo dia do mês ou último dia, e mensais por posição ordinal (primeira a quinta ou última ocorrência do dia da semana). Usa intervalo de 1 a 31, começo inclusivo e fim por data inclusiva, contagem de âncoras válidas até 2.048 ou ambos. Quando ambos existem, prevalece o primeiro limite atingido. Uma data inexistente no mês é pulada sem consumir contagem. O cancelamento e o reagendamento preservam a âncora original e consomem sua posição. Regras sem fim obedecem ao horizonte publicado. Seleciona-se a maior versão da série. Uma substituição por observação exige uma chave explícita verificada antes da projeção. O catálogo entregue é independente das séries já observadas. A coexistência com revisões observadas foi contrastada com fixtures de precedência e mantém as entradas originais da Onda 4B.

Limites: 16 regras por catálogo, 32 exceções por versão, 3.660 dias de busca por série, 31 dias de publicação e 512 linhas projetadas. Frequências e parâmetros fora do catálogo ou âncoras inválidas são recusados. Horários ambíguos ou inexistentes nas transições do fuso são omitidos e sinalizados. A série e a âncora interna servem à expansão, e a apresentação usa um ordinal local. O catálogo não implementa recorrência genérica de RFC 5545/Graph nem correspondência automática com revisões. A prévia fica em seção própria e não contribui para eventos, ocupação, notificações, alertas, cursores, classificação ou chamadas de IA.

## Matriz do candidato

| Critério | Resultado de engenharia e limite |
| --- | --- |
| CAL-E01 | Grade dia e semana, mês com abertura do dia, faixa de dia inteiro, faixas simultâneas, estados de cobertura, detalhe por teclado e lista acessível. A grade tem um teto de 160 faixas, com lista paginada para volumes acima desse teto. |
| CAL-E02 | Intervalo parametrizável em segundos, recortes por dia/semana/mês/janela e filtros combinados. Testes independentes preservam identidade no cruzamento de meia-noite e a reconciliação com o snapshot. |
| CAL-E03 | Bruto, união, conflito, sobrecarga, pico, distribuição por multiplicidade e faixas de sobreposição. Dupla 120/90/30 min e tripla 150/90/45 min, com 60 min de sobrecarga e pico 3. |
| CAL-E04 | Quatro famílias de regras controladas, limites, versões, exceções, âncoras explícitas e projeção independente. Recorrência arbitrária e fontes reais seguem residuais. |
| CAL-E05 | Dentro/fora, percentual selecionado e disponibilidade global com cobertura válida. Maior bloco, número de blocos, faixas e janelas longas. O filtro temático preserva o livre global. |
| CAL-E06 | Séries/ocorrências/exceções no recorte, histórico e estoque, comparação recorrentes/avulsos com interseção e tendência diária. Semanas e meses mostram separadamente minutos únicos, parcela no recorte e dias com cobertura parcial. |
| CAL-E07 | Composição por dimensões observadas, contagem, bruto e único por grupo, acesso ao recorte por seleção na composição e atribuição de superfície explícita. |
| CAL-E08 | 13 visões integradas, F5, teclado, largura de 390 px e Chrome sobre o HTML produzido, com CSP e zero HTTP. Aceite humano e avaliação dedicada com tecnologia assistiva pendentes. |
| CAL-E09 | Preferências locais validadas e reversíveis, jornada publicada como padrão, contraste de provisórios e parâmetros de fragmentação. |
| CAL-E10 | Gate focal em PowerShell Desktop, Node e Chrome com 31 dias em três volumetrias. Os resultados abrangem os contrastes sintéticos executados. |

## Reconciliação

| Universo | Valores |
| --- | --- |
| 07/12/2026 até antes de 14/12/2026 | 840 min brutos, 810 únicos, 30 de conflito, 390 dentro e 420 fora da jornada de 2.400 min. Cobertura parcial. Percentual e livre não aferidos. |
| Dia 07/12/2026 | 120 min brutos, 90 únicos e 30 de conflito. |
| Calendário independente em 10/12/2026, cobertura controlada completa | 60 min dentro de 480 min de jornada, 12,5% de ocupação e 420 min livres teóricos. |
| Histórico da janela original | 34 observações, 33 entregas, 22 revisões, 15 ocorrências vigentes e 9 notificações. O corpus de regras traz oito projeções separadas. |
| Evidências preservadas de comunicação e IA | 8 observações de Teams e 43 mensagens de Outlook vigentes. 38 tentativas simuladas de IA, 16 evidências validadas, 22 abstenções e 24 partições de avaliação. |

A Onda 5 teve 45 verificações humanas, **WAVE05_OK** e saída 0 no SHA **01599dd1123ec30ad39ae6ae29e90534a6617dfb**, árvore **4ca7fdbf574a1b896534738d87b073bce83706d5**. Foram recuperados **WAVE05_RESULT** e **RELATORIO_ACEITE**. O log recebido não inclui **WAVE05_ENV**. Os HTML anteriores foram preservados, com a [evidência visual da revisão multicanal](TFI-UX-MULTICANAL.md) registrada no seu próprio escopo. A execução de engenharia 6B não repetiu os gates 4B, 5 ou o gate focal antigo de UX.

## Evidências de engenharia

- Em 05/12/2026, o gate focal executado sobre o delta em desenvolvimento passou com 29 verificações em PowerShell, 29 em Node e 29 no Chrome, saída 0. Ambiente Windows 10.0.26300.0, Windows PowerShell Desktop 5.1.26100.9818 x64, SQLite WindowsNative, Node 24.17.0 e Chrome 158.0.8127.108. Os marcadores foram TFI_6B_ENV, TFI_6B_ENGINE_OK, TFI_6B_BROWSER_OK, TFI_6B_OK e RELATORIO_ACEITE. O Chrome confirmou CSP e zero HTTP.
- Em 06/12/2026, a retomada preservou o checkout e verificou apenas os limites e os comportamentos afetados depois da última execução. TFI_6B_DELTA_PS_OK registrou cinco scripts no parser e quatro contrastes focais. TFI_6B_DELTA_EQUIVALENCE_OK registrou 15 comparações entre o recálculo JavaScript e a apresentação canônica PowerShell no HTML de retorno, incluindo sete dias, 168 faixas horárias e os agregados por jornada, reunião, foco e recorrência.
- TFI_6B_DELTA_DOM_OK passou com 32 verificações em Node sobre os ativos presentes no HTML final, incluindo as 15 comparações canônicas, CSP por hashes, concentração entre semanas e meses, jornada completa, faixas válidas e inválidas e restauração do estado serializado. O ensaio usou DOM simulado. Na retomada, a automação de navegador não completou a navegação pelo Chrome local. Assim, o Chrome de 05/12 permanece a evidência de navegação real, teclado, largura e F5. A confirmação dos últimos ajustes em navegador real integra o gate humano.
- O SHA-256 do HTML operacional final e da cópia da prévia é **871c7d0771458395c8f3eb00edaae7457861d5b1c1aa20e7c6fd098a47c02511**. O HTML anterior e a revisão visual aprovada conservaram seus hashes.

### Desempenho focal reutilizado de 05/12/2026

Volumetria sintética de 31 dias em Windows. São 12 aquecimentos e 60 amostras por cenário em Node, e seis aquecimentos mais 20 amostras no Chrome. No Chrome, a medição combina troca de filtro, recálculo, atualização do DOM e layout síncrono.

| Ocorrências | Node P50 / P95 (ms) | Chrome P50 / P95 (ms) | Tempo acumulado de tarefas Chrome (s) | Heap JS após ensaio Chrome (MiB) |
| ---: | ---: | ---: | ---: | ---: |
| 34 | 0,30 / 0,69 | 13,2 / 22,5 | 0,486 | 4,46 |
| 120 | 0,54 / 0,90 | 18,0 / 23,0 | 0,652 | 6,00 |
| 400 | 1,32 / 2,01 | 46,8 / 63,4 | 1,495 | 8,00 |

O tempo de CPU de Node, somando usuário e sistema na rodada medida, foi 63, 77 e 94 ms. O heap é uma leitura final da sessão e varia com a coleta de memória. A amostra não mede aquisição, consumo do processo Chrome completo ou SLA de produção.

## Execução e inspeção visual

O procedimento focal **tests/engineering/Test-TfiWave06B.ps1** pede o nome do laboratório sintético 1.4 já aprovado. Na execução humana, informar **-ExpectedSha** e **-ExpectedTree** correspondentes à publicação, e verificar workspace limpo após fast-forward. Usar Windows PowerShell Desktop 5.1 x64, SQLite WindowsNative, Node com WebSocket embutido e Chrome local. Os marcadores são **TFI_6B_ENV**, **TFI_6B_ENGINE_OK**, **TFI_6B_BROWSER_OK**, **TFI_6B_OK** e **RELATORIO_ACEITE**. O último aponta para **multichannel-6b.html**, produzido na pasta protegida do laboratório. A data de geração pode alterar o SHA-256 de novas materializações.

1. Abrir o HTML apontado pelo gate e selecionar **Agenda e ocupação**. Conferir a janela, os totais e a mensagem de cobertura parcial.
2. Navegar entre semana, dia e mês, abrir 07/12 e um detalhe por teclado, fechar o detalhe e confirmar o retorno de foco.
3. Combinar finalidade com origem ou superfície. Aplicar um intervalo com segundos, conferir os cartões e a lista e pressionar F5 para restaurar o recorte.
4. Selecionar um ajuste na jornada e restaurar o padrão. Conferir a seção separada de projeções e a leitura a 390 px.

## Residuais, operação e retorno

Conservar a publicação aprovada anterior como referência de retorno. Pode-se abrir o HTML anterior ou executar o publicador do commit base em modo de leitura sobre o mesmo laboratório compatível. As preferências locais também têm restauração no painel. Nenhum downgrade de SQLite é necessário.

#19 permanece canônica e aberta. Os critérios CAL-01/03/06 reais, correlação com chaves de mensagens persistidas e associações contextuais, recorrência geral, validação independente e volumetria corporativa exigem evidências próprias. A #6 permanece incorporada à #19. #10 segue encerrada. #1, #9, #18, #12 e #20 preservam seu escopo. Próximo lote recomendado é 6C para pendências, demandas e agrupamento da comunicação. 6D, 6E e 6F seguem como propostas no [roadmap](../project/ROADMAP.md).

## Gate residual de Chrome — 06/12/2026

A execução humana em 651baa60a2b82d4e7db0fabedb5e951ff5e0063f, árvore fdc31555fb36bfa9f68cdbbf93735d6e8b65ce7c, confirmou identidade, parser de cinco scripts, a etapa PowerShell e TFI_6B_ENGINE_OK checks=44. No Node, o P95 informado para 34, 120 e 400 ocorrências foi de 0,551 ms, 0,922 ms e 3,083 ms. O gate saiu com código 1 por EBUSY no lockfile do perfil temporário durante a limpeza. O trecho humano não contém TFI_6B_BROWSER_OK.

O executor solicita Browser.close pelo canal local da instância que abriu. Aguarda seu evento de saída e, se necessário, sinaliza apenas o processo filho do teste e volta a aguardar por prazo limitado. Depois da saída, a remoção revalida o diretório temporário e sua identidade e tenta novamente apenas para bloqueios transitórios. Se o encerramento não for confirmado, mantém o perfil e informa a fase da falha. Uma falha anterior permanece como exceção principal. TFI_6B_BROWSER_OK e TFI_6B_TEARDOWN_OK são emitidos depois da limpeza.

A primeira execução de engenharia do residual revelou uma asserção incorreta no fallback. Os 840 minutos brutos ficam nos cartões secundários, enquanto 810 minutos únicos e 30 de conflito ficam nos principais. A asserção foi corrigida no teste, preservando os três valores e a condição de cobertura. O relatório e o runtime mantiveram seus bytes. A execução seguinte produziu TFI_6B_BROWSER_OK checks=40 CSP=ok HTTP=0 e TFI_6B_TEARDOWN_OK, saída 0 em Chrome 158.0.8127.108. O P95 de recálculo e layout nesse ensaio Chrome foi 16,0 ms, 19,0 ms e 68,8 ms. Os contrastes focais isolados cobrem saída retardada, bloqueio transitório e persistente, falha permanente, prazo de encerramento, preservação da exceção original e identidade do perfil.

Para o aceite humano, usar **Test-TfiWave06BResidual.ps1** com o SHA e a árvore publicados do hotfix, checkout limpo e o laboratório já usado. O script confere o pai direto e a árvore do candidato, a lista fechada de arquivos alterados, o parser do próprio gate, os hashes dos cinco HTMLs e os ativos de reporting correspondentes ao candidato. Executa somente os contrastes de limpeza e a etapa Chrome. O marcador **TFI_6B_RESIDUAL_OK** confirma ambas as etapas. **RELATORIO_ACEITE** aponta para o mesmo multichannel-6b.html preservado da execução interrompida, SHA-256 **8d894d62d29cceb5f4931da4f7859dbf8af4eb878cba59c7be179e1547fc938f**. O procedimento original permanece como registro da execução completa. Aceite humano residual pendente. REAL-02 NO-GO.
