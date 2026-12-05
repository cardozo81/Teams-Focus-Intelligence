# Plano de testes e homologação

## Onda 3A — contrato e gate preparados (#9) (05/12/2026)

Responsável aprovou o lote grande MC-01/02/03. Auditoria da base identificou instância global como chave persistente, Teams/Synthetic fixo, pipeline síncrono e origem singular no relatório. [Contrato](TFI-WAVE-03A-CONTRATO.md) e [matriz de gate](TFI-WAVE-03A-GATE.md) fixam entrega integrada: duas instâncias sintéticas, referência sequencial, aquisição concorrente limitada, escritor único, backpressure, falhas e retomada, relatório por origem e benchmark comparável. Não confundir multifonte Teams com homologação de dois canais distintos. Preparação documental concluída; implementação executável condicionada à disposição do aceite da Onda 2 (#7/#8), cujo gate automatizado está aprovado e visual/áudio ainda sem evidência. Nenhum novo teste ou código. #9 aberta. REAL-02 NO-GO.

## Onda 2 — gate nativo aprovado tecnicamente (05/12/2026)

Execução humana: SHA `5d56cdb5b85c519feb2a42c1f4bb2c21f5afa329`, árvore `032f99ebafc7294f9921d1c1861b5dc4c8bc43e5`; Windows PS5.1 x64; identidade 81, parser 5, 36 verificações novas + 14 preservadas no SHA anterior (50 acumuladas), 16 observações integradas, sink falso 3 chamadas, Node 82/82, duração residual 56.699 ms, exit 0, workspace preservado. Cardinalidade corrigida confirmada (duas intenções P2 no SQLite e duas Hashtable na porta). Integridade SQLite/fila zero, relatório e smoke default aprovados. [Parecer e matriz de aceite](TFI-WAVE-02-ACEITE-TECNICO.md). Sem prova de som físico nem inspeção visual humana nova. #7/#8 abertas até aceite e disposição dos residuais; não repetir gate. Onda 3A #9 planejada, não iniciada. REAL-02 NO-GO.

## Onda 2 — correção de sintaxe do gate residual (05/12/2026)

O reteste humano do SHA 4314d645b4a68ed94c67951f7a20e923fbac0cbd, árvore 36a83e9aae62f7ec51b7c916c0081ff33d43c7ba, sincronizou por fast-forward e terminou com exit 1 por MissingEndParenthesisInFunctionParameterList na linha 6 do gate, antes de executar qualquer caso. Workspace limpo. Causa confirmada: faltou o delimitador de fechamento do bloco param ao introduzir -Residual. Corrigida exclusivamente essa linha do runner; corpo, expectativas, adaptador sonoro e demais executáveis intactos. 14 verificações anteriores continuam preservadas; nenhuma nova evidência funcional. Diagnóstico de cardinalidade e gate residual ainda pendentes de PS5.1 nativo, incluindo Node e visual. Conferência estática do cabeçalho e delta efetuada, sem afirmar parser nativo. #7/#8 abertas; REAL-02 NO-GO.

## Onda 2 — correção focal de cardinalidade da porta sonora (05/12/2026)

Execução humana do SHA 7159b12b5010885e82c1d49f49d0dd802c8c7d46, árvore 5bd5afd82d8ebb9407cedb3b0ebd4b7280d525e0, Windows 10.0.26300.0 / PS Desktop 5.1.26100.9818 x64: identidade 81 arquivos, parser focal 5, 14 verificações aprovadas, fronteira confirmada/projetada 7 no percurso; falha no contraste "som somente intenções confirmadas novas", exit 1, workspace limpo. Nenhum efeito sonoro alcançado. Diagnóstico por inspeção: Invoke-TfiSql Rows devolve Hashtable[] como objeto único; a porta sonora propagava esse array ao pipeline, em vez de emitir cada registro individual. Corrigida apenas a fronteira da porta, sem alterar SQL, motor de atenção ou persistência. A causa exata ainda requer confirmação nativa; o novo diagnóstico imprime somente sequência sintética, categoria/prioridade, decisão, motivo, existência de intenção, cardinalidade e tipos. Contrastes de zero/uma/duas linhas preservam ou ampliam a exigência original. Gate com -Residual preserva as 14 aprovações anteriores, reconstrói prefixo mínimo em laboratório novo e executa o restante não validado; Node/visual ainda pendentes. #8/#7 abertas; sem nova onda, som real, IA, Codex, coleta real ou ZIP. REAL-02 NO-GO.

## Onda 2 — acompanhamento e som (#8/#7) — candidato integrado (05/12/2026)

Responsável autorizou lote grande. Implementação de preferências privadas por vigência, sinais e acompanhamento de grupos, visão Todos por partições de configuração/método, saída sonora sintética opt-in com confirmação, reserva durável, rate limit e auditoria; default desligado/foco desconhecido. [Contrato, implementação e gate](TFI-WAVE-02.md). Gate focal `Test-TfiWave02.ps1`, 16 observações integradas + smoke do monitor e JS (82/82 em V8 simulado, 25 novos). Execução Windows e visual pendentes. Não alterar ou repetir núcleo semântico homologado. #8/#7 abertas até aceite; demais ondas não iniciadas. REAL-02 NO-GO.

## #2 — Onda 1 aceita com ressalva de visualização multiversão (05/12/2026)

Responsável confirmou “tudo ok” na inspeção visual focal H3 (categorias, indicadores, filtro 1.3, histórico/estoque, Mixed 1/0, compatibilidade 1.2 e navegação). Observou que “Todos” apresenta “Recorte indisponível”. Comportamento previsto pela barreira versionKey/measure e primeiro contraste do Test-TfiSem03H3Report.js: configurações distintas não são somadas indiscriminadamente. Aceite do núcleo sintético 1.3 com ressalva de UX, sem afirmar novo ensaio automatizado. Residual encaminhado à #8 para Onda 2: visão por partições e agregação somente quando comprovadamente comparável, sem zeros fictícios ou duplicação, com explicação explícita. Encerrar #2 no perímetro aprovado; preservar perfil padrão, histórico e evidência executável `20ddf539765748f2ed3d53c8a439b6efb2ce3c6a`, 134/134 checks, 47/47 casos e Node 26/26. Interface de edição adicional permanece evolução de Fase 5 (arquivos editáveis e atalhos já aceitos no perímetro #3), PS7 transversal, IA #1, canais #9/#18/#19, operação real #20/#12. Nenhum novo código ou reteste. Onda 2 #8/#7 aguarda autorização de execução; REAL-02 NO-GO.

## #2 — SEM-03H3 — gate nativo aprovado tecnicamente (05/12/2026)

Execução humana pessoal: SHA `20ddf539765748f2ed3d53c8a439b6efb2ce3c6a`, árvore `83e92a6f1cb622a9cfaac4563f3d77561f3d4890`; Windows PS5.1 x64, 79 arquivos, parser 14, 47/47 contrastes, 134/134 checks, nove observações integradas, Node 26/26 (11+15), P95 1151,433 ms, máximo 1538,8793 ms, duração 131.833 ms, exit 0, workspace preservado. [Parecer e matriz de encerramento](TFI-SEM-03H3-ACEITE-TECNICO.md). Núcleo sintético 1.3 aprovado tecnicamente; falta inspeção visual focal já prevista e aceite final #2. Não repetir gate. Perfil opt-in e default preservado. Onda 2 #8/#7 planejada, não iniciada. REAL-02 NO-GO.

## #2 — SEM-03H3 — onda integrada residual candidata

Responsável determinou ondas maiores e reorganização conforme necessário. H2A/B aprovado tecnicamente; continuidade interpretada como aceite para avanço sintético. H3 integra escopo de oração, Informational/Mixed/Social/NonWork declarado, linhagem 1.3, indicadores/HTML e gate único. [Contrato](TFI-SEM-03H3-CONTRATO.md) · [Implementação](TFI-SEM-03H3-IMPLEMENTACAO.md). 47 contrastes novos, JS 11+15 simulados aprovados; candidato ainda não homologado. Último executável validado b8ce415c71dc46570e82862e0f255a4835d52638. Manter #2 aberta, sem promover default. Ondas sequenciais: núcleo #2; grupos/atenção #8/#7; multicanal #9 e fonte #20/#12 com gates separados; Outlook/agenda #18/#19; IA #1 transversal opcional. Nenhuma nova frente iniciada. REAL-02 NO-GO.

## #2 — SEM-03H2A/B — gate nativo aprovado tecnicamente

Execução humana pessoal: SHA `b8ce415c71dc46570e82862e0f255a4835d52638`, árvore `6bb671185ddef4ff37872f1f4e2d8ffec50f0e19`; Windows PS5.1 x64, 77 arquivos, parser 14, 38/38 casos, 96/96 verificações, seis observações integradas, JS 11/11, P95 1154,8525 ms, máximo 1560,0471 ms, 99.339 ms, exit 0, workspace preservado. [Parecer técnico](TFI-SEM-03H2-ACEITE-TECNICO.md) · [Escopo residual integrado](TFI-SEM-03H2-RESIDUAL.md). H2A/B aprovado tecnicamente no contrato 1.2, H2-033 continua limitação conhecida; não repetir gate nem promover default. Próximo lote H2B residual/C–G com prova afirmativa e um gate focal; aceite pelo responsável distinto. #2 aberta, sem mudança executável, REAL-02 NO-GO.

## #2 — SEM-03H2A/B — candidato focal (04/12/2026)

Perfil opt-in 1.2 com prova implícita estreita e guarda de opcionalidade, linhagem convencional/SQLite/HTML; 38 contrastes fixados e gate focal preparados, 11 verificações JS simuladas aprovadas. [Implementação](TFI-SEM-03H2-IMPLEMENTACAO.md). Runtime candidato, execução nativa pendente. Último executável validado 55c6ca04ed69d4c9738f349f293eed57b4f32f2d, H1 aceito. H2C–G e refinamento de escopo por oração ainda residuais. Default, catálogo/registry/migrations preservados. #2 aberta, REAL-02 NO-GO.

## #2 — SEM-03H1 — gate nativo aprovado tecnicamente (04/12/2026)

Execução humana pessoal recebida: SHA `55c6ca04ed69d4c9738f349f293eed57b4f32f2d`, árvore `08e560909b65b120c27552300d44397399831519`, Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64; 76 arquivos conferidos, parser focal de 14, 44/44 contrastes, 95/95 verificações, sete observações na integração, JS 11/11 em Node, 87.584 ms, exit 0, workspace preservado. [Parecer e limites](TFI-SEM-03H1-ACEITE-TECNICO.md). Perfil H1 opt-in tecnicamente aprovado; aceite final do responsável e autorização H2 continuam decisões distintas. Nenhuma promoção a padrão, coleta real, IA, Codex ou pacote. REAL-02 NO-GO. #2 aberta exclusivamente pelo residual e aceite.

## #2 — SEM-03H1 — candidato integrado (04/12/2026)

Implementação H1A–C e gate H1D preparados: três protocolos exclusivos opt-in, método 1.1, linhagem convencional e durável, composição dimensional e filtro de configuração no HTML. [Implementação e gate](TFI-SEM-03H1-IMPLEMENTACAO.md). Catálogo/registry/migrations/default preservados. Candidato não homologado; execução pessoal PS5.1 x64 pendente. Último executável validado 2d24015ecc01353911a07c7d9433c67f1abacad2. #2 aberta, H2 fora do escopo, REAL-02 NO-GO.

## REAL-02 — candidato isolado preparado, execução real não liberada (04/12/2026)

04/12/2026 — o responsável autorizou maximizar a preparação do teste corporativo. Inventário humano concluído no recorte ambiental de uma estação, sem publicar valores específicos. Rota candidata (não confirmada pela TI): Microsoft Graph v1.0 delegado por SDK oficial Microsoft.Graph.Authentication já disponibilizado e aprovado, aplicação Entra própria pré-consentida, conta e recursos exclusivos de teste. Candidato isolado `tools/diagnostics/Prova-TFI.ps1`, modo padrão Offline, 10 verificações sintéticas previstas; Preflight local sem importar SDK ou autenticar; Leitura somente com parâmetros e aprovações específicos. GET de um recurso por rodada (chat, raízes de canal ou respostas de uma raiz); escopos Chat.Read ou ChannelMessage.Read.All conforme autorização, rejeição de contexto/escopo divergente; sem escrita, sem instalar módulos ou conceder consentimento pelo script, sem cache Teams, sem token fornecido ao TFI. Uma página até 50 itens, rejeitar paginação/ausência/inconsistência; polling limitado 2–12 ciclos, 15–60s, timeout de requisição 20s/zero retentativas configuradas; baseline e projeção de metadados em memória, saída agregada. Não equivale a cobertura integral, captura durável, monitoramento de jornada ou integração com motores. Autenticação SDK/broker pode produzir efeitos próprios; TI deve aprovar e verificar. Sem RSC implementado neste candidato. Aprovação institucional REAL-01B não autoriza REAL-02. Sem acesso efetivo a Graph, sem teste Windows pelo ChatGPT. Revisão estática, manifesto e ZIP conferidos; parser, 10 casos nativos, dependência SDK e gate institucional ainda pendentes. Pacote TFI-REAL-02-TESTE-CANDIDATO-afd5cd6f.zip (10.676 bytes), SHA-256 b570dcb19c45697aa52d0253fcf29d91268ec9a7e4eacc40505a77fc21bd61da; script SHA-256 afd5cd6f4eb3e794aac47fddb3b28957789fe08b99aae8100ed43ad7c046d23b. Identidade do blob comparada à versão no ZIP; sufixo é hash do script, não versão de produção. Sem GitHub Release, sem Codex, sem modificar motores homologados. #20 aberto; #12 permanece dependente de REAL-02. Próximo gate: parser e autoteste offline em máquina pessoal, depois preflight e aprovação específica de SDK, app, conta, recurso, rede e método pela TI; somente então ensaio de fonte. Não repetir M9.

## REAL-01B — candidato de inventário automatizado (04/12/2026)

Em 04/12/2026, o responsável solicitou automatizar o inventário REAL-01B em PowerShell e reiterou que outras estações equivalentes serão utilizadas. Candidato independente `tools/diagnostics/Inventario-TFI.ps1`, SHA-256 cfd985cd1142ed0321402aa33d49bdd75f311296354350059b464768d26c52d9, UTF-8 com BOM/LF. Comandos: `.\Inventario-TFI.ps1 -Autorizado` (núcleo), `-IncluirTeams` e `-IncluirSQLite` opcionais, somente se cada consulta estiver institucionalmente aprovada. Get-AppxPackage -Name MSTeams restringe a consulta de metadado de pacote ao usuário atual; não acessa diretório nem mensagem. Test-Path verifica exclusivamente presença de winsqlite3.dll na pasta de sistema, sem carregar DLL ou criar banco. Não há rede, escrita intencional, instalação, mudança de política, varredura de cache ou identidade na saída prevista. Em erro, interrompe com etapa/estado sanitizados; ausência de pacote/DLL não comprova ausência de outros tipos de cliente ou capacidade operacional. Modo de linguagem restrito bloqueia sem contorno. O script não certifica compatibilidade, autorização Graph, RSC, EDR ou alcance de dados; esses itens dependem da TI. Reutilizar os mesmos bytes em cada estação, sem identificadores na saída, não extrapolar compatibilidade por build. Dados informados pelo responsável para uma estação: Windows 10.0.26200, build 26200, SO/processo 64 bits; demais verificações pendentes. Não publicar inventários de estações no Git. Candidato revisado estaticamente; parser e teste nativo Windows pessoal ainda pendentes, antes de transferência/execução corporativa; nenhum gate REAL-02 liberado. Sem alterações no runtime, sem Codex.

## Decisão vigente — M9E homologado com ressalvas / REAL-01 (04/12/2026)

REAL-01 (#20) autorizado apenas para preparação documental, diagnóstico de viabilidade e protocolo de exploração. Aprovação do produto não equivale a autorização institucional para estação, tenant, instalação, consentimento de aplicativo ou tratamento de mensagens. Inventário corporativo condicionado a autorização específica; primeira leitura controlada somente em REAL-02 mediante gate próprio. Sem Codex, sem alteração executável, sem sondagem de clientes ou coleta real. Não antecipar Outlook, agenda, IA ou paralelismo. REAL-02 exige referência independente, teste de efeitos, cobertura e segurança; não repetir M9. [Mandato REAL-01](TFI-REAL-01.md).

## M9D — execução concluída / M9E preparado (04/12/2026)

M9D concluído segundo marcador integral recebido (127 verificações, 156 avaliações); SEM02 sem falhas e New reproduz referência histórica. Comparação semântica integral e confirmação do cabeçalho da execução aguardam quatro linhas do console original. M9E preparado em caráter documental, sem homologação automática ou autorização de coleta real. [Dossiê M9E](TFI-M9E.md).

## M9C aprovado / M9D candidato — 04/12/2026

M9C aprovado pela evidência Windows fornecida pelo responsável no SHA a1409138b12f69ee1277c017099c08dd2a2332bd, árvore be62c0eb555c57f4e4009a1964e7bd6c9690903b. 135 arquivos conferidos, 96 parsers, três TXT documentais equivalentes LF/CRLF; workspace preservado. Benchmark 160/160, 49.430 ms: P95 crítica 58,12/68,91/61,40 ms, analítica 143,50/133,10/132,95 ms, consulta 41,34/4,23/4,31 ms, composição 1.512,25/1.469,62/1.488,65 ms (100/500/1.000 observações); atraso máximo 179,67/178,11/200,90 ms e backlog máximo 7. Limites aprovados. Operation 120 polls, 113 Completed, 312.303 ms, ociosidade 243.218,83 ms, CPU ociosa 4,23% de um núcleo, CPU total 68.156,25 ms, pico RAM 334.204.928 bytes, variação das medianas privadas 15.261.696 bytes, medianas 232.583.168/247.844.864 bytes, DB máximo 3.489.792 bytes, WAL máximo 2.941.712 bytes, SQLite total máximo 6.464.272 bytes, 16 versões HTML ociosas, crítica/analítica 37/37 e backlog máximo/final zero. Marcadores Benchmark/Operation exit=0, TFI_M9C_OPERATION_OK polls=120 e TFI_M9C_EXECUTION_OK etapas=Benchmark,Operation. Total acumulado M9A/B/C 1.376 verificações em referências próprias, 120 polls separados; não é execução única. GO M9D. Não comprova coleta real, jornada multihora, custo do navegador ou estabilidade sob chegadas contínuas; composição descritiva, não SLA. Nenhuma execução Windows pelo ChatGPT.

M9D candidato exclusivamente de engenharia: 10 etapas sequenciais, 127 verificações funcionais previstas (73 C1 + 54 M8) e 156 avaliações semânticas (88 SEM-01 + 68 SEM-02), contabilizadas separadamente; não equivalem a 156 acertos. Gate físico/encoding/parser de M9C, delta fechado desde a referência M9C, executores históricos preservados e corpos de avaliação semântica idênticos. C1 reutiliza laboratório M6; retomada focal por -Stages e -Run. [Protocolo M9D](TFI-M9D.md). Sem alteração de runtime, sem Codex, M9E condicionado aos resultados e decisão humana.

## M9C — seleção e critérios prévios

M9C: executor novo apenas de engenharia, gate físico/encoding/parser reutilizado de M9A, processos isolados, -Stages Benchmark/Operation (retomada focal). Benchmark existente, 160 verificações previstas, 100/500/1000 acumulados com envelopes sintéticos derivados; alvos já definidos: P95 crítica ≤250 ms, analítica ≤500 ms, consulta ≤500 ms, atraso máximo ≤2.000 ms. Composição ponta a ponta tem apenas três amostras por patamar e é descritiva, não SLA. Operation: 120 polls em laboratório inédito via Start-TFI.ps1 sem navegador, parâmetros padrão (2 s, relatório 15 s, lote 7), reconhecimento exclusivamente sintético das lacunas. Amostra do próprio processo em cada fronteira (CPU total/CPU ociosa em equivalentes de um núcleo lógico, RAM/pico, memória privada, DB/WAL/SHM/journal, backlog, tempo e carimbo do relatório); custo de instrumentação incluído, sem amostrar estação inteira ou gravar conteúdo. Requer 120 amostras, ≥90 polls Completed com 37/37 e fila zero, janela ociosa ≥120 s, geração de pelo menos duas versões HTML na fase concluída, ausência de falhas, fronteiras monotônicas, reabertura íntegra na porta de estado. Triagem de recursos previamente fixada para este laboratório: pico RAM ≤1 GiB, diferença das medianas de memória privada dos últimos e primeiros 30 polls concluídos ≤128 MiB, CPU média ociosa ≤25% de um núcleo lógico e conjunto SQLite ≤512 MiB. Limiares conservadores de engenharia, não metas contratuais; se excedidos, diagnosticar sem reduzir limites para aprovar. Monitor ocioso não prova jornada real, carga contínua multihora, custo do navegador ou ausência de vazamento. Carga de 1.000 é de persistência e não 1.000 mensagens simultâneas nem 1.000 análises integrais; 621 polls M8 são evidência histórica complementar. Registrar limitações e não generalizar. Não repetir M9A/B; sem Codex, sem alteração de runtime. Execução Windows pendente.

M9B 571/571 e M9A 645/645 preservados. Não repetir Affected, Capacity ou Interop por rotina.

## M9A concluído / seleção M9B

M9B autorizado com executor existente Invoke-TfiPersistence02.ps1, sem novo código. Selecionar Schema (16), Vertical (487), Complement (10), Recovery (24), Capacity (17): 554 verificações previstas, e Interop (17) apenas se o pacote Embedded já autorizado estiver disponível e íntegro na raiz C:\IA-PROJETOS\dependencies\TFI-PERSIST-01 (hash congelado no runtime 4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea). Total 571 se Interop executado. Não instalar, reparar ou baixar dependência; se indisponível, registrar bloqueio Interop e não declarar M9B integral. O próprio provedor confere ACL, caminho, hash, arquitetura e identidade carregada. Processos isolados e laboratórios inéditos, sem apagar base. Affected já coberto em M9A; Benchmark reservado M9C. Exigir saída CASOS por etapa/passo, exit 0, workspace preservado; em falha retomar somente pendentes/afetados. Não repetir prova histórica PERSIST-01. Próxima etapa M9C após revisão M9B. Nenhuma execução Windows pelo ChatGPT, sem Codex.

M9A 645/645 preservado em duas referências, 15 suítes. [Evidências](TFI-PILOT-001-C3.md).

## M9A — retomada seletiva após Foundation

Contracts 58/58 e Synthetic 50/50 aprovados em `52d8071b3b59f46c0ec03541cd1ff4e891dc70b9`; Foundation interrompida por expectativa de versão desatualizada. Correção de teste apenas, sem alteração de contrato funcional ou manifestos. Preservar resultados das duas suítes por identidade e executar Foundation e as 12 seguintes (537 casos previstos). O marcador parcial do executor é esperado; consolidar evidências de ambas as referências, sem afirmar uma única execução integral.

## M9A — identidade documental e retomada

O gate M9A mantém bytes físicos estritos para executáveis, fixtures, HTML e demais arquivos. Apenas três TXT da baseline sem eol explícito admitem equivalência comprovada CRLF→LF pelo hash do blob Git; UTF-8 estrito sem BOM. Se conteúdo divergir, falha fechada. Sem modificar arquivo local. Primeira tentativa interrompida antes das suítes; executar as 15 previstas após correção.

## M9 — gate 0 cumprido (03/12/2026)

Aceite M8 confirmado e homologado no perímetro sintético. Executar Invoke-TfiM9A.ps1 com OperationalAcceptanceConfirmed, SHA/árvore exatos, 15 suítes e 645 casos previstos. Regressão integral planejada; em falha retomar somente pendências/afetados mediante análise de impacto. M9B–E condicionados aos gates anteriores. [Mandato](TFI-PILOT-001-C3.md).

## M9 — planejamento autorizado, execução condicionada

Executor Invoke-TfiM9A.ps1: 15 suítes, 645 casos previstos; gate de identidade, bytes, parser e marcador individual, processos limpos, stop-on-failure. Não executar antes da confirmação operacional M8 restante. M9B–E conforme [mandato](TFI-PILOT-001-C3.md). Executores históricos SEM têm guardas de delta próprias: não invocar diretamente no candidato final.

## M8 — resultado dos gates e aceite restante

Personalization 14/14 e Refresh 11/11 no SHA `e22eff71a1409beb7655d2e024267cd9e856df02`; Monitor 15/15 e Integration 14/14 preservados. Nenhum reteste automatizado por rotina. Aceite humano focal H/R/C/D/A/S, operação com navegador fechado e retomada do laboratório após S. Regressão integral M9 posterior, condicionada à autorização. [Evidências](TFI-M8-OPERACAO.md).

## M8E — seleção por impacto

Personalization valida camadas locais e histórico por versão, falha fechada, recuperação entre commit/projeção, atalhos próprios e geração HTML. Refresh reexecutado por impacto na composição de inicialização, sem regressão integral de Integration ou Monitor; versões históricas preservadas. Aceite interativo de S e Explorer ainda humano; M9 não autorizado.

## M8D — gate focal Refresh

Test-TfiM8Refresh.ps1 usa laboratório novo, duas rodadas de coleta sintética, HTML atômico aberto em navegador offline, pausa/retomada/reload, filtros e modo manual C1. Reutiliza infraestrutura CDP já validada, com ramo M8D isolado. Executar somente Refresh, com identidade física e parser; evidências anteriores em árvores próprias, M9 integral posterior.

## M8 — candidato inicial, seleção de testes

Invoke-TfiM8.ps1 verifica SHA/árvore, bytes, parser, ambiente e executa Monitor e Integration em processos limpos. Cobertura: configuração, precedência da fila, capacidade, backoff, fim do catálogo, fronteira inicial e retomada, HTML periódico. Nenhum motor anterior alterado; preservar evidências. [Guia](TFI-M8-OPERACAO.md). Resultados nativos pendentes.

## M8 — gates autorizados (03/12/2026)

Validar composição, início inclusivo e retomada, fila antes de coleta, backoff, contrapressão, encerramento, falha e atualização local, configuração própria e filtros preservados. Seleção por impacto e integração; sem repetição automática C1/PERSIST/SEM/PERF. M9 integral mantido. [Mandato](TFI-PILOT-001-C2.md).

## Gate seletivo C1

O executor Invoke-TfiC1 valida identidade física, ambiente, parser, processos separados e workspace. M6 recorre ao SQLite e ao corpus congelado. M7A/M7B usam navegador local offline com capturas nos dois tamanhos. [Comandos, evidências e limites](TFI-PILOT-001-C1-OPERACAO.md).

## C1 — gates seletivos autorizados (03/12/2026)

Gate 0 identidade e dependências; M6 reconciliação pela porta real, consistência de geração/páginas, versões, períodos, lacunas e denominadores; M7A hash e inventário/matriz de dez visões; M7B HTML real a partir da base, filtros, segurança/offline, Unicode, teclado, reflow e comparação visual 1366×768/1920×1080. Testar apenas novos casos e afetados direta/transitivamente, mais integração pertinente; preservar evidências por identidade, não somar como execução única. M9 permanece regressão integral planejada. Executor seletivo PS5.1 com identidade, parser/encoding, marcadores, exit codes e workspace preservado. [Mandato e critérios](TFI-PILOT-001-C1.md).

## TFI-PERSIST-02 — estratégia de gates autorizada

Seleção por impacto aplicável ao lote de escritor único Codex local: porta/schema, integração diferencial ENG-01–09, recuperação e limites, consultas/backup/interoperabilidade, benchmark focal; orquestrador com identidade, parser, marcadores e stop-on-failure. Preservar as provas PERSIST-01 e regressão M9. [Mandato e critérios](TFI-PERSIST-02.md). O orquestrador operacional e os resultados do candidato estão no [guia TFI-PERSIST-02](TFI-PERSIST-02-OPERACAO.md). O lote separa as verificações novas dos testes dos componentes afetados e das evidências homologadas anteriores.

## Gate focal M5-PERF-03

Revalidar Contracts 58, Consolidation 48 e Incremental 28 e executar os 17 casos novos. Medir a trajetória incremental em processo separado do gerador e selecionar patamar/cenário. Preservar 471 evidências históricas por análise de impacto e o gate integral M9. [Fronteiras e comandos do executor](M5-PERF-03.md).

## Seleção vigente para o candidato M5-PERF-02

A mudança estrutural no ENG-09 exige os 48 casos de Consolidation, incluindo sua integração, e 28 casos diferenciais novos. A base PERF-01 aprovou Contracts 58/58. As outras 471 evidências pertencem aos seus SHAs históricos. O executor confere a ancestralidade, a identidade do oráculo e o delta das dependências transitivas antes de permitir essa seleção. Em divergência, reavaliar o impacto.

Preflight, Consolidation e Incremental são etapas independentes. Benchmark focal e ExtendedBenchmark têm comandos próprios. Os 28 casos incluem mutação de entradas e saídas, falha tardia, retentativa, configuração e dia civil, reentrega após tombstone, fronteira de 100/101 por chamada e recusa de 513 envelopes no estado, estado acima de 32 MiB, catálogo adulterado com tamanho/data preservados, catálogo ausente e restauração. A suíte de invalidação usa uma raiz temporária exclusiva com cópias de engenharia. A regressão M9 continua prevista. Critérios e evidências esperadas estão no [mandato PERF-02](M5-PERF-02.md).

Testar componentes isoladamente e integração sintética apenas quando necessária. Não executar testes globais indiscriminadamente. IDs de suítes abaixo representam domínios de testes; F0-004 implementa uma suíte específica de contratos, aprovada no reteste local PowerShell 5.1. Nenhum dado corporativo real em fixtures ou logs.

| ID | Escopo e critério | Atividade |
|---|---|---|
| TST-01 | Layout real, links relativos, rastreabilidade, UTF-8 estrito, BOM por extensão, ausência de U+FFFD/mojibake, revisão de dados sensíveis e atributos Git | F0-003 |
| TST-02 | Importação sem efeitos, exports explícitos, DAG de dependências, erro estruturado, perfil fictício, nenhum cliente ou rede | F0-004/005 e motores |
| TST-03 | Contratos válidos/inválidos, desconhecidos, Unicode, simulador reproduzível, duplicatas e revisões fora de ordem | F0-004/005 e integridade |
| TST-04 | Precedência, vigência, pesos, regex limitada, configuração inválida sem ampliação de acesso; feedback | Motor Configuration |
| TST-05 | Classes exclusivas, demanda com saudação, menções, relevância≠urgência, alertas por episódio, abstenção | Fase 2 |
| TST-06 | Janelas/fuso, numerador/denominador, zero vs indisponível, partições, revisões e reexecução idempotente | Fase 6 |
| TST-07 | HTML local pt-BR interativo, escaping por contexto, sem texto original/CDN/telemetria; cobertura/IA/última atualização explícitas; filtros reconciliados, reset, acessibilidade e avaliação visual humana | Fase 3 |
| TST-08 | IA desligada, sem saldo, timeout, resposta inválida, quota e fallback; avaliação com referência independente | Fase 4 |
| TST-09 | Atomicidade, recuperação, expurgo dry-run, travessia e junções, isolamento de raiz, ausência de conteúdo original | Fases 6/7 |
| TST-10 | Fonte autorizada somente leitura, comparação controlada de efeitos de origem, sem alteração de estado, sem credenciais | Fase 1C/7, autorização prévia |
| TST-11 | PS5.1 e PS7, round-trip ordinal JSON/regras/HTML, medições de desempenho reproduzíveis | Transversal |
| TST-12 | RBAC, revogação, grupos pequenos, isolamento, envio de indicadores e retenção central | Futuro 8/9 |

## Fundação

Conferir codificação estrita, presença/ausência do BOM, LF, links e IDs, git check-attr, revisão de conteúdo e .gitignore. Se Diagnose.ps1 original recuperado, comparar SHA-256 antes/depois e não reformatar. Teste PowerShell 5.1 de round-trip com referência Unicode independente e temporários próprios, quando ambiente disponível. Relatar o que não foi executado. Não executar diagnóstico novamente sem razão.

GitHub Actions Windows é opção futura, não instalada. A autorização de F0-003 não inclui workflow, teste real, coleta, simulador, contratos executáveis, persistência ou motor. Testes específicos dependentes do Windows deverão receber script local seguro e instruções.

## F0-004 — Suíte específica de contratos

Executar `& ./tests/contracts/Test-TfiContracts.ps1` em PowerShell 5.1 após sincronização controlada. Análise sintática nativa dos três arquivos PowerShell antes de importar o módulo, importação, exports, exemplos, tipos, nulabilidade, enums, versão, campos extras, período, razão, cobertura, IA desabilitada, configuração, perfil fictício e comparação Unicode ordinal. Sem Pester, rede operacional ou clientes Microsoft. A suíte é parcial em relação a TST-02, TST-03 e TST-11; não valida simulador, deduplicação, desempenho, HTML ou segurança de coleta. PS7 é complementar e deve ser testado separadamente. Não declarar testes PowerShell aprovados até obter saída efetiva.

## Evidência

Registrar ID, versão/commit, ambiente, comando, entrada sintética, saída esperada/observada, aprovado/reprovado/não executado, limitações e data. Homologação pelo responsável após evidências; critérios eliminatórios em [segurança](../governance/SECURITY.md). Não confundir testes em ambiente sintético ou CI com validação do Teams corporativo.

## F0-005 — teste específico

`& ./tests/synthetic/Test-TfiSynthetic.ps1`: parser antes da importação, contratos v1, cobertura dos 25 cenários, determinismo, lotes, cursor, retomada, limites, Unicode e estado isolado. Sem Pester ou rede operacional. Execução PS5.1 aprovada em 02/12/2026 (50/50 casos, 25/25 cenários, parser 5/5); Homologação humana para avanço concedida; PS7 complementar pendente. Não equivale à homologação de coleta real. Fase 4 acrescentará testes de idiomas, troca de provedor/modelo/prompt, compatibilidade e qualidade conforme issue #1.

## F0-006 — integração da fundação

`& ./tests/integration/Test-TfiFoundation.ps1` em sessão limpa. Parser antes de importar; 24 asserções e validação por evento, composição, limites, round-trip, projeção canônica de teste, retomada após reimportação, isolamento e rejeição de dados brutos nos derivados. Referência e critérios no [gate integrado](../project/FOUNDATION-GATE.md). Execução PS5.1 aprovada em 02/12/2026 (24/24 asserções, parser 5/5); Homologação humana da fundação concedida; PS7 complementar pendente. Não são testes de motores de produção.

## F1B-001 — ENG-01

`& ./tests/unit/Test-TfiCollection.ps1` em sessão limpa de desenvolvimento, após gate de ambientes, revisão e sincronização controlada. Parser 7/7 arquivos; 35/35 asserções aprovadas, porta fictícia e simulador, bloqueio pré-chamada, limite, contrato, linhagem, indisponibilidade, cursor, erro sanitizado e reconciliação de entregas. Execução local PS5.1 aprovada em 02/12/2026, gate pré-execução aprovado, 13/13 hashes, 27/27 arquivos de codificação e workspace preservado; homologação humana concedida. Não repetir suítes anteriores indiscriminadamente. Não é prova de isolamento de fonte real. Requisito TFI-RF-016 receberá casos de variantes, aliases, condições compostas e alterações versionadas nas atividades ENG-04/05/06/07.

## F1B-002 — ENG-04/Policy

`& ./tests/unit/Test-TfiConfiguration.ps1` em sessão limpa de desenvolvimento após gate de ambientes, verificação de hashes/encoding e parser. 52/52 asserções aprovadas, parser 9/9 arquivos; precedência, vigência, tetos, política, dicionários/aliases, listas/Unicode, escapes, glob restrito, conflitos de regras, snapshot versionado e integração ENG-01. Execução local PS5.1 aprovada em 02/12/2026, gate pré-execução, 19/19 hashes, codificação 29/29 e workspace preservado; homologação humana concedida. Não é teste de matching, classificação, isolamento real ou persistência. PS7 e desempenho complementares pendentes.

## F1B-003 — ENG-02

`& ./tests/unit/Test-TfiNormalization.ps1` em sessão limpa de desenvolvimento após gate de ambientes, hashes/encoding e parser. 51/51 asserções aprovadas, parser 11/11 arquivos; contrato canônico, snapshot e política, vigência, capacidade/linhagem, UTC, desconhecidos, Unicode, preservação de revisões e ordem, rejeição integral e integração dos três motores/simulador. Execução local PS5.1 aprovada em 02/12/2026, gate pré-execução, 21/21 hashes, codificação 32/32 e workspace preservado; homologação humana concedida. Não é teste de integridade/deduplicação, desempenho, isolamento real ou classificação.

## F1B-004 — ENG-03

`& ./tests/unit/Test-TfiIntegrity.ps1` em sessão limpa de desenvolvimento após gate, hashes/encoding e parser. 62/62 asserções aprovadas, parser 13/13 arquivos; identidade/partição, entrega, revisão, conflito, exclusão, baseline ausente, limites, estado mínimo, rejeição integral, repetição, integração e retomada por reimportação. Validação local aprovada, gate pré-execução, 23/23 hashes, codificação 36/36 e workspace preservado. O responsável homologou esta atividade para avanço em 02/12/2026. Não exige Teams pessoal ou corporativo; não é teste de persistência, desempenho ou coleta real.

## Regressão planejada para o piloto sintético

M0 reproduz as sete suítes no mesmo SHA, em processos limpos de Windows PowerShell 5.1. M1 acrescenta casos de consumo de dicionários, sinais coexistentes, desconhecidos e proteção do conteúdo. Cada motor futuro terá gate específico antes de avançar. M9 prevê regressão completa no candidato e avaliação de uso pelo responsável. M0 executado e aprovado em 02/12/2026: 323/323 no SHA `9410f9702b199fa081191064720473c636ff40cf` em PS5.1 Desktop, conforme evidência fornecida pelo responsável. [Registro técnico](../project/PROJECT-STATUS.md) · [Gates e roteiro humano](../project/TFI-PILOT-001.md) · [Mandato remoto vigente e comandos](TFI-PILOT-001-REMOTE.md).

TFI-RF-018 / TST-07: validar dados sintéticos, denominadores, desconhecidos, filtros combinados, totais antes/depois de reset, ordenação, navegação e interatividade local; testar injeção, inexistência de requisições externas e apresentação em tamanhos de tela relevantes. Não confundir testes planejados com executados. [Critérios de Reporting](../architecture/REPORTING.md).

## TFI-F1B-005 — M1 aprovado localmente

Executar somente em desenvolvimento autorizado após revisão estática de dependências, caminhos, Git e isolamento. `tests/engineering/Test-TfiPilotM1.ps1 -ExpectedCommit <SHA candidato>` em processo Windows PowerShell 5.1 sem elevação, raiz do workspace. Confere delta executável permitido desde M0, hashes, BOM/LF/UTF-8, parser, oito suítes isoladas, marcadores e workspace. Esperados 323 casos originais + 62 específicos = 385. Nova suíte: `tests/unit/Test-TfiMessageAnalysis.ps1`, casos de matching, simultaneidade, negação, desconhecidos, configurações e integração; expectativas independentes do algoritmo. Execução local em 02/12/2026: 385/385, oito suítes exit 0, 35/35 identidade/codificação, 24/24 parser, 15/15 parser específico, workspace preservado, SHA `4069378313a2b3328d8e3e7789d11dd833380c0d`. Conforme evidência fornecida pelo responsável; sem execução independente pelo ChatGPT. Homologação humana pendente. [Método e roteiro humano](../architecture/MESSAGE-ANALYSIS.md).

## TFI-F1B-006 — M2 candidato

Após gate de ambiente, executar `tests/engineering/Test-TfiPilotM2.ps1 -ExpectedCommit <SHA candidato>` em Windows PowerShell 5.1 Desktop, raiz do workspace, sem elevação. Delta executável permitido desde M1: quatro novos arquivos (módulo, manifesto, suíte e executor), identidade/codificação/parser e nove suítes isoladas. 385 originais + 50 Classification = 435 casos esperados. Integração e distribuição por categoria a registrar; expectativas estruturais independentes (35 classificações, uma duplicata, uma exclusão, duas interrupções). Não executado nesta sessão. M1 homologado em 02/12/2026; M2 aprovado tecnicamente precede M3. [Método](../architecture/CLASSIFICATION.md) · [Mandato B](TFI-PILOT-001-B.md).

## Política de execução seletiva — decisão do responsável em 02/12/2026

A partir do reteste M2, selecionar suítes por impacto do delta ChatGPT/GitHub, com um único escritor e ausência de concorrência declarada. Executar a suíte do novo motor e sua composição dependente; repetir suítes existentes somente se arquivos/dependências transitivas, contratos, fixtures, parâmetros ou infraestrutura relevantes mudarem, ou se evidência anterior ficar inválida. Alterações compartilhadas exigem ampliar o reteste conforme impacto; regressão final M9 continua prevista. Registrar SHA da evidência anterior, delta permitido e SHA atual, ambiente, identidade/codificação/parser, executado versus reutilizado. Não declarar totais históricos como testes do mesmo candidato. Preservar todas as suítes no Git.

Reteste M2: primeira execução em `39d22038422f5a511e9f0a5f7f74b513666cfed5` aprovou 385/385 nas oito suítes anteriores, identidade/codificação 39/39 e parser 28/28, mas Classification exit 1. Caso seguinte ao último aprovado incompatível com validação ENG-04; corrigido para testar a rejeição antes do snapshot, mais um caso de demanda válida. `Test-TfiPilotM2.ps1` exige delta não documental exato desde M1 e, desde SHA da primeira execução, somente a suíte e o executor M2; mantém verificação integral de bytes/parser, roda apenas Classification 51/51 esperados incluindo integração. Exibe marcadores de falha sanitizados. O procedimento integral descrito anteriormente é histórico para esta primeira tentativa. Não avançar M3 antes do resultado aprovado.

Reteste M2 aprovado em 02/12/2026 no SHA `bf49897c8fa2603756afbe0ce4d65fef5cd5a500`: 51/51 na suíte nova, 385/385 anteriores reutilizados, identidade/codificação 39/39, parser 28/28, específico 17/17, exit 0 e workspace preservado. Resultado do catálogo padrão: Greeting=1, Demand=0, Inconclusive=34. M3 liberado. Para M3–M5, além de preservar a referência padrão, incluir composição representativa com cenários sintéticos declarados, perfis explícitos, expectativas independentes por caso e reconciliação; não confundir distribuição, taxa de classificação e qualidade empírica. Cada gate deve executar somente suítes afetadas e integração dependente, com SHA/ancestralidade/delta/bytes/parser completos. Não repetir M2 por alteração exclusivamente documental. Registre aprovação técnica antes de cada marco dependente.

M3 candidato: executar na raiz revisada `powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\engineering\Test-TfiPilotM3.ps1 -ExpectedCommit <SHA completo>`. Inventário integral, delta não documental restrito, 43 casos novos previstos; 436 evidências anteriores preservadas, não reexecutadas. Não avançar M4 sem aprovação técnica.

## Evidência M3

M3 aprovado tecnicamente em 02/12/2026 no SHA `0509220b91dfdb19d2e8f567eee1b502d229d462`, evidência Windows fornecida pelo responsável: Windows 10.0.26300.0, PS Desktop 5.1.26100.9818, 64 bits; identidade/codificação 45/45, parser 32/32 (19/19 na suíte), Attention 43/43, exit 0, workspace preservado. Integração: 37 entregas, 35 decisões, uma duplicata, uma exclusão, duas interrupções, lotes 7/3 equivalentes e replay integral de 37 duplicatas sem alteração. Distribuição histórica preservada (Greeting=1, Demand=0, Inconclusive=34); corpus complementar 13/13 cenários. 436 evidências anteriores preservadas em SHAs distintos, não reexecutadas; total acumulado 479 casos. M4 liberado dentro do mandato B, homologação humana final pendente. Não confundir testes funcionais com acurácia semântica.

## Gate M4 candidato

TFI-F1B-008 / M4: ENG-08 Metrics 0.1.0, candidato sintético, catálogo v1 de 76 definições e 41 casos previstos no gate seletivo. Base funcional aprovada M3 `0509220b91dfdb19d2e8f567eee1b502d229d462`; 479 casos anteriores em SHAs distintos preservados, não reexecutados. Sem alterações aos contratos v1, módulos anteriores ou fixtures anteriores. Gate Windows pendente; M5 condicionado ao resultado. Na raiz revisada após sincronização e conferência do executor: `powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\engineering\Test-TfiPilotM4.ps1 -ExpectedCommit <SHA completo>`. Executar somente suíte Metrics (41 casos previstos), validar identidade/codificação/parser de todo inventário e delta não documental desde M3. Não repetir suítes anteriores sem impacto. M5 somente após gate aprovado.

## Evidência M4

M4 / TFI-F1B-008 aprovado tecnicamente em 02/12/2026 no SHA `4a86d62aef8ff8bfb0ad1a475a13e894ced22007`: Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818, 64 bits; identidade/codificação 49/49, parser 36/36 (21/21 na suíte), Metrics 41/41, exit 0, workspace preservado. Duas execuções equivalentes no mesmo SHA, contabilizadas uma vez. Integração: 37 observações, 36 entregas distintas, 34 criações, uma edição, uma exclusão, duas interrupções, 35 classificações (Greeting=1; Demand=0; Inconclusive=34), replay sem novas contribuições. 479 casos anteriores preservados em SHAs distintos sem reexecução; total acumulado 520. M5 liberado pelo mandato B, ainda não implementado nesta atualização documental; homologação humana B pendente.

Testes futuros de integração real e HTML devem cobrir cultura/fuso divergentes, ambiguidade e virada de dia. Tarefas IA exigem corpus independente por atributo/relação, versão de prompt e regressão, conforme catálogo candidato.

## M5 / TFI-F1B-009 — gate candidato

TFI-F1B-009 / M5: ENG-09 Consolidation 0.1.0 implementado como candidato exclusivamente sintético; 48 asserções previstas na suíte própria, incluindo integração de nove motores, lotes 7/3 e replay. Base funcional M4 `4a86d62aef8ff8bfb0ad1a475a13e894ced22007`; 520 casos anteriores em onze suítes, SHAs distintos, preservados por delta, não reexecutados. Contratos v1, motores anteriores, configurações e fixtures inalterados. Gate Windows PS5.1 pendente. Entrega B ainda não homologada; C não autorizada.

Na raiz de desenvolvimento, `powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\engineering\Test-TfiPilotM5.ps1 -ExpectedCommit <SHA completo>`. Confirmar identidade, codificação e parser de todo inventário, delta não documental restrito aos quatro arquivos M5, suíte Consolidation e integração. Critérios: 48/48, exit 0, lote 7/3 equivalente, replay 37 sem alteração, estoque 33, histórico 35, contagens e denominadores conciliados; workspace preservado. Ver [método e riscos](../architecture/CONSOLIDATION.md). Não houve execução Windows pelo ChatGPT.

## M5-PERF-01 — evidência fracionada e otimização focalizada (02/12/2026)

M5 funcional: 41 casos no diagnóstico direto + 7 pendentes (4 precondições repetidas, 11 asserções na execução seletiva, exit 0, SHA e workspace preservados) no SHA `7747f6a9771673df44656dc1e2f3962e35d0a31b`. O responsável autorizou prosseguir com a otimização e reiterou a regressão seletiva. Aceite formal B continua pendente. As 520 evidências históricas foram obtidas em SHAs distintos; 568 é inventário acumulado de casos, não população simultânea nem regressão executada na versão atual. A integração utiliza 37 observações, 36 entregas, 34 identidades, 36 revisões, 35 classificações históricas, 33 vigentes; 1 saudação, 0 demandas, 34 inconclusivas; lotes 7/3 e replay íntegros. A execução seletiva durou 23min57,55s, dos quais 1017s em consolidações ordinárias; não é SLA nem benchmark controlado. [Issue #11](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/11).

Primeiro candidato PERF: TFI.Contracts 0.1.2, cache privado do catálogo desserializado por conteúdo integral (leitura e UTF-8 estrito mantidos por chamada; API pública independente), índice ordinal de membros com percurso legado para chaves não textuais. Mesmos contratos v1 e invariantes previstos; equivalência ainda depende de teste. Sem alteração da consolidação ou outros motores. Instrumentação de lotes/observações/replay, tempos e executor progressivo. Sem timeout automático, medição de CPU/memória por etapa ou consolidação incremental nesta fase; avaliar após o benchmark. Nenhum ganho aferido ainda. Gate seletivo: Contracts 58 (49 existentes + 9 novos) e Consolidation 48 (dependem do validador modificado); demais suítes mantidas como evidência histórica, sem nova aprovação no SHA PERF. Executar etapas separadas com Test-TfiPilotM5Perf.ps1, -Stage Contracts e -Stage Consolidation; não repetir etapa já aprovada sem alteração de dependência. -Stage Integration (11: 4 precondições + 7 integradas) é reteste focalizado, não substitui os outros 37 casos quando impactados. Regressão mais ampla somente se divergência, alteração semântica, dependência não coberta ou gate final exigir. B permanece sem homologação humana; C bloqueada.

## M5-PERF-04 · seleção por impacto

Executar `Test-TfiPilotM5Perf04.ps1` em Windows PowerShell Desktop 5.1 x64 com `-ExpectedCommit`, `-ExpectedTree` e uma etapa por processo. Contratos, fixtures e produtores vigentes têm identidade verificada. O gate funcional do candidato foi Attention 43/43, Differential 23/23 e Integration 11/11. Profile fornece os controles pareados e Operational seleciona histórico e lote. Preservar as evidências não reexecutadas e a regressão integral M9. [Matriz, critérios e fases](M5-PERF-04.md).
