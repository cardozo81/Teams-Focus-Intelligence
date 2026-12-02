# ENG-13 · Diretrizes de relatórios interativos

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
