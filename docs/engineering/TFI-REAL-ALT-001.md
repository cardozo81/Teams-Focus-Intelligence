# TFI-REAL-ALT-001 — motor isolado de aquisição local, candidato P0

## 07/12/2026 — encerramento técnico 7E.3 e ALT-001 (fundação)

Execução humana Windows PowerShell Desktop 5.1.26100.9818, Windows 10.0.26300.0, dois candidatos em worktrees independentes: ALT `087dc518d61605b82958847801300a4dc4b4c40b` árvore `1ec6a7624742cea96862ba4222c9279d2239ce5b` (59 checks, exit 0, 11,14 s); PERF `53f8d5c87dee6668d1b8727e6f975aac862741b2` árvore `4456d2879bd014d1f16873bfd0e92a649233b23c` (Metrics 41/41, Consolidation 48/48, gate 37 checks, exit 0, 281,50 s). 224 verificações anteriores preservadas. Integração Git por merge de deltas disjuntos, sem alteração dos blobs executáveis testados. Não afirmar execução nativa da árvore combinada, nem somar checks como casos únicos.

Pipeline 70/70 completo, canônico `beb1ad477f784b6a01073f531f57fa1bbed402fadb280d2da911a74e90b6ff0d` idêntico a 7E.2. Parede 112,239 → 80,459 s (28,31% menor); P50 processamento por lote 10.540,826 → 7.433,734 ms; não é benchmark contemporâneo controlado, 7E.2 sem instrumentação, variação ambiental não isolada. Perfil novo: Metrics 30,418 s, ConsolidationEnvelope 25,513 s, 73,99% do tempo contabilizado (75,586 s); não atribuir toda diferença frente ao perfil parcial antigo (42/70, CPU/condições diferentes) às mudanças. SHA256 perfil `67A1BCC96B73670B905D96F5BDF2369A03D11DCCE1F3FA38F1E978B18A2D69C4`. Supervisor orçamento 5 s: 7 observações, uma rodada, admissão encerrada após lote, loop/drenagem 8,564 s, parede 16,889 s, relatório final e fila zero verificados; SHA256 `FACE3D65447A78669C9B58FD0A0F470A9FCB84DCD0263B36826EBF142749C318`. 250/1000 integrados pendentes; heartbeat independente, estagnação intrachamada e recuperação plena residuais.

ALT: paridade Collection Teams e contratos Outlook/duas agendas, quatro rotas, bloqueios, cursor, arquivo ocupado/truncado, tombstone explícito, somente feed fictício. Não está acoplado ao supervisor operacional; nenhum decodificador nativo comprovado. Próxima prioridade P0 #22: viabilidade real por superfície e interface oficialmente suportada (Outlook clássico primeiro candidato, Teams/cache não comprovado), laboratório fictício autorizado; preparar integração versionada sem falsificar SourceMode. Sem varredura de perfil, acesso a cache protegido, instalação corporativa, migração ou contorno de autorização. REAL-02 Graph NO-GO. Não repetir gates aprovados sem impacto. 7F/8A/8B/8C reordenadas após viabilidade de entrada; capacidade integrada residual pode ser aferida após mudanças relevantes, sem interromper investigação P0. Aceite visual 7D/revisão cega pendentes conforme registros anteriores.


## Decisão do responsável (07/12/2026)

Issue #22. Seleção Auto por superfície: ambos TenantId/ClientId ausentes → Local; ambos UUIDs válidos → Graph; par incompleto/inválido → erro. Graph negado não ativa Local por fallback. Modo explícito Local, Graph ou Synthetic. Configuração e habilitação são distintas de autorização e capacidade. Padrão prospectivo de escolha Local, não mudança silenciosa dos bundles operacionais sintéticos existentes. Nenhuma leitura real liberada.

## Configuração proposta para a Central #21

Referência separada `config/acquisition.example.json` (não importada pelo runtime vigente). Quatro registros independentes: TeamsMessages, OutlookEmail, TeamsAgenda, OutlookAgenda.

| Campo | hint_ — aplicação prática |
|---|---|
| Enabled | Ativar intenção de uso desta superfície; não concede acesso. Padrão falso. |
| Mode | Auto resolve pelo par de IDs; Local não utiliza autenticação Graph própria; Synthetic somente laboratório explícito. |
| TenantId / ClientId | Identificadores locais do app aprovado. Ambos vazios no modo Local; ambos válidos para Graph. Nunca segredo/token. |
| LocalDirectory | Diretório escolhido pelo usuário e aprovado para o provedor. Não sugerir raiz do perfil, cache ou banco como fonte verdade sem qualificação. |
| LocalFormat | Unspecified exige configuração; ApprovedFeed indica feed documentado, ainda depende de liberação; NativePending indica formato nativo não qualificado. |
| InstanceId | Identidade estável da fonte física; não unir por caminho/assunto. Separar superfície de calendário compartilhado. |

Futura UX: Configurações → Canais e fontes → superfície → modo → diretório e formato → diagnóstico/estado/cobertura. Seleção local não inicia varredura; estado Não configurado, Aguardando autorização, Decodificador não qualificado, Disponível, Ocioso ou Indisponível; zero observado não significa zero real. Manter caminho e IDs somente localmente. Nenhum campo já inserido na Central ou no bundle governado.

## Motor inicial

`src/adapters/input/TFI.Source.Local` possui roteador declarativo e leitor limitado de feed JSONL fictício em pasta nova `%TEMP%/tfi-local-alt-<guid N>/tfi-feed.jsonl`. Cabeçalho TFI.LocalFeed/1.0, Mode SyntheticLab, Surface, InstanceId; uma linha por registro Sequence (1..N), Payload (objeto). UTF-8 estrito sem BOM, LF final, 4 MiB/6000 registros, lote <=100. Leitura explícita de um arquivo conhecido, não enumera diretórios nem clientes. Rejeita UNC/reparse observável e arquivo em escrita; não é sandbox contra alteração concorrente maliciosa. Hash SHA-256 do prefixo confirmado detecta truncamento/substituição; falha não propõe avanço, ociosidade não encerra acompanhamento. Payload fica em memória, não é impresso. Não interpreta exclusão de arquivo como evento. Sem escrita, rede, credenciais ou arquivo nativo.

O leitor não é decodificador de OST/PST, IndexedDB/LevelDB ou cache Teams/Outlook; não captura mensagens reais. A fronteira a adaptar é Collection/SourcePort para Teams, Get-TfiOutlookBatch e Get-TfiCalendarBatch para demais superfícies. O gate demonstra a passagem de um lote fictício pela fronteira Collection existente, sem falsificar a identidade de dados reais. Os contratos v1 e módulos persistentes atuais restringem a origem sintética. Produção exige contrato/porta versionados e integração independente por domínio, sem mudança de schema existente ou reuso de cursor entre modos.

## Viabilidade nativa a qualificar

Teams: a documentação Microsoft descreve dados de cache IndexedDB, não promete API de leitura, completude ou identidade. Nenhum caminho de cache é fonte verdade comprovada. Outlook clássico: avaliar Object Model/MAPI suportado em sessão autorizada, eventos e reconciliação de pasta/calendário; OST/PST não são feed de mudanças por si. Novo Outlook: COM/VSTO não suportados; investigar interfaces autorizadas sem pressupor equivalência. Agenda Teams/Outlook: distinguir superfície e calendário físico, identidade/recorrência/revisão, não somar intervalos duplicados. Em todos os casos monitoramento físico não equivale a mensagem nova. Qualquer laboratório nativo depende de autorização específica, mensagens fictícias, interface permitida, não interferência e medição de cobertura. Sem extração de credenciais, caches protegidos, contorno de política ou varredura de perfil.

Referências oficiais consultadas em 07/12/2026: https://learn.microsoft.com/microsoftteams/new-teams-vdi-requirements-deploy ; https://learn.microsoft.com/en-us/office/client-developer/outlook/selecting-an-api-or-technology-for-developing-solutions-for-outlook ; https://learn.microsoft.com/en-us/office/vba/api/outlook.application.newmailex ; https://learn.microsoft.com/en-us/office/dev/add-ins/outlook/one-outlook ; https://learn.microsoft.com/dotnet/api/system.io.filesystemwatcher .

## Gate e governança

Candidato isolado da main homologada, sem alterações nos motores existentes. Não promover sem parser e provas nativas seletivas. REAL-02 Graph NO-GO permanece; ALT não é contorno de autorização. O perfil 7E.3 terminou 42/70 TimeBudget: preservar arquivo parcial, extrair intervalos existentes antes de otimizar, não repetir 224 casos anteriores. Não confundir ALT com homologação do produto.
