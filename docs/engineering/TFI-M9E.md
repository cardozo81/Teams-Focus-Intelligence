# TFI-M9E — Dossiê de encerramento do piloto sintético (candidato à decisão)

## Decisão vigente — M9E homologado com ressalvas / REAL-01 (04/12/2026)

Em 04/12/2026, o responsável aprovou expressamente a recomendação de homologar M9E com ressalvas, encerrar #17 e preparar REAL-01. Evidências: 1.503 verificações funcionais acumuladas, 156 avaliações semânticas, 120 polls M9C separados; marcador integral M9D e SEM02_GATE sem falhas. Aceita-se a ressalva documental: cabeçalho GATE M9D e três resumos semânticos complementares não recebidos; não se declara regressão semântica integral independentemente comprovada. Não repetir testes para recuperar evidência histórica. Runtime sintético homologado e22eff71a1409beb7655d2e024267cd9e856df02, árvore 12c3de8ba059cc5d147a40cb3a91e0d527288bad; referência esperada M9D 09b3f905a8a85c3a3f714bf9845504e8a0e2de6f, árvore 9ab6b63326cd478f3fcb22dd5a4452dfc99971f5; dossiê M9E 4f0560229e0d4173f80e475067b9b0bfc7176784, árvore 8eccc21d1343d99b48f74a418769ecd979a47754. Preservar todas as ressalvas técnicas do M9E.

REAL-01 (#20) autorizado apenas para preparação documental, diagnóstico de viabilidade e protocolo de exploração. Aprovação do produto não equivale a autorização institucional para estação, tenant, instalação, consentimento de aplicativo ou tratamento de mensagens. Inventário corporativo condicionado a autorização específica; primeira leitura controlada somente em REAL-02 mediante gate próprio. Sem Codex, sem alteração executável, sem sondagem de clientes ou coleta real. Não antecipar Outlook, agenda, IA ou paralelismo. [Mandato REAL-01](TFI-REAL-01.md).

## 1. Parecer e escopo

M9D: recebido em 04/12/2026 o trecho final da execução humana, Run f59e20e95bb743a8, TFI_M9D_STAGE_OK SEM02 exit=0 ms=38308 workspace=preservado e TFI_M9D_EXECUTION_OK etapas=10 verificações=127 avaliações=156. O orquestrador só emite o marcador integral após os gates de identidade e as dez etapas com marcadores e contagens exigidos. Isso sustenta a conclusão funcional e do gate histórico SEM02 (Failures=[]; 44 conhecidos, 22 novos, 2 controles legados; integração 2 mensagens, 1 demanda, 1 inconclusiva). SEM02 New coincide com a referência histórica: 13/22 categorias, 10/22 abstenções, cobertura 12/22, demanda TP/FP/TN/FN 11/0/10/0 (1 excluído), alerta 7/0/15/0, P1 1/0/21/0, P2 6/0/16/0. Precisão, recall e F1 binários 1 nos recortes rotulados; não equivale a acurácia categórica ou real. O trecho não contém cabeçalho de ambiente/SHA/árvore, SEM_SUMMARY dos dois perfis e SEM02_SUMMARY Known; associação ao candidato 09b3f905a8a85c3a3f714bf9845504e8a0e2de6f decorre da sequência de execução e do protocolo, não de cabeçalho diretamente recebido. Comparação semântica integral pendente de evidência complementar do mesmo Run; sem reexecutar suítes. Total acumulado 1.503 verificações funcionais, 156 avaliações semânticas e 120 polls M9C separados, em referências próprias.

Parecer: GO com ressalvas para preparar o encerramento documental e submeter o piloto sintético à decisão humana, condicionado à conferência documental indicada na seção 7. Não é homologação final, autorização de fase real ou declaração de qualidade semântica suficiente em produção. Não alterar runtime, baseline, configuração padrão, testes ou ferramentas nesta etapa. Escritor exclusivo ChatGPT/GitHub; sem Codex. Nenhuma execução Windows independente pelo ChatGPT.

## 2. Manifesto de evidências

| Evidência | Commit | Árvore | Resultado |
|---|---|---|---|
| M8 funcional homologado | e22eff71a1409beb7655d2e024267cd9e856df02 | 12c3de8ba059cc5d147a40cb3a91e0d527288bad | 54 verificações distintas históricas; aceite humano de atalhos, navegador e retomada (621 polls) |
| M9A Contracts/Synthetic | 52d8071b3b59f46c0ec03541cd1ff4e891dc70b9 | df28b10a979a78cfd5eae82c609ae669ede8759f | 108/108 |
| M9A restante | 6683ead67343b9162e757b5155e5da5baf7a2219 | b4309669d4004f6ca5fc9eb23e37b902fd4ef643 | 537/537 |
| M9B | 2310bbf9ffc149f6d792dcbb9ffa1d32aa62e2d9 | df893c0321d240697dd20bc7ba742ba8e8dbbd1c | 571/571 |
| M9C | a1409138b12f69ee1277c017099c08dd2a2332bd | be62c0eb555c57f4e4009a1964e7bd6c9690903b | 160/160 + 120 polls separados |
| M9D (referência esperada do Run recebido) | 09b3f905a8a85c3a3f714bf9845504e8a0e2de6f | 9ab6b63326cd478f3fcb22dd5a4452dfc99971f5 | 127/127 segundo marcador integral; 156 avaliações, gate SEM02 sem falhas; cabeçalho e resumos complementares pendentes |

Referências Git conferidas pela API, com identidade exata dos seguintes objetos em todas as seis árvores: src 4b1a56142e58796593fa04dcfa8955b22fd87602; config 64baa216cfbe0ae286a7699475e0680e853898f8; contracts e4ac4df0cba815cdf6c4ccff5e9aaa734d333bb3; synthetic-data a7c70f16c1777781602f2654a85afd3aaa092198; Start-TFI.ps1 e06d100f543fbec887aa74a1be49f3f0f31cec10; .gitattributes 22d295f0a5c15589b05104d20b72535d8a1671b2. Comparação M8 → M9D: somente documentação, três orquestradores M9, três executores novos de teste e correção de expectativa de versão da fundação; nenhum runtime, fixture, contrato, config ou baseline modificado. A referência funcional homologada permanece M8 até decisão final. Baseline TFI-UX-BASELINE-001 SHA-256 af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938. Evidências detalhadas M9A/B/C no [mandato C3](TFI-PILOT-001-C3.md); M9D no [protocolo](TFI-M9D.md). Não somar aprovações históricas M8/C1/PERSIST ao total M9, nem tratar avaliações como acertos.

## 3. Matriz de requisitos versus evidências

Classificação: S = evidência suficiente no perímetro sintético demonstrado, sem extrapolação; P = parcial/condicional, limitação explícita; F = futuro ou fora do escopo. Esta matriz é uma avaliação técnica para decisão, não alteração de requisitos nem aceite humano.

| Requisito | Evidência principal | Situação e limite |
|---|---|---|
| RF-001 | M9A Foundation/Collection, capacidades sintéticas | P — descoberta real e integridade da fonte não comprovadas |
| RF-002 | M9A Synthetic/Collection/Integrity | S — fonte reproduzível |
| RF-003 | M9A Normalization/Integrity/Incremental | S — duplicatas, revisões, replay |
| RF-004 | M9A Configuration; M9D Personalization | S — precedência e vigência no laboratório |
| RF-005 | M9A MessageAnalysis/Classification; M9D SEM01/02 | P — funcionamento, acurácia insuficientemente demonstrada; comparação completa pendente |
| RF-006 | M9A Attention/AttentionIncremental; SEM02 | P — intenção simulada, perdas semânticas; alerta operacional real não validado |
| RF-007 | M9A Metrics/Consolidation; M9B Vertical; M9D M6 | S — reconciliação e unidades sintéticas |
| RF-008 | M9D M6/M7B/Fix/Refresh | S — indicadores e relatório local sintético |
| RF-009 | M9D M6, IA Disabled; arquitetura | P — funcionamento sem IA; provedor operacional, fallback de integração e qualidade futura |
| RF-010 | Contratos M9A e Personalization M9D | P — feedback estruturado e configuração; ciclo completo de avaliação humana não demonstrado |
| RF-011 | M9B Schema/Vertical/Recovery/Capacity/Interop | S — base própria, recuperação e retenção dentro do horizonte seguro; sem dados reais |
| RF-012 | M9A Normalization/Consolidation; M9D M6/M7 | P — origem sintética segregada e canais futuros explícitos; multicanal real futuro |
| RF-013 | ADR-073 | F — camada central/RBAC |
| RF-014 | ADR-067/068 | F — bloqueado por viabilidade, autorização e prova de integridade |
| RF-015 | Catálogo AI-TASKS-AND-PROMPTS, issue #1 | F — multiprovedor |
| RF-016 | M9A Configuration/MessageAnalysis/Classification; M9D Personalization | S — personalização sintética, validação e versão; limitações semânticas preservadas |
| RF-017 | M8 aceite humano; M9D Monitor/Integration/Refresh/Personalization | S — entrada única, retomada e atalhos em laboratório |
| RF-018 | M9D M7A/M7B/Fix/Refresh; matriz baseline | P — interatividade, offline, proteção e filtros; aceite visual integral/WCAG pendentes |
| RNF-001 | M9B segurança de raiz; ambiente sintético | P — não acessa aplicativos reais, sem prova de não interferência real |
| RNF-002 | M9B persistência; M9D M7B/SEM02 | S — no corpus sintético e saídas ensaiadas; não autoriza dados reais |
| RNF-003 | M9A/B/D, IA Disabled, página offline | S — núcleo sintético sem IA/rede externa |
| RNF-004 | Gates nativos M9A/B/C, marcador M9D | S — PS5.1 x64; PS7 complementar não afirmado; cabeçalho D pendente |
| RNF-005 | M9A Foundation/contratos e suítes modulares | S — arquitetura e contratos ensaiados |
| RNF-006 | M9C Benchmark/Operation | P — limites do laboratório aprovados, não jornada real |
| RNF-007 | M9D M6/Fix/M7B | S — estados distintos de zero e denominadores |
| RNF-008 | Manifesto, gates, issue #17 | P — aceite final e evidência complementar pendentes |
| RNF-009 | M8/M9D raiz individual; ADR-073 | P — operação individual sintética; RBAC central futuro |
| RNF-010 | M9B Interop e M9C Operation | S — WindowsNative padrão, Embedded autorizado opcional; dependências de navegador/Node apenas engenharia |

IDs prefixados TFI- no catálogo oficial [REQUIREMENTS](../requirements/REQUIREMENTS.md). Metas preliminares de 95% cobertura, 85% precisão de alerta, 95% detecção crítica e 40% redução potencial de triagem não são metas universalmente demonstradas, nem resultados deste piloto. Reconciliação e replay sintéticos não demonstram produtividade ou redução causal.

## 4. Avaliação semântica e riscos

| Recorte | Categoria | Abstenção/cobertura | Demanda | Alerta | P1 |
|---|---|---|---|---|---|
| SEM01 Default histórico | 16/44 | 30/44; 14/44 | recall 50% | recall 28,57% | 1/4 |
| SEM01 Complementary histórico | 16/44 | 30/44; 14/44 | recall 50% | recall 35,71% | 2/4 |
| SEM02 Known histórico | 23/44 | 24/44; 20/44 | 17/20 | 11/14 | 3/4 |
| SEM02 New atual | 13/22 | 10/22; 12/22 | 11/11 | 7/7 | 1/1 |

SEM02 New: nove Informational classificados Inconclusive, um Inconclusive corretamente mantido, um ExclusiveGreeting correto e onze OperationalDemand corretos. Nenhum FP/FN binário nos recortes rotulados, um caso de demanda excluído, P2 6/6. Integração 2 mensagens (1 demanda, 1 inconclusiva), ConfigurationVersion cfg-733783907e3b539c715cd8e73e05dd2ed25507e339e8b3f3223c74749011db9b; SEM02_GATE Failures=[]; 68 observações, 37339 ms no executor e 38308 ms na etapa. Gate B pendente na saída é mensagem legada, sem reabrir B. Resultados New correspondem aos históricos. Não assumir igualdade dos demais recortes sem seus resumos. Corpus principal histórico 34/35 inconclusivas. Perfis SEM02 opcionais e IA desligada por padrão. Corpus sintético não rotulado por humanos independentes; não somar recortes sobrepostos.

| Risco/limitação | Consequência | Tratamento |
|---|---|---|
| Fonte real Teams, arquivos locais e autorização | Não demonstrada integridade ou cobertura | Bloqueio absoluto de coleta real; mandato separado |
| Carga contínua multihora e navegador | Estabilidade, latência e recursos reais desconhecidos | M9C finito não inclui navegador; novo ensaio somente quando autorizado |
| Benchmark 1.000 observações | Não representa mensagens simultâneas nem análises integrais | Não extrapolar SLA |
| Classificação heurística e corpus sintético | Demandas/P1 omitidos; baixa cobertura, erros de categoria | Abstenção explícita, revisão humana, perfil opcional; futura rotulação independente |
| Baseline visual integral, WCAG AA, eixo ordinal | Aceite estético/acessibilidade e interpretação temporal incompletos | Ressalvas C1 preservadas; não declarar certificação |
| Retenção e replay | Expurgo inseguro pode invalidar deduplicação | Respeitar horizonte seguro, backup e prova de recuperação |
| Política e dependências | Bloqueio de Add-Type, Node, navegador ou DLL | Falhar fechado, não instalar nem contornar política; WindowsNative padrão |
| Multicanal, Outlook, agenda e IA | Capacidade não implementada/provada | Issues futuras, sem antecipação, IA opcional |
| Implantação corporativa/privacidade | Sem autorização institucional | Não executar em estação corporativa; escopo sintético pessoal |
| Evidência M9D parcial no chat | Cabeçalho e regressão semântica integral não conferidos diretamente | Complementar console do mesmo Run, sem nova execução |

## 5. Operação e dependências

Ambiente de referência validado nos gates anteriores: Windows 10.0.26300.0, Windows PowerShell Desktop 5.1.26100.9818 x64, .NET Framework Release 534296, FullLanguage, RemoteSigned efetivo, conta sem elevação e disco fixo. SQLite WindowsNative 3.53.4 (winsqlite3.dll Microsoft/System32), Embedded 3.54.1 apenas pacote aprovado e hash fixado; Node e Chrome/Edge existentes exclusivamente para testes de navegador. Sem instalação, acesso corporativo, rede externa operacional ou IA. Confira [guia M8](TFI-M8-OPERACAO.md), [guia SQLite](TFI-PERSIST-02-OPERACAO.md) e [governança](../governance/EXECUTION-ENVIRONMENTS.md).

Na raiz do checkout pessoal, confirme main/origin/main, SHA e árvore autorizados, workspace limpo, identidade física e política. Sincronização só fast-forward. Use Start-TFI.ps1 no laboratório próprio sintético; padrão m8-demo. Novo início inclusivo opcional por -FromUtc em UTC, somente em laboratório novo. A retomada usa cursor persistido, não reinicia histórico. Atalhos H (selecionar HTML), R (relatórios), C (raiz), D (dicionários), A (estado), S (encerramento cooperativo). Abra report.html manualmente; fechar navegador não encerra monitor. O catálogo finito termina Completed e não produz chegadas reais. Ajustar somente parâmetros próprios autorizados; não editar versões Git no uso. Raiz de armazenamento LocalApplicationData/TFI-PERSIST-02, ACL protegida. Não reconhecer lacunas que não sejam as sintéticas deliberadas.

## 6. Recuperação e reversão

Em falha, parar sem apagar base, cursor, WAL ou evidências; não executar concorrente no mesmo laboratório. Verificar diagnóstico, fronteiras crítica/analítica, backlog, espaço, integridade e política. Reabrir o mesmo nome com Start-TFI.ps1 quando a causa estiver resolvida e comparar versão, cursor e totais. Drenagem administrativa apenas pelo procedimento documentado -DrainOnly, respeitando orçamento e retenção. Backup-TfiPersistence e Restore-TfiPersistence exclusivamente em raízes próprias e destino novo, conforme o guia PERSIST-02; confirmar integridade e fronteiras antes de usar cópia; não restaurar sobre origem, trocar DLL com conexão ativa, ou editar SQLite diretamente. Em falha de identidade, segurança ou recuperação, bloquear e investigar. Reversão de código exclusivamente commit revert revisado e autorizado, sem force-push, reset destrutivo ou limpeza de bases. Este lote é exclusivamente Markdown; nenhuma migração ou reversão funcional necessária.

## 7. Condições de decisão e encaminhamento

Recuperar do console/log existente do Run f59e20e95bb743a8 o cabeçalho GATE M9D (SHA/árvore/ambiente, arquivos/parser), as duas linhas SEM_SUMMARY (Default e Complementary) e SEM02_SUMMARY Known. Se existirem, conferir também IDs semânticos em caso de divergência. Não repetir 1.503 verificações nem 156 avaliações para recuperar informações já produzidas. Se evidência detalhada irrecuperável, registrar limitação e decidir explicitamente se o marcador integral e gate histórico bastam para aceite restrito ou autorizar somente reteste focal necessário. Não apresentar regressão semântica integral como comprovada antes da comparação. Após parecer revisado e decisão explícita do responsável, registrar homologação sintética com ressalvas, manter manifesto e encerrar issue #17; nenhuma fase real liberada por consequência. Manter próximas ondas Teams real, Outlook e agendas, inteligência ocupacional, paralelismo e IA subordinadas a mandatos separados.
