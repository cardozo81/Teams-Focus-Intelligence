# TFI-M9D — Homologação integrada de inteligência e operação sintética

## Estado e referência

M9C aprovado pela evidência Windows fornecida pelo responsável no SHA a1409138b12f69ee1277c017099c08dd2a2332bd, árvore be62c0eb555c57f4e4009a1964e7bd6c9690903b. 135 arquivos conferidos, 96 parsers, três TXT documentais equivalentes LF/CRLF; workspace preservado. Benchmark 160/160, 49.430 ms: P95 crítica 58,12/68,91/61,40 ms, analítica 143,50/133,10/132,95 ms, consulta 41,34/4,23/4,31 ms, composição 1.512,25/1.469,62/1.488,65 ms (100/500/1.000 observações); atraso máximo 179,67/178,11/200,90 ms e backlog máximo 7. Limites aprovados. Operation 120 polls, 113 Completed, 312.303 ms, ociosidade 243.218,83 ms, CPU ociosa 4,23% de um núcleo, CPU total 68.156,25 ms, pico RAM 334.204.928 bytes, variação das medianas privadas 15.261.696 bytes, medianas 232.583.168/247.844.864 bytes, DB máximo 3.489.792 bytes, WAL máximo 2.941.712 bytes, SQLite total máximo 6.464.272 bytes, 16 versões HTML ociosas, crítica/analítica 37/37 e backlog máximo/final zero. Marcadores Benchmark/Operation exit=0, TFI_M9C_OPERATION_OK polls=120 e TFI_M9C_EXECUTION_OK etapas=Benchmark,Operation. Total acumulado M9A/B/C 1.376 verificações em referências próprias, 120 polls separados; não é execução única. GO M9D. Não comprova coleta real, jornada multihora, custo do navegador ou estabilidade sob chegadas contínuas; composição descritiva, não SLA. Nenhuma execução Windows pelo ChatGPT.

M9D é candidato; M9E não homologado. A referência funcional M8 permanece e22eff71a1409beb7655d2e024267cd9e856df02, árvore 12c3de8ba059cc5d147a40cb3a91e0d527288bad. A comparação M8 → M9C contém apenas documentação e infraestrutura de engenharia; nenhum src, config, contrato, fixture, Start-TFI ou baseline alterado. O lote M9D contém cinco atualizações Markdown, este protocolo e três executores novos. Não modifica os executores históricos, não altera o padrão de classificação nem ativa IA. Sem Codex, instalação, coleta real ou novos canais.

## Plano de execução

| Etapa | Evidência esperada | Contagem |
|---|---|---:|
| M6 | M6_OK, reconciliação SQLite, fronteiras, cobertura, versões, fuso, P2 | 16 |
| M7A | M7A_BROWSER_OK, baseline offline, dez visões, presets | 5 |
| M7B | M7B_BROWSER_OK, HTML real, filtros, reconciliação, escape, CSP, offline | 37 |
| Fix | Fix_BROWSER_OK (9), seis OK PowerShell, estados e hiatos | 15 |
| Monitor | TFI_M8_MONITOR_OK, contrapressão, falhas e retomada | 15 |
| Integration | TFI_M8_INTEGRATION_OK, ciclo integrado, configuração e persistência | 14 |
| Refresh | M8D_BROWSER_OK e TFI_M8_REFRESH_OK, atualização automática, pausa e filtros | 11 |
| Personalization | TFI_M8_PERSONALIZATION_OK, dicionários, atalhos e recuperação | 14 |
| SEM01 | SEM_CASE, SEM_SUMMARY (2 perfis), medição | 88 avaliações |
| SEM02 | SEM02_CASE, SEM02_SUMMARY (2 recortes), SEM02_GATE, SEM02_INTEGRATION | 68 avaliações |

127 verificações funcionais e 156 avaliações semânticas, não somar como acurácia. C1 manual e M8 Refresh automático têm coberturas distintas; reutilizam o JS existente sem repetir invólucros antigos. M7A executa a baseline original, M7B executa o produto, Fix testa fronteiras e semântica de grupos; preservar aceite visual e WCAG como ressalvas. Não repetir atalhos manuais ou as 1.376 verificações M9A/B/C.

## Execução e retomada

Windows PowerShell Desktop 5.1 x64, RemoteSigned, FullLanguage, sem elevação, disco fixo, origem oficial, workspace limpo e HEAD/origin/main/árvore exatos. Node e Chrome ou Edge já disponíveis são necessários apenas para navegador; não instalar ou modificar política. O orquestrador Invoke-TfiM9D.ps1 reaproveita integralmente o gate físico M9C, incluindo exceção CRLF dos três TXT exclusivamente por equivalência de blob e hash próprio da baseline HTML. Confere delta exato desde M9C e processos isolados. A identidade do candidato é fornecida pelo responsável via ExpectedCommit e ExpectedTree. Marcadores são exigidos além do exit code. Evidência Windows pendente.

Executar na raiz TFI, após sincronização por fast-forward e conferência das referências publicadas. Usar Invoke-TfiM9D.ps1 com -ExpectedCommit e -ExpectedTree. Por padrão executa todas as etapas na ordem da matriz. TFI_M9D_RUN indica o identificador de 16 hexadecimais; M6 cria laboratório <Run>-c1. M7A, M7B e Fix recebem o mesmo Run. Em falha, não repetir etapas concluídas: selecionar pendências por -Stages e, se M6 já aprovado, fornecer -Run com o identificador original para etapas C1. Não reaproveitar laboratório M6 incompleto; novo Run para reteste M6 e dependentes quando a identidade não estiver comprovada. Outros laboratórios são inéditos pelos executores existentes. Não apagar evidências. TFI_M9D_STAGE_OK por etapa; TFI_M9D_EXECUTION_OK etapas=10 verificações=127 avaliações=156 somente na execução integral; TFI_M9D_PARCIAL_OK nas retomadas. Revisar saídas, contagem, referências e impacto antes de combinar evidências parciais. Falha bloqueia avanço.

## Semântica — comparabilidade e limites

Os novos Test-TfiM9DSemantic.ps1 e Test-TfiM9DSemanticRefinement.ps1 são adaptações separadas dos executores históricos, cujos blobs são respectivamente 09c6a8f728370e1adfa06a0afb3e3672a2704540 e 3eed44c7ba02d7e48c88f1919682e6972f045605. Somente preâmbulo de identidade/ambiente e seleção do executor atual adaptados; a partir de function Read-SemJson o conteúdo é idêntico, incluindo corpus, cálculos, rótulos, critérios e saídas. O gate substitui a lista de delta histórico pela lista exata deste lote sobre a árvore M9C e verifica identidade física do executor original e do novo, além de src, config, contratos e fixtures. O invólucro geral confere todos os arquivos das dependências. Não rodar os executores históricos diretamente no candidato. Os marcadores M5-SEM-01/02 são mantidos literalmente por comparabilidade, contextualizados por INÍCIO M9D; a menção Gate B pendente é texto histórico do executor, não reabertura de B.

SEM01 mede 44 casos por perfil Default/Complementary; comparar com M5-SEM-01.md (demanda precisão 90,91%, recall 50%, F1 64,52%; alerta Default 80%/28,57%/42,11%, Complementary 83,33%/35,71%/50%). SEM02: 44 conhecidos + 22 novos + 2 controles legados, integração focal. Referência M5-SEM-02.md: conhecidos 17/20 demandas, 11/14 alertas, P1 3/4, 23/44 categorias, zero FP geral; precisão/recall/F1 demanda 100%/85%/91,89%, alerta 100%/78,57%/88%. Comparar por recorte, perfil, versão, matriz e ID, incluindo abstenção, cobertura, ambiguidades, P1/P2 e FP/FN; não somar recortes sobrepostos como amostra independente. SEM01 é medição, SEM02 aplica os critérios históricos de regressão, sem relaxamento. Não declarar acurácia real nem promover refinamento opcional a padrão. 34/35 classificações históricas inconclusivas no corpus principal. Referências sintéticas não rotuladas independentemente por humanos.

## Encerramento

M9E condicionado à análise dos resultados, manifesto, matriz de requisitos/evidências, riscos, procedimentos e decisão humana. Preservar limitações: coleta real não autorizada nem comprovada, operação multihora/carga real e consumo do navegador no M9C não demonstrados, benchmark 1.000 não representa simultaneidade ou análise integral, comparação visual integral e WCAG AA pendentes, eixo ordinal, classificação heurística, retenção dependente do horizonte seguro de replay, implantação dependente de autorização institucional. Futuras ondas Outlook, agendas, inteligência ocupacional, paralelismo e IA fora deste lote.
