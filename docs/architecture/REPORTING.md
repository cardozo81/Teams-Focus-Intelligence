# ENG-13 · Diretrizes de relatórios interativos

## #10 — Onda de reporting autorizada, primeiro delta UX/OBS (04/12/2026)

Responsável aprovou recomendações e avanço sequencial. REAL-02 suspenso pelo Entra; #20/#12 abertas. Iniciar #10 em ambiente pessoal, escritor único ChatGPT/GitHub, sem Codex ou coleta real. Primeira fatia responde ao ensaio corporativo: no dia atual sem dados o relatório explica ausência sem inferir zero, explicita coleta real desabilitada, oferece preset Período disponível (só datas, preserva outros filtros e atualização), escala série por dias civis do intervalo inclusive, sem conectar lacunas. Não mudar datas fictícias, classificação, indicadores canônicos, contratos, baseline original ou pacote corporativo aprovado. Operação distingue idade da pendência de duração de processamento, identifica fonte/IA e explicita CPU/RAM/duração ainda indisponíveis. OBS-01 inventariado: Frontier.Backlog e DelayMs (idade da pendência mais antiga em projection_work, zero sem pendência); Diagnostics.DatabaseBytes/WalBytes, Provider/Version/Journal/Schema e AdmissionBlocked/RecoveryBlocked; Times de ocorrência, observação, processamento e transição; SnapshotUtc. São medidas da instância/snapshot, não desempenho de mensagens reais. CPU/RAM e duração por ciclo não chegam ao modelo; não fabricar nem reaproveitar benchmark. OBS-02 ainda requer instrumentação local controlada e amostragem com unidade/janela, sem telemetria externa.

Candidato #10A: cinco assets de apresentação, ajuste de teste C1Fix e novo teste focal de calendário/ausência. 14 asserções puras executadas em V8 pelo ChatGPT sobre o código candidato e sintaxe JS conferida por compilação de Function; não equivale a execução do arquivo Node ou navegador Windows. Teste focal `node tests/engineering/Test-TfiReportPeriod.js`; validação browser das novas asserções com fixture C1Fix e refresh do novo preset pendentes; preservar resultados históricos, não repetir M6/M7/M8/M9 integralmente. A comparação pareada 10 visões nas duas resoluções e auditoria WCAG ainda pendentes, baseline não renderizada nesta atividade. Não fechar #10 nem declarar fidelidade visual/observabilidade completa. Próxima etapa: teste focal no ambiente pessoal e evolução OBS-02, avaliação visual e acessibilidade antes de qualquer novo pacote corporativo. O candidato sintético já distribuído continua inalterado; a atualização não é automática.

## Candidato operacional C1

ENG-10 reúne páginas da mesma geração e fornece o modelo versionado. ENG-13 usa os componentes rastreados da baseline e consome esse modelo, com geração HTML local a partir da porta SQLite somente leitura. [Modelo e operação](../engineering/TFI-PILOT-001-C1-OPERACAO.md) · [Matriz](../design/baselines/TFI-UX-BASELINE-001/TRACEABILITY-MATRIX.md).

## Autorização de implementação C1 — 03/12/2026

M6/M7A/M7B autorizados no perímetro sintético, com consumo da porta PERSIST-02, baseline obrigatória TFI-UX-BASELINE-001 (#10) e dez visões, conforme [Mandato C1](../engineering/TFI-PILOT-001-C1.md). M8/M9 e coleta real permanecem não autorizados. As diretrizes abaixo preservam o histórico; esta seção estabelece a decisão vigente.

TFI-RF-018, ADR-084 e [issue #5](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/5). Especificação de produto; não constitui implementação, homologação ou autorização de início da entrega C.

## Objetivo e fronteiras

Relatórios locais de Business Intelligence, com qualidade visual e funcional apropriada à diretoria. ENG-13 recebe indicadores consolidados e insights autorizados, preserva origem, período, unidade, metodologia, denominador, cobertura, versões e última atualização. Distinguir histórico, estoque vigente, entregas, duplicatas, edições e exclusões. Não recalcular regras de classificação no HTML/JavaScript. Não inferir produtividade ou tempo perdido a partir do volume de comunicação.

Separar modelo de apresentação, componentes, estilos, interação, templates, renderização e atualização. Preferir HTML/CSS/JavaScript local em pt-BR, responsivo, sem dependência obrigatória de plataformas comerciais. Bibliotecas locais com versão fixa apenas após avaliar licença, segurança, manutenção e compatibilidade. Sem CDN, telemetria, chamadas externas, texto original, aliases livres ou dados pessoais reais. IA opcional e desligada por padrão. Gravação somente em raiz própria autorizada.

## Experiência e gráficos

| Visão | Pergunta analítica | Elementos candidatos |
|---|---|---|
| Executiva | Qual o volume, composição, tendência e limite da evidência? | Cards com denominadores, barras, séries temporais e observações sustentadas |
| Analítica | Em que período/categoria se concentram os sinais? | Filtros coordenados, séries, barras empilhadas, heatmap quando houver granularidade, tabelas ordenáveis |
| Operacional | A fonte e a atualização estão disponíveis? | Estado, última atualização, versão e erros sanitizados |
| Qualidade/governança | Como os totais são reconciliados e quais lacunas existem? | Reconciliação por unidades compatíveis, cobertura, duplicatas, revisões e limitações |

Escolher gráficos pela utilidade, não pela quantidade. Avaliar Pareto, waterfall e matrizes apenas com metodologia demonstrada. Aplicar identidade visual consistente, tipografia hierárquica, cores semânticas, contraste, espaçamento, ícones funcionais e formatação brasileira. Evitar 3D, escalas enganosas, percentuais sem denominador, animações e métricas de vaidade. Priorizar um tema bem executado antes de variantes.

## Interatividade e aceite

- Filtros por período e dimensões disponíveis (categoria, direção, tipo de conversação, prioridade, origem); filtros ativos explícitos, reset, atualização coordenada, tooltips, ordenação e navegação entre visões.
- Drill-down somente agregado em dados derivados autorizados; pesquisa e exportação apenas se aprovadas, sem acesso a conteúdo original.
- Comparar períodos e versões compatíveis; recalcular apenas agregações de apresentação permitidas, reconciliáveis com numeradores e denominadores fornecidos pelos motores. Desconhecidos, lacunas, denominador zero e cobertura parcial não viram zero observado.
- Distinguir dados sintéticos, atualização periódica e tempo real. Evolução para relatórios diários, semanais e mensais condicionada à disponibilidade, cobertura e autorização.
- Testar filtros combinados, reset, totais, Unicode, acessibilidade, teclado, telas diferentes, estados de erro, escape por contexto e injeção. Verificar inexistência de rede externa e conteúdo original no HTML e nos dados incorporados. Homologação visual e funcional humana no candidato.

A implementação mínima será dimensionada para M7 da entrega C; a integração e o aceite humano pertencem a M8–M9. Não antecipar código, dependências ou gravação nesta etapa.

## Diretriz de produto complementar — desktop first (02/12/2026)

Conforme orientação do responsável, desktop first para o HTML, com foco inicial em Windows e navegador desktop. Resoluções de referência propostas: 1366×768 e 1920×1080, incluindo zoom e escala do SO. Sem requisito mobile first ou aplicativo móvel nesta etapa; manter reflow, teclado, contraste acessível, legibilidade e ausência de rolagem horizontal da página nos tamanhos-alvo. Tabelas extensas podem ter rolagem própria.

UX/UI/UC e gestão de produto: definir perguntas de negócio, personas, jornadas, casos de uso, critérios de aceite e prioridade essencial/adicional. Divulgação progressiva: visão executiva inicial, investigação agregada sob demanda e metodologia/qualidade. Layout com navegação lateral compacta/retrátil, filtros persistentes sem ocultar conteúdo, grid responsivo desktop, cards e áreas analíticas com espaço e hierarquia. Base neutra clara off-white, cinzas quentes e grafite, acentos pastel dessaturados azul/verde/lavanda/âmbar; reservar cores de atenção para semântica, nunca depender só de cor. Contraste WCAG 2.2 AA como meta de design a verificar. Acabamento premium é consistência, precisão, clareza, acessibilidade e utilidade; não excesso decorativo.

Intervalos de datas início/fim e presets Hoje, Ontem, Últimos 7/30 dias, semana/mês; comparação de períodos compatíveis; seleção inclusiva traduzida em janelas semiabertas com fuso explícito. Filtros coordenados entre cards, gráficos e tabelas, seleção múltipla onde sustentada, clique/legenda, drill-down agregado, ordenação, reset, contexto preservado na atualização. Cards com tendência e denominador, linhas para evolução, barras para composição/comparação, heatmap somente se granularidade suportada, reconciliação e painel de qualidade; escolha pelo valor decisório. Não inventar recortes: M4 candidato fornece janelas diárias, sem granularidade intradiária. Reuniões e correlações (issue #6) e áudio (issue #7) são futuras extensões sujeitas a autorização, sem dados reais na PoC. [Issue #5](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/5). Prototipar e validar com usuário no marco autorizado de C; não houve contratação/avaliação por especialista humano. Nenhum HTML ou dependência implementado nesta etapa.

## Datas e horas; grupos e canais; IA

Diretriz temporal solicitada pelo responsável: cada adaptador identifica semântica do timestamp, formato, cultura, precisão, fuso/offset e origem (aplicativo versus SO) por capacidade verificável; nunca interpretar data ambígua pela cultura do processo ou assumir fuso do SO para timestamp do aplicativo sem evidência. Preferir timestamp estruturado com offset/UTC; preservar desconhecido se não resolvível; distinguir ocorrência, observação, processamento e horário de reunião, sem imputação silenciosa. Normalização interna ISO 8601 UTC; regra civil por fuso configurado, padrão Windows `E. South America Standard Time` / IANA `America/Sao_Paulo`; sem offset fixo. Testar locale divergente, data ambígua, precisão, virada de dia, horário de verão histórico e horário desconhecido. HTML exibe `dd/MM/yyyy HH:mm:ss` (24h), horário de São Paulo explicitado; exemplo 02/12/2026 14:35:08. Ordenar/filtrar por timestamp UTC, não string de apresentação; intervalos de datas civis convertidos em janelas semiabertas. Não alterar contratos v1 ou coletar aplicativos reais nesta etapa.

Visão futura de grupos/canais: distinguir atividade observada, preferência declarada, necessidade sustentada e recomendação inferida; matriz relevância × volume, Pareto de demandas e tabela agregada, somente quando dimensões, cobertura e contratos suportarem. [Issue #8](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/8). Indicadores e HTML não dependem de IA; exibir estado, método e confiança individual das inferências e qualidade quando autorizadas. [Catálogo ENG-11/12](AI-TASKS-AND-PROMPTS.md).
