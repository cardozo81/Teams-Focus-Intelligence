# Separação de ambientes e gate de integridade de origem

## Decisão vigente — M9E homologado com ressalvas / REAL-01 (04/12/2026)

REAL-01 (#20) autorizado apenas para preparação documental, diagnóstico de viabilidade e protocolo de exploração. Aprovação do produto não equivale a autorização institucional para estação, tenant, instalação, consentimento de aplicativo ou tratamento de mensagens. Inventário corporativo condicionado a autorização específica; primeira leitura controlada somente em REAL-02 mediante gate próprio. Sem Codex, sem alteração executável, sem sondagem de clientes ou coleta real. Não antecipar Outlook, agenda, IA ou paralelismo. Preferir inventário fornecido pela TI; nenhum controle anterior é relaxado. [Mandato REAL-01](../engineering/TFI-REAL-01.md).

## M8 — operação sintética autorizada (03/12/2026)

Monitoramento apenas por adaptador sintético, em raiz própria já autorizada LocalApplicationData\\TFI-PERSIST-02, com subdiretórios protegidos para parâmetros, relatórios e evidências. Sem sondar clientes ou iniciar aplicações por associação sem ato explícito e validação. Nenhuma abertura de rede. [Mandato C2/M8](../engineering/TFI-PILOT-001-C2.md).

## C1 — autorização de saída sintética (03/12/2026)

Além das operações PERSIST-02 já autorizadas, C1 permite materializar exclusivamente HTML e evidências sintéticos em subdiretório próprio protegido e validado dentro da raiz de laboratório LocalApplicationData\\TFI-PERSIST-02, sem redirecionamentos, sem sobrescrever banco/backups/baseline e sem acesso a aplicativos reais. Usar navegador local já disponível, sem instalação, CDN, telemetria ou chamadas externas não autorizadas. Gate geral de origem permanece obrigatório. [Mandato C1](../engineering/TFI-PILOT-001-C1.md).

## Desenvolvimento local versus equipamento corporativo

Desenvolvimento e testes sintéticos: máquina pessoal/local, workspace Git dedicado e confiável, sem dados corporativos. Sincronização Git explicitamente comandada pelo responsável, somente repositório oficial e avanço fast-forward; não usar reset, clean, execução remota avulsa ou alteração de política. A sincronização modifica apenas o workspace/repositório Git previsto, e o próprio Git/OS pode manter metadados auxiliares normais. Não executar código TFI em diretórios de clientes Microsoft.

Teams pessoal no ambiente de desenvolvimento: disponibilidade informada pelo responsável em 02/12/2026, potencial laboratório auxiliar para futuras validações específicas de compatibilidade/isolamento, sem modificar o objetivo do TFI (Teams corporativo). Conta pessoal não representa tenant, políticas, permissões, cobertura ou recursos corporativos. Manter separado do fluxo sintético; não acessar conversas reais, caches, credenciais ou estado do cliente nesta fase. Eventual experimento necessita escopo de teste próprio, dados fictícios controlados, método de leitura previamente revisado, limites e evidência de não alteração; não executar por mera presença do aplicativo. Mesmo um resultado pessoal favorável não autoriza operação corporativa. Não inserir identidade pessoal ou mensagens reais no Git.

Equipamento corporativo: não instalar, baixar ou executar TFI por inferência de aprovação do produto. Cada atividade de diagnóstico ou validação nesse ambiente exige autorização institucional e instrução específica (versão/commit, finalidade, arquivos, leitura prevista, comandos, evidências sanitizadas e critérios de interrupção). Respeitar EDR, WDAC, AppLocker, política de execução, restrições de rede e acesso. Sem administrador, tokens extraídos, inspeção de cache não autorizada ou mudança de cliente. Não usar logs brutos ou conteúdo corporativo no Git.

## Gate antes de qualquer execução

1. Identificar SHA aprovado, escopo, dependências transitivas e comandos executáveis. Revisar estaticamente operações de arquivo, processo, registro, rede, COM/UIA, alteração de estado, carregamento de módulos e callbacks. Bloquear alterações fora da raiz própria explicitamente autorizada. O laboratório TFI-PERSIST-02 tem autorização específica para a base sintética, arquivos auxiliares e backups em raiz própria protegida. [Escopo operacional](../engineering/TFI-PERSIST-02-OPERACAO.md).
2. No workspace dedicado, validar origem, branch, estado limpo, caminhos locais e ausência de redirecionamento por links/junções nos caminhos utilizados; sincronizar apenas se necessário. Verificar HEAD, bytes/encoding e identidade dos arquivos de execução/fixtures contra versão revisada. Analisar sintaxe antes de importar; sessão limpa e ambiente confiável. Se houver divergência, bloqueio administrativo ou dúvida, interromper, sem contornar.
3. Em teste sintético, usar mocks e fixtures próprias; não abrir ou sequer sondar arquivos de Teams, Outlook ou outros aplicativos. A escrita sintética TFI-PERSIST-02 fica limitada à raiz própria autorizada. Clientes, configurações de aplicações e dados externos ficam fora da execução. Verificar workspace preservado após a suíte.
4. Antes de futura coleta real: autorização institucional específica, análise do mecanismo de leitura e efeitos indiretos (inclusive bloqueios, atime, estado de leitura, presença e sincronização), teste controlado com referência independente e monitoramento de efeitos atribuíveis ao TFI em ambiente autorizado. Separar mudanças naturais dos clientes de alterações causadas pelo TFI; qualquer alteração indevida, efeito incerto ou técnica que exija reparo/cópia para contornar restrições bloqueia a liberação. Não tentar restaurar arquivos de terceiros. Preferir interface oficialmente autorizada quando viável.

Garantia absoluta de ausência de efeitos em todo o sistema não pode ser inferida de revisão estática, atributo ReadOnly, Git limpo ou suíte sintética. A exigência é eliminatória: só liberar a operação cujo isolamento e efeitos tenham evidência suficiente; falhar fechado. Não prometer homologação corporativa nesta atividade. Não acessar diretórios reais para demonstrar integridade sem autorização.

## Entrega F1B-001

Revisão de TFI.Collection, TFI.Contracts, TFI.Source.Synthetic e suíte: lógica em memória, leitura de JSON versionado próprio e importação explícita; nenhuma operação de escrita de arquivo, cliente, registro, rede, persistência ou processo implementada no núcleo. O callback somente é autorizado na composição confiável da suíte sintética; não é isolamento de segurança contra código arbitrário. Validação local em máquina de desenvolvimento aprovada em 02/12/2026: gate pré-execução, 13 hashes de blobs Git, codificação de 27 arquivos, parser de 7 arquivos, 35/35 asserções e workspace preservado, conforme evidência em PROJECT-STATUS.md. Esses controles não comprovam ausência de efeitos fora do workspace nem substituem o gate corporativo. A etapa corporativa não está autorizada.

## Entrega F1B-002

Validação local declarada em ambiente de desenvolvimento em 02/12/2026, commit aa2934c12657b906481516d2a0836b9f3c6c1611: gate pré-execução aprovado, 19/19 hashes, 29/29 arquivos de codificação, parser 9/9, 52/52 asserções e workspace preservado. Motor de configuração sem escrita, regras declarativas e snapshot em memória; fonte exclusivamente sintética. Evidência em [PROJECT-STATUS.md](../project/PROJECT-STATUS.md). Não implica autorização corporativa nem prova absoluta de ausência de efeitos fora do workspace.

## Entrega F1B-003

Validação local declarada em ambiente de desenvolvimento em 02/12/2026, commit 9578058deaa2fde34be808f161a3be47b6b9a54d: gate pré-execução aprovado, 21/21 hashes, 32/32 arquivos de codificação, parser 11/11, 51/51 asserções e workspace preservado. Normalização em memória, sem acesso aos clientes, escrita ou coleta real. Evidência em [PROJECT-STATUS.md](../project/PROJECT-STATUS.md). Não implica autorização corporativa nem prova absoluta de ausência de efeitos fora do workspace.

## Entrega F1B-004

Validação local relatada em 02/12/2026, commit e3018001570b2fb0d44d44ff1e619695ea08d9d9: gate pré-execução aprovado, 23/23 hashes, 36/36 arquivos de codificação, parser 13/13, 62/62 asserções e workspace preservado. Trecho de console fornecido não inclui a identificação exata do runtime nem os controles iniciais. Estado de integridade em memória sem texto original, fingerprints exclusivamente sintéticos. Evidência e limites em [PROJECT-STATUS.md](../project/PROJECT-STATUS.md). Não implica autorização corporativa nem prova absoluta de ausência de efeitos fora do workspace.
