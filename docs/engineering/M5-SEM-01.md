# M5-SEM-01 · Avaliação semântica focal

Estado: candidato para execução humana Windows; sem resultado medido, sem aprovação de utilidade. Base documental `1c8586f19b18caf01913f21e1844cbce3aa5de9f`, árvore `3fabf61d40d8978a35f829cfd010b93f967867aa`. Mandato B sintético, sem IA, sem coleta real, sem C.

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
