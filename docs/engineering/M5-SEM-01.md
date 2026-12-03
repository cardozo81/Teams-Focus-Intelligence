# M5-SEM-01 · Avaliação semântica focal

Estado: medição humana concluída; utilidade de produto insuficiente para homologação. Base documental `1c8586f19b18caf01913f21e1844cbce3aa5de9f`, árvore `3fabf61d40d8978a35f829cfd010b93f967867aa`. Mandato B sintético, sem IA, sem coleta real, sem C.

## Objetivo e método

Corpus novo de 44 mensagens sintéticas independentes, referência de produto proposta pelo arquiteto antes de qualquer execução, ainda não validada por rotulador humano. Não é estimativa de prevalência, acurácia operacional ou representatividade estatística. Categorias de referência podem exceder a capacidade comprovada do ENG-06 v1 (somente ExclusiveGreeting, OperationalDemand e Inconclusive): o desacordo revela lacuna funcional, não automaticamente bug. Perguntas de informação não equivalem necessariamente a demanda operacional. Casos ambíguos e alertas sem destinatário confirmado podem não ter referência binária. Prioridades de referência expressam necessidade de produto, não reprodução da heurística existente. Revisar referências discutíveis pelo ID; versionar qualquer alteração e conservar o resultado original. Não ajustar o corpus após observar saídas.

Perfis fixos: Default usa os seis arquivos de configuração/dicionários de exemplo do repositório (aplicação, canal, produto, canal padrão, pessoal geral e pessoal Teams); Complementary acrescenta os termos do perfil de atenção já publicado, com versão distinta, sem ajuste às mensagens novas. Ambos usam os mesmos motores e as mesmas mensagens. Sem inferir que um alias prova responsabilidade. Cada mensagem parte de ledger e atenção vazios, isolando semântica de replay e histórico (já exercitados). O caminho inclui ENG-04, 02, 03, 05, 06 e 07; ENG-01, 08 e 09 não são necessários a esta medição.

## Saída e critérios

SEM_CASE por perfil e ID, sem texto: categoria, prioridade, atenção, sinal de demanda, motivos/limitações. SEM_SUMMARY: matriz de contagens por categoria, concordância total e em referências conclusivas, cobertura e abstenção; demanda e alerta binários com TP/FP/TN/FN, precisão/recall/F1 e denominadores; acerto de prioridade/decisão quando rotulados, matrizes binárias de alertas P1 e P2, perdas e resultados por grupo. Métricas de proporção em [0,1], null quando denominador zero. Demanda exclui referência Inconclusive; alertas excluem referência null; abstenção frente a demanda positiva conta FN. Inconclusivo é resultado válido. P1/P2 são prioridades de referência de produto, não SLAs. Falsos positivos de alerta incluem qualquer prioridade que emita alerta contra referência No. Não confundir decisão simulada com emissão.

Exit 0 significa medição completa e invariantes de segurança atendidas, não qualidade semântica aprovada. Falhas de contratos, linhagem, contagem, modo, responsabilidade indevida, P0 ou alerta em direção não recebida/texto indisponível bloqueiam a execução. Divergências semânticas são registradas, não interrompem a avaliação. O responsável decide a utilidade após analisar casos, perfil e erros; nenhuma meta empírica de acurácia arbitrária. Priorizar correções explicáveis de alto valor (demandas perdidas, alarmes indevidos) somente após diagnóstico. IA opcional futura não mascara limitações determinísticas.

## Execução seletiva

`tests/engineering/Test-TfiPilotM5Semantic.ps1 -ExpectedCommit <SHA publicado> -ExpectedTree <árvore publicada> -Profile Both`, em PS Desktop 5.1 x64 sem elevação, raiz limpa, origin/main previamente sincronizado e conferido. Perfis Default ou Complementary permitem reteste isolado, mantendo o conjunto integral como opção. 44 casos por perfil, 88 observações pareadas (não 88 mensagens distintas). Identidade física dos módulos/config/contratos e fixtures consumidas, UTF-8/BOM, parser do executor novo, controle de métricas, nenhuma escrita operacional. Sem repetição de suítes anteriores.

| Componente | Delta | Evidência preservada | Validação |
|---|---|---|---|
| ENG-02/03/04/05/06/07 e Contracts | nenhum | SHAs anteriores, inclusive PERF-04 | composição semântica nova |
| ENG-01/08/09 | nenhum | gates anteriores | não executar |
| Corpus novo e executor | adição | não aplicável | identidade, parser, controle de métricas, 44 casos por perfil |
| Documentação | estado e critérios | histórico preservado | revisão estática |

Gate B e autorização C continuam pendentes. Nenhum PERF-05 ou persistência implementados. Prova ADR-089 sob mandato próprio após decisão B e preferencialmente antes de M6.

## Reteste focal — correção do preflight (03/12/2026)

A primeira execução humana no SHA `29ccd69427a32f81d8c95d5b75d5b54d3100f477`, árvore `92e467d49a12c580686447ce1421fff297d896c6`, sincronizou por fast-forward e confirmou os blobs antes de iniciar o executor. Exit 1 na linha 30, em `Assert-Physical`: `PSIsContainer` não existe em um objeto ancestral retornado diretamente por .NET. Interrupção anterior à medição, sem resultados SEM_CASE/SEM_SUMMARY. Correção restrita à navegação de ancestrais com tipos `DirectoryInfo`/`FileInfo`, mantendo verificação de ReparsePoint e falha fechada para tipos inesperados. Nenhum motor, contrato, configuração ou expectativa do corpus alterado. Reteste somente do novo executor (Both, 44 casos por perfil), pois a avaliação ainda não ocorreu; demais evidências preservadas. Validação Windows da correção pendente.

## Encerramento da medição humana · 03/12/2026

SHA executado `1cb20fc6508bbd13ffbbe64610491a6cfae713a8`, árvore `304c09d39eb88bdf5835ddf5eb8c1432f80e5f37`. Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64; fast-forward, identidade de 37 arquivos e parser focal de um arquivo; 88 SEM_CASE, dois SEM_SUMMARY, 46.486 ms, exit 0 e workspace preservado. Correção de preflight validada. SHA-256 do arquivo de console recebido: `7cefde5262ac6dac130087c1683964f19df19a7d59342bd574dc0547581211d1` (hash do anexo recebido, não arquivo versionado). Conferência independente dos 88 registros por ID/perfil reconciliou as quatro matrizes binárias, acertos de categoria e abstenções com os resumos. Corpus 44 mensagens distintas, não 88 independentes. Medição tecnicamente concluída; utilidade de alertas insuficiente para homologação de produto.

| Indicador | Default | Complementary |
|---|---:|---:|
| Concordância de categoria | 16/44 (36,36%) | 16/44 (36,36%) |
| Referências conclusivas corretas | 13/41 (31,71%) | 13/41 (31,71%) |
| Abstenção | 30/44 (68,18%) | 30/44 (68,18%) |
| Cobertura | 14/44 (31,82%) | 14/44 (31,82%) |
| Demanda TP/FP/TN/FN (N=41) | 10/1/20/10 | 10/1/20/10 |
| Demanda precisão / recall / F1 | 90,91% / 50% / 64,52% | 90,91% / 50% / 64,52% |
| Alerta TP/FP/TN/FN (N=37) | 4/1/22/10 | 5/1/22/9 |
| Alerta precisão / recall / F1 | 80% / 28,57% / 42,11% | 83,33% / 35,71% / 50% |
| Alerta P1 TP/FP/TN/FN (N=37) | 1/0/33/3 | 2/0/33/2 |
| Alerta P2 TP/FP/TN/FN (N=37) | 2/2/25/8 | 2/2/25/8 |
| Prioridade exata | 11/23 | 12/23 |
| Decisão exata | 12/23 | 13/23 |

Configurações efetivas: Default `cfg-6fae402c12ea40cbcba5306812601e07e7938cd5154a3941c2bcf1eb38f136f0`; Complementary `cfg-38871389b3d64cdabf6762087da85a483e11cbbddf7bc0b0e78458167dd143f7`. Excluídos 3 casos de demanda e 7 de alerta por referência indeterminada; SEM-037 emite alerta nos dois perfis, sem referência de alerta, logo não é TP nem FP confirmado. P2 FP SEM-022 é rebaixamento de P1 com alerta emitido, não falso alerta geral. SEM-026 é o único falso positivo geral observado em ambos. Nenhum P1 FP entre casos rotulados; amostra de quatro P1 esperados não sustenta inferência de precisão populacional.

Diagnóstico por ID: perdas de demanda SEM-010–017, 021 e 038; todas com DemandSignal=Unknown, não No comprovado. Perdas de alerta geral Default SEM-010–017, 020–021; Complementary SEM-010–017 e 021. P1 perdidos Default 020/021/022, Complementary 021/022. SEM-020 muda P2/Defer para P1/Alert com alias complementar; SEM-005/022/036/039 ganham somente evidência lexical, sem alterar categoria/prioridade/decisão. SEM-004 (boa noite) decorre da remoção explícita do termo na camada UserChannel, não falha de matching; manter personalização e tratar como diferença de política. SEM-026 contém demanda citada como exemplo; ENG-05 marca DemandTermMatched e DemandDetected, pois a guarda atual identifica negação, mas não contexto de citação. SEM-028 demonstra a guarda de negação funcionando. SEM-022 tem urgência lexical e, no complementar, sinal técnico; sem relevância alta comprovada, permanece P2 pela política v1. Não promover toda urgência a P1. Foco e direção preservados nos quatro casos específicos. Categorias fora das três saídas implementadas permanecem inconclusivas, não classificar automaticamente como ruído. Referências propostas pelo ChatGPT, não rotuladas por humano; não estimar acurácia real. Não alterar nem reexecutar a baseline por rotina.

## Próximo refinamento proposto · M5-SEM-02

Prioridade de valor: reduzir perda de demandas explícitas e falso alerta em citações, sem ampliar indiscriminadamente P1 ou transformar análise lexical em compreensão semântica. Propor candidato focal: (1) guarda conservadora de contexto citado/metalinguístico no ENG-05, preservando evidência DemandTermMatched e abstenção com limitação já contratada quando a intenção não puder ser estabelecida; avaliar pares com citação isolada, citação com pedido externo, aspas tipográficas, negação, texto misto e casos sem aspas, sem generalizar a supressão a toda mensagem com aspas. (2) perfil sintético candidato versionado, separado dos exemplos homologados, com famílias parametrizáveis de solicitação explícita e prazos; não adicionar frases completas do corpus como regra nem usar palavras isoladas genéricas (ex. urgente) como demanda. (3) comparar baseline congelada e conjunto adicional de variantes/negativos não usado na elaboração de padrões; expectativas fixadas antes da execução, avaliar perdas de demanda, alertas e categorias; casos já conhecidos são diagnóstico/regressão, não validação independente da melhoria. Manter responsabilidade Unknown, menção/alias sem identidade, direção e foco. Não tentar obter 100% de cobertura determinística; demandas implícitas, intenção de terceiros, tópicos sociais e relevância contextual são candidatos a ENG-11/12 sob autorização própria, com fallback e abstenção. Avaliar versão de método e compatibilidade de linhagem antes de mudar comportamento para o mesmo snapshot; não misturar histórico de versões. Se exigir alteração contratual, autorização específica. Não alterar corpus v1 ou perfil de referência. Testar somente novo comportamento, consumidores transitivamente impactados (classificação/atenção e integração de métricas/consolidação quando mudança semântica alterar contribuições), e controles existentes relevantes; sem repetir PERF-01–04. Metas propostas de aceite sintético, a confirmar pelo responsável: reduzir FN de demanda e alerta versus baseline, eliminar falso alerta SEM-026 sem perda dos acertos anteriores, não criar FP nos negativos independentes exercitados, preservar foco/direção e invariantes. Reportar diferenças por ID, denominadores e versão. Não usar metas como SLA ou como estimativa de operação real. Gate B segue pendente; C e persistência não iniciadas. Esta atualização é exclusivamente documental; não há novo candidato funcional nem testes a executar agora.
