# Arquitetura do TFI

Estado: fundação documental, contratos v1 e adaptador sintético implementados; ENG-01 mínimo homologado para avanço (35/35); ENG-04/Policy mínimo homologado para avanço (52/52); ENG-02 mínimo homologado para avanço (51/51); ENG-03 mínimo implementado e validado localmente (62/62), homologado para avanço. Fundação homologada para avanço em PS5.1; demais motores ainda não implementados.

## Estratégia

Monólito modular com portas e adaptadores, dependências acíclicas e orquestração explícita. Independência é lógica e testável, não um processo por motor. Aplicação Personal local, com evolução para N usuários independentes e M gestores autorizados. Manager e Administration são futuros, sem dependências na PoC.

Fluxo por canal: política + capacidade + configuração efetiva → fonte autorizada → coleta → normalização → integridade → análise da mensagem → classificação determinística → decisão de atenção → contribuição de métricas → consolidação → persistência própria → insights → relatório. Enriquecimento IA opcional, posterior ou seletivo, com validação e reconciliação; não bloqueia alertas iniciais. Adaptadores de saída emitem alertas e apresentam resultados. Feedback estruturado alimenta avaliação e futura parametrização.

## Dependências

- Aplicação (composition root) instancia orquestração, motores, portas e adaptadores explicitamente. Resolver política e snapshot mínimo de configuração antes de produzir CanonicalEvent, que exige as versões de política, configuração e perfil.
- Orquestração chama contratos, políticas, motores e portas injetadas; não classifica nem conhece particularidades de fornecedores.
- Motores dependem de contratos e entradas explícitas, não de adaptadores concretos, UI, provedor de IA ou caminhos operacionais.
- Adaptadores implementam portas; serviços de persistência/auditoria/lifecycle não decidem significado das métricas.
- Perfil semântico por canal; falha de uma fonte não invalida histórico nem outros canais. Não criar descoberta automática de módulos.
- Importação não inicia coleta, rede, gravação, monitoramento ou outro motor operacional. Estado explícito, filas limitadas, idempotência, processamento incremental e erros sanitizados.

## Layout alvo, não existente

Raiz: AGENTS.md, README.md, CHANGELOG.md, .gitignore, .editorconfig, .gitattributes; Diagnose.ps1 somente se o original for recuperado. A fundação contém docs/architecture, requirements, data, governance, engineering e project.

Evolução sob demanda:
- contracts/v1: schemas e exemplos canônicos.
- config: padrões e perfis de canal, sem dados efetivos.
- src/apps/Personal: composição e ponto de entrada.
- src/modules/TFI.<Responsibility>: manifestos e implementação real.
- src/adapters/input/TFI.Source.Synthetic, depois Teams autorizado; src/adapters/output sob demanda.
- src/presentation/personal: HTML/CSS/JS locais.
- synthetic-data, tests/{unit,contracts,integration,security,performance,fixtures}, tools: apenas quando houver conteúdo real.

Manager e Administration entram em src/apps quando autorizados; Outlook não terá diretório de fachada. Base operacional segregada fora do Git, candidata em %LOCALAPPDATA%/TeamsFocusIntelligence, sujeita à validação de proteção e limites.

## Fronteiras de produto

Personal: alertas, foco, feedback e histórico. Manager futuro: consulta a indicadores centrais autorizados, não estações locais. Administration futura: políticas, papéis, retenção e auditoria. Compartilhamento futuro por push autenticado, somente indicadores minimizados, idempotência, revogação e RBAC no servidor. Nenhuma sincronização gerencial na PoC.

Referências: [motores](ENGINES.md), [canais](CHANNELS.md), [decisões](DECISIONS.md), [modelo de dados](../data/DATA-MODEL.md), [segurança](../governance/SECURITY.md).

[Adaptador sintético e interface de entrega](SYNTHETIC-SOURCE.md). IA futura: portas de provedor, perfis e catálogo de prompts independentes, sem acoplamento aos motores consumidores (issue #1).
