# Segurança e integridade

Requisito eliminatório: TFI é observador somente leitura. Nenhum script, dependência, adaptador, diagnóstico, teste, limpeza ou atualização poderá criar, alterar, mover, renomear, excluir, truncar, reparar, compactar ou substituir arquivos de Teams ou Outlook. Nenhuma alteração de estado de mensagens/e-mails, leitura, presença, permissões, perfil, configurações ou sincronização induzida. Não copiar bases para contornar restrições, nem aceitar interfaces que exijam escrita ou bloqueio incompatível. Na dúvida, falhar fechado.

Não extrair tokens ou credenciais, interceptar HTTPS, injetar código, elevar privilégio indevidamente, desabilitar EDR/WDAC/AppLocker ou contornar política de execução. Autorização para executar código não equivale à autorização para tratar mensagens. Coleta real depende de autorização específica e teste de efeitos colaterais; estrutura de cache presente não comprova mensagens acessíveis. Na Fase 1B sintética não acessar fontes reais. Aplicar o [gate de ambientes e integridade](EXECUTION-ENVIRONMENTS.md) antes de toda execução.

## Base própria e controle

Princípios: mínimo privilégio, defesa em profundidade, segurança e privacidade por padrão. Raiz operacional candidata em %LOCALAPPDATA%/TeamsFocusIntelligence, fora do Git e de sincronizações não aprovadas. Validar caminhos canônicos, limites, links, junções e reparse points antes de qualquer gravação/expurgo. Proibir configuração que redirecione para origens, repositório ou raiz não aprovada. Avaliar ACL, DPAPI, HMAC-SHA256, criptografia, atomicidade e recuperação. Auditoria sanitizada sem mensagem/segredo. Considerar pagefile, dumps, backups e temporários.

Sem rede externa no núcleo sem IA. IA externa, exportação e destinos futuros dependem de política/autorização. Dashboard local sem CDN, sem mensagem original; HTTP futuro apenas loopback com proteções apropriadas. Não usar execução de texto arbitrário.

## Repositório e gestão

Somente código, documentação e dados sintéticos. .gitignore não substitui inspeção de diffs, segredos e arquivos rastreados. Se detectar informação sensível, interromper publicação e registrar incidente sem reescrever histórico por conta própria. Repositório privado recomendado; mudança administrativa não é feita por agente sem autorização e capacidade.

Gestor futuro consulta apenas camada central autenticada com RBAC, escopos e auditoria; nunca acessa estações, bases locais, caches ou conversas de subordinados. Revogação e proteção contra reidentificação obrigatórias.

Ver [privacidade](PRIVACY.md), [riscos](RISK-MATRIX.md) e [testes](../engineering/TEST-PLAN.md).
