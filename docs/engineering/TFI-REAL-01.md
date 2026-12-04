# TFI-REAL-01 — Viabilidade da fonte Teams e gate exploratório

## REAL-02 — candidato isolado preparado, execução real não liberada (04/12/2026)

04/12/2026 — o responsável autorizou maximizar a preparação do teste corporativo. Inventário humano concluído no recorte ambiental de uma estação, sem publicar valores específicos. Rota candidata (não confirmada pela TI): Microsoft Graph v1.0 delegado por SDK oficial Microsoft.Graph.Authentication já disponibilizado e aprovado, aplicação Entra própria pré-consentida, conta e recursos exclusivos de teste. Candidato isolado `tools/diagnostics/Prova-TFI.ps1`, modo padrão Offline, 10 verificações sintéticas previstas; Preflight local sem importar SDK ou autenticar; Leitura somente com parâmetros e aprovações específicos. GET de um recurso por rodada (chat, raízes de canal ou respostas de uma raiz); escopos Chat.Read ou ChannelMessage.Read.All conforme autorização, rejeição de contexto/escopo divergente; sem escrita, sem instalar módulos ou conceder consentimento pelo script, sem cache Teams, sem token fornecido ao TFI. Uma página até 50 itens, rejeitar paginação/ausência/inconsistência; polling limitado 2–12 ciclos, 15–60s, timeout de requisição 20s/zero retentativas configuradas; baseline e projeção de metadados em memória, saída agregada. Não equivale a cobertura integral, captura durável, monitoramento de jornada ou integração com motores. Autenticação SDK/broker pode produzir efeitos próprios; TI deve aprovar e verificar. Sem RSC implementado neste candidato. Aprovação institucional REAL-01B não autoriza REAL-02. Sem acesso efetivo a Graph, sem teste Windows pelo ChatGPT. Revisão estática, manifesto e ZIP conferidos; parser, 10 casos nativos, dependência SDK e gate institucional ainda pendentes. Pacote TFI-REAL-02-TESTE-CANDIDATO-afd5cd6f.zip (10.676 bytes), SHA-256 b570dcb19c45697aa52d0253fcf29d91268ec9a7e4eacc40505a77fc21bd61da; script SHA-256 afd5cd6f4eb3e794aac47fddb3b28957789fe08b99aae8100ed43ad7c046d23b. Identidade do blob comparada à versão no ZIP; sufixo é hash do script, não versão de produção. Sem GitHub Release, sem Codex, sem modificar motores homologados. #20 aberto; #12 permanece dependente de REAL-02. Próximo gate: parser e autoteste offline em máquina pessoal, depois preflight e aprovação específica de SDK, app, conta, recurso, rede e método pela TI; somente então ensaio de fonte. Não repetir M9.

## REAL-01B — candidato de inventário automatizado (04/12/2026)

Em 04/12/2026, o responsável solicitou automatizar o inventário REAL-01B em PowerShell e reiterou que outras estações equivalentes serão utilizadas. Candidato independente `tools/diagnostics/Inventario-TFI.ps1`, SHA-256 cfd985cd1142ed0321402aa33d49bdd75f311296354350059b464768d26c52d9, UTF-8 com BOM/LF. Comandos: `.\Inventario-TFI.ps1 -Autorizado` (núcleo), `-IncluirTeams` e `-IncluirSQLite` opcionais, somente se cada consulta estiver institucionalmente aprovada. Get-AppxPackage -Name MSTeams restringe a consulta de metadado de pacote ao usuário atual; não acessa diretório nem mensagem. Test-Path verifica exclusivamente presença de winsqlite3.dll na pasta de sistema, sem carregar DLL ou criar banco. Não há rede, escrita intencional, instalação, mudança de política, varredura de cache ou identidade na saída prevista. Em erro, interrompe com etapa/estado sanitizados; ausência de pacote/DLL não comprova ausência de outros tipos de cliente ou capacidade operacional. Modo de linguagem restrito bloqueia sem contorno. O script não certifica compatibilidade, autorização Graph, RSC, EDR ou alcance de dados; esses itens dependem da TI. Reutilizar os mesmos bytes em cada estação, sem identificadores na saída, não extrapolar compatibilidade por build. Dados informados pelo responsável para uma estação: Windows 10.0.26200, build 26200, SO/processo 64 bits; demais verificações pendentes. Não publicar inventários de estações no Git. Candidato revisado estaticamente; parser e teste nativo Windows pessoal ainda pendentes, antes de transferência/execução corporativa; nenhum gate REAL-02 liberado. Sem alterações no runtime, sem Codex.

## REAL-01B — autorização institucional informada (04/12/2026)

Em 04/12/2026, o responsável informou: “autorização institucional aprovada”. Para avanço seguro, registrar a aprovação informada no perímetro imediato REAL-01B (inventário ambiental mínimo), não inferir autorização mais ampla para REAL-02, leitura de mensagens, Graph, acesso a caches, instalação ou execução do TFI. O método, ambiente, janela, canal de transferência e divulgação sanitizada devem corresponder aos efetivamente aprovados pela instituição; não registrar nomes, identificadores ou comprovantes internos no Git. O pacote documental TFI-REAL-01B-v1.0.zip, SHA-256 e2c530678e7fdeb474407ddbf41bad8837553748cf323af95e79eda7e5a2a6ea, permanece o único artefato indicado para esta atividade, sem executáveis. Preferir inventário TI; consultas nativas manuais somente quando abrangidas pela aprovação, em sessão não elevada. REAL-01B passa de aguardando autorização informada a aguardando execução e inventário; não marcar concluído. Próximo gate: parecer sobre rota candidata e aprovação específica REAL-02. Nenhum teste corporativo realizado pelo ChatGPT, nenhum resultado ambiental recebido, sem alterações operacionais ou Codex.

## Pacotes corporativos de validação — não produção (04/12/2026)

Decisão do responsável em 04/12/2026: a máquina corporativa receberá somente pacotes ZIP mínimos de validação, delimitados à atividade autorizada, sem clonar ou transportar o repositório completo. Esses artefatos são candidatos de engenharia para diagnóstico, prova de conceito e homologação controlada, não releases nem versões de produção. A identificação por marco, tentativa, SHA de origem e SHA-256 do pacote/arquivos é rastreabilidade técnica, não numeração de versão comercial. Exemplo futuro: TFI-REAL-02-TESTE-<sha-curto>.zip. Não criar tags, GitHub Releases, instaladores ou atualizadores de produção nesta fase. Não incluir Git, Codex, histórico, suítes de desenvolvimento ou dados desnecessários. Incluir apenas dependências transitivas estritamente necessárias à atividade, ponto de entrada quando aplicável, instruções, manifesto de integridade e configurações exemplificativas sem segredos. Separar código do banco, relatórios e parâmetros pessoais em raiz própria autorizada; preservar dados e configurações nas substituições de candidatos compatíveis, com procedimento de reversão revisado e sem migração implícita. Validar integridade e execução em ambiente pessoal antes de propor teste corporativo; autorização institucional específica permanece obrigatória para transferência, execução e tratamento. Nenhum pacote executável de coleta real está liberado: REAL-01B permanece pendente e REAL-02 depende de gate próprio. Não alterar runtime neste registro.

Em 04/12/2026, o responsável aprovou expressamente a recomendação de homologar M9E com ressalvas, encerrar #17 e preparar REAL-01. Evidências: 1.503 verificações funcionais acumuladas, 156 avaliações semânticas, 120 polls M9C separados; marcador integral M9D e SEM02_GATE sem falhas. Aceita-se a ressalva documental: cabeçalho GATE M9D e três resumos semânticos complementares não recebidos; não se declara regressão semântica integral independentemente comprovada. Não repetir testes para recuperar evidência histórica. Runtime sintético homologado e22eff71a1409beb7655d2e024267cd9e856df02, árvore 12c3de8ba059cc5d147a40cb3a91e0d527288bad; referência esperada M9D 09b3f905a8a85c3a3f714bf9845504e8a0e2de6f, árvore 9ab6b63326cd478f3fcb22dd5a4452dfc99971f5; dossiê M9E 4f0560229e0d4173f80e475067b9b0bfc7176784, árvore 8eccc21d1343d99b48f74a418769ecd979a47754. Preservar todas as ressalvas técnicas do M9E.

REAL-01 (#20) autorizado apenas para preparação documental, diagnóstico de viabilidade e protocolo de exploração. Aprovação do produto não equivale a autorização institucional para estação, tenant, instalação, consentimento de aplicativo ou tratamento de mensagens. Inventário corporativo condicionado a autorização específica; primeira leitura controlada somente em REAL-02 mediante gate próprio. Sem Codex, sem alteração executável, sem sondagem de clientes ou coleta real. Não antecipar Outlook, agenda, IA ou paralelismo.

[Issue #20](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/20). RF-001, RF-003, RF-012, RF-014, RF-017 e RNF-001/002/003/006/007/010. Aplicar [gate de ambientes](../governance/EXECUTION-ENVIRONMENTS.md), [segurança](../governance/SECURITY.md) e [privacidade](../governance/PRIVACY.md). Nenhum cliente, tenant ou estação foi inspecionado pelo ChatGPT.

## REAL-01A — matriz documental

| Alternativa | Dependências e parecer |
|---|---|
| Graph v1.0 delegado | Chat.Read para chats; ChannelMessage.Read.All para canais; consentimento, acesso condicional e escopo institucional. Rota preferencial para avaliação, não testada. Respostas de canal exigem tratamento próprio. |
| Graph com consentimento específico de recurso (RSC) | ChatMessage.Read.Chat e ChannelMessage.Read.Group em contexto de aplicação, instalação e consentimento conforme política. Avaliar laboratório limitado; não solicitar acesso de tenant inteiro. |
| Notificações Graph | Criação, atualização e exclusão; assinaturas, renovação e infraestrutura de entrega. Avaliar futuramente em REAL-04; não criar agora. |
| Interface local oficialmente suportada | Hipótese em aberto, depende de identificação positiva pela TI, autorização e prova de cobertura e não interferência. |
| Cache ou armazenamento interno, credenciais, interceptação ou automação invasiva | Não autorizado; não usar como fallback a consentimento negado. |

Fontes públicas consultadas em 04/12/2026, revalidar antes da implementação:
- [Graph: mensagens de chat](https://learn.microsoft.com/en-us/graph/api/chat-list-messages?view=graph-rest-1.0)
- [Graph: mensagens de canal](https://learn.microsoft.com/en-us/graph/api/channel-list-messages?view=graph-rest-1.0)
- [Graph: chatMessage](https://learn.microsoft.com/en-us/graph/api/resources/chatmessage?view=graph-rest-1.0)
- [RSC](https://learn.microsoft.com/en-us/microsoftteams/platform/graph-api/rsc/resource-specific-consent)
- [Notificações](https://learn.microsoft.com/en-us/graph/teams-changenotifications-chatmessage)
- [Visão geral Graph Teams](https://learn.microsoft.com/en-us/graph/api/resources/teams-api-overview)

A hipótese de acesso local via PowerShell não foi comprovada. A existência de arquivos de cache não demonstra mensagens acessíveis, cobertura ou segurança. Não abrir, copiar ou inspecionar caches, bancos, logs, armazenamento WebView ou credenciais de clientes corporativos. Ausência de instalação não implica autorização. Se a TI identificar interface local oficialmente suportada, avaliar em mandato separado. Graph exige autenticação autorizada e rede Microsoft; eventual exceção de rede exige aprovação própria, com adaptador isolado e processamento analítico/HTML locais. Conta pessoal não substitui tenant corporativo de teste; os endpoints citados não suportam acesso delegado de conta pessoal. Verificar cobertura, tipos de conversa, respostas, federação e limites; não presumir acesso universal.

## REAL-01B — primeiro diagnóstico corporativo

Pode começar quando TI/Segurança autorizar expressamente o inventário mínimo. Antes, somente solicitar aprovação, consultar documentos públicos e preparar dados fictícios. Não instalar, baixar ou transportar TFI ao ambiente corporativo por inferência de aprovação do produto. Preferir inventário fornecido pela TI ou ferramentas nativas previamente aprovadas. Se script for necessário, publicar posteriormente versão e hash exatos, revisar operações e validar em ambiente pessoal antes de solicitar execução corporativa.

Solicitar TI/Segurança e Privacidade, conforme política: responsável, estação/tenant de teste, finalidade, duração, pessoas autorizadas, método, evidência permitida, retenção, revogação, restrições e canal interno de resultados. Separar autorização de inventário da autorização de tratamento de mensagens.

| Inventário mínimo após autorização | Resultado sanitizado permitido |
|---|---|
| Windows, arquitetura, PowerShell Desktop, .NET | Versões, x64; sem nome de máquina/usuário |
| Teams desktop | Família/versão por inventário ou interface oficial |
| Política de execução, WDAC/AppLocker/EDR e distribuição | Permitido/restrito/desconhecido, informado pela TI |
| Integração Entra/Graph delegado/RSC, MFA e consentimento | Possível/não permitido/em avaliação, sem token ou IDs |
| Rede Graph | Permitido/restrito/desconhecido; sem sondar rede |
| SQLite WindowsNative e raiz própria futura | Disponível/autorizável/desconhecido; não criar base ou carregar DLL agora |
| Tenant, contas e chats/canais exclusivos de teste | Disponível/indisponível, sem identificadores |

Resultados ficam em canal interno aprovado; compartilhar no Git/ChatGPT somente conclusão geral expressamente liberada. Não enviar mensagens, nomes, e-mails, UPNs, IPs, IDs, paths internos, logs, capturas, caches ou segredos. Interromper em acesso negado, política impeditiva, efeito inesperado ou ampliação de escopo. Não contornar. Critério: inventário autorizado e rota candidata indicada pela TI, ou NO-GO documentado. Compatibilidade de Windows não comprova acesso a mensagens.

## REAL-01C — protocolo preparado para futura REAL-02

Execução não autorizada. Proposta: ambiente de teste aprovado, participantes informados, um chat individual, um chat em grupo e um canal de teste, somente mensagens fictícias. Participantes enviam/editam/excluem/respondem pela interface normal; o TFI exclusivamente observa. Primeira leitura exige autorização própria de tratamento, método, versão de código, janela, rede e critério de parada. Sem escrita pelo TFI, sem permissões de escrita, sem IA, sem corpo persistido, sem anexos.

| Caso | Evidência esperada |
|---|---|
| Novas mensagens em cada tipo autorizado | Identidade, timestamp UTC, origem/tipo, latência descritiva |
| Edições e exclusões | Revisão/tombstone quando observáveis; ausência explicitada |
| Respostas, menções e ausência de texto | Relações e disponibilidade, sem imputação |
| Repetição, paginação e retomada | Reconciliação, nenhuma duplicação, lacunas explícitas |
| Indisponibilidade, revogação e limites | Falha explícita, sem avanço indevido ou zero inventado |
| Observador sem ação no cliente | Comparação independente antes/durante/depois de estado de leitura, presença, configuração e efeitos atribuíveis, sob supervisão aprovada |

Definir manifesto sintético e contagem independente antes do ensaio. Exigir reconciliação dos casos obrigatórios observáveis e zero efeito indevido atribuível ao TFI no escopo ensaiado, sem alegar garantia absoluta. Efeito incerto, necessidade de escrita/escalada ou ampliação de escopo bloqueiam. Cobertura parcial exige parecer limitado ou NO-GO. Não criar SLA real com ensaio pequeno.

## Impacto e sequência

ENG-01 hoje restringe composição a Teams/Synthetic, callback confiável síncrono, sem timeout/preempção e indisponibilidade sintética que avança um passo. Fonte real exige revisar semântica de espera/retentativa sem avanço, cursor, supervisão, paginação, eventos atrasados, revogação, rede, cobertura e segregação. Não ativar Real por simples alteração de parâmetro. Mapear capacidades e campos dos contratos atuais, desconhecidos/indisponíveis/não aplicáveis; não alterar v1 sem análise e aprovação. UTC internamente, São Paulo na apresentação, origem/instância/grupo; início prospectivo padrão como objetivo, histórico somente autorizado e parametrizável. Persistir derivados mínimos somente mediante autorização e retenção própria. Preservar evidências M9 e testar apenas deltas e integrações impactadas.

| Marco | Situação |
|---|---|
| REAL-01A análise documental | Concluída; rotas candidatas não testadas |
| REAL-01B inventário | Bloqueado até autorização institucional |
| REAL-01C protocolo | Preparado para revisão, não autorizado para execução |
| REAL-02 prova de leitura e efeitos | Gate próprio obrigatório |
| REAL-03 adaptador e integração | Futuro, condicionado a REAL-02 |
| REAL-04 monitoramento incremental | Futuro |
| REAL-05 piloto integrado | Futuro; não equivale a implantação |

GO apenas para tramitar autorização e completar REAL-01. Preservar #12, #9, #18, #19, IA opcional e baseline UX. Escritor único ChatGPT/GitHub. Sem Codex.
