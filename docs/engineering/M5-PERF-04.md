# M5-PERF-04 · perfil de atenção e candidato incremental

A base técnica validada é `924a2248bd385ef2f225ea4f87ab91bd0e67622f`, árvore `9ac601c195ea9dcf27a48a086a87a618a9446e47`. O arquivo `TFI.Attention.Perf03.psm1` reproduz o blob `8ea18c2d9c4ae38ff77fc0283e4e85b20131adca` do ENG-07 nessa base. O gate compara essa identidade contra a base e confere bytes físicos, ancestralidade, origem, branch, caminho, codificação e parser. [Autorização e evidências anteriores](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/11#issuecomment-7378862908).

## Matriz de impacto e seleção

| Arquivo | Componente e função | Comportamento, dependências diretas e transitivas | Casos novos e existentes selecionados | Evidência anterior preservada |
|---|---|---|---|---|
| `src/modules/TFI.Attention/TFI.Attention.Perf03.psm1` | ENG-07, oráculo isolado | Mesma implementação da base. Importação por caminho explícito e Contracts v1 com catálogo físico | Identidade do blob, parser e perfil emparelhado | Suíte histórica do oráculo no SHA PERF-03 |
| `tests/engineering/Perf04.Fixtures.ps1`, `Measure-TfiM5Perf04Profile.ps1` | Diagnóstico sintético | Produção por Configuration, Normalization, Integrity, MessageAnalysis e Classification. Usa ENG-07 do PERF-03, ENG-08 e ENG-09 para medir consumidores. Fixtures de contratos, perfil de atenção, políticas e dicionários fixados pela árvore | Controles pareados sem escrita, atenção vazia e com prefixo, parse e serialização, validação isolada e custo de atualizar somente o instante de geração | 151 casos PERF-03, capacidade, campanhas de desempenho anteriores e resultados de cada motor |
| `tests/engineering/Test-TfiPilotM5Perf04.ps1` | Infraestrutura do gate | Executa filhos em Desktop 5.1 de 64 bits e confere escopo, identidade, caminho físico, codificação e parser | Preflight e etapa Profile | Executores anteriores e o gate de regressão M9 |

Os casos preservados mantêm o SHA de origem. A seleção será ampliada somente para o delta que alcançar o ENG-07 e seus consumidores. O perfil emparelha a mesma entrada de revisão sem baseline, que retorna inconclusiva sem serializar estado novo. A diferença com e sem prefixo inclui leitura do JSON fornecido em memória, desserialização, validações históricas e criação de cabeças. O parser, serializador e contrato isolados fornecem escalas de referência. Os custos desses ensaios não são parcelas aditivas. O ENG-09 compara duas consultas quentes do mesmo estado com instante fixo e alterado.
