# ALT-05 — aquisição local incremental integrada (laboratório fechado)

Composição ALT-001 JSONL com motores existentes Teams, Outlook semântico e agenda schema 5, em laboratório novo wave04-cal-alt05-<guid N>. Um escritor SQLite WindowsNative; sem nova migração, sem banco paralelo. Quatro superfícies lógicas; agenda compartilhada e independente são domínios físicos. Avisos Teams/Outlook são streams distintos de evidência da agenda. A ordem física é recomposta. Nenhuma dedução de identidade física pelo texto.

Somente corpora fechados do repositório. Teams SIM-024 com 14 registros, Outlook semântico e dois calendários. Prefixos/payloads comparados ao corpus; vínculo privado de plano, FromUtc, streams e database_id. Initialize cria laboratório; Publish acrescenta prefixo sem reescrita; Run usa rodadas limitadas e orçamento cooperativo; Status relê fronteira; Report gera HTML privado. Teams usa Collection e transação de cursor nativa; Outlook/agenda usam posição nativa transacional e reconstituem prefixo por stream. Ausência de lote não avança cursor, não significa exclusão. Agenda não soma superfícies como ocupação. Nenhuma fonte real, cache, conta, token ou Graph. OOM não exercitado. Não é sandbox adversarial; somente laboratório exclusivo e conteúdo fictício do repositório. REAL-02 NO-GO.

Gate seletivo a preparar: integração e equivalência contra portas nativas, indisponibilidade e recuperação, rollback e retomada. Sem repetição de suites aprovadas. Homologação real condicionada à interface contínua, autorização institucional e aceite humano.

## Gate consolidado ALT-05

Candidato de integração: Test-TfiWaveAlt05.ps1 com SHA e árvore esperados. Parser focal; laboratório novo, cabeçalho sem eventos, publicação parcial, bloqueio de stream agenda, rollback Teams/Outlook, perda de confirmação Teams/agenda, retomada, projeção, fronteiras 106 (14 Teams, 58 Outlook, 28 agenda compartilhada, 6 independente), reinício sem novas observações, recusa de alteração de fronteira e rewind. Comparação dos 16 conjuntos SQL estáveis com execução direta nova, excluindo relógios de processamento, cursor de transporte e geração operacional; paridade de ocupação de agenda. Contraste de data inicial futura. Gate preparado, NÃO executado em Windows neste agente. Não afirmar aprovação por leitura de código. Evidência HTML com CSP hash, estados de domínio, papéis de stream e indicadores dos motores existentes, não execução em Chrome ou aceite visual.

Configuração pinada inclui mapas de ordem física, hash de caminhos dos feeds e camadas de configuração Teams. Resume exige mesmo LabId e FromUtc. Um bloco de agenda compartilhada não avança se seu stream necessário estiver indisponível, sem bloquear os outros domínios. Orçamento cooperativo não interrompe chamada/commit em curso. Não há polling de fonte real nem segundo banco de checkpoint. Falha crítica de projeção ou inconsistência interrompe; falha de aquisição ou exceção de commit com fronteira durável revalidada não produz confirmação fictícia.

## Utilização controlada

Após aprovação do gate, usar Invoke-TfiAcquisitionLab.ps1 com Action Initialize / Publish / Run / Status, LabId GUID N, AuthorizedFictionalLab. Through limita o prefixo publicado por stream (não reduz), Stream seleciona chave da saída Streams, Rounds e BatchSize limitam ciclos, PollMilliseconds e BudgetSeconds controlam cadência. Report produz HTML e resumo nativo. Laboratório fechado: somente registros do corpus, sem integração com configuração real ou aquisição de mensagens corporativas. Arquivos privados mantidos para auditoria; nenhum descarte automático.

## Disposição para homologação

Gate sintético de integração, equivalência e recuperação é pré-condição técnica, não homologação real. Permanecem sem prova: interface local contínua Novo Outlook, Teams e agendas; OOM clássico em ambiente adequado; EML de cliente; escopo e autorização de coleta; piloto, cobertura e recuperação real; aceite visual 7D/ALT-04 e revisão cega. Graph REAL-02 NO-GO. Nenhum acesso a dados reais autorizado.

## Verificação de engenharia e refinamento

Prova independente da volumetria e recomposição do mapa por dados versionados: 770 combinações de posição/tamanho (1–7) sobre os quatro domínios, 106 registros, 8 streams. Para Teams, apenas posição e tamanho da rajada SIM-024 declarada no catálogo, não execução do adaptador. Para Outlook e agenda, registros dos corpora JSON. Modelo JS independente, não execução PowerShell/SQLite. Gate nativo também inclui truncamento do prefixo confirmado, restauração exata do fixture e leitura da fronteira em novo processo PowerShell via opção AsJson. Status/Run distinguem registros percorridos, observações confirmadas e publicação de prefixo. Opções são fechadas e chaves exatas. O relatório usa hash CSP; não foi aberto em navegador neste ambiente.
