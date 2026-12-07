# Onda 7C — inteligência de demandas e entidades de trabalho

## Aceite visual 7A/7B/7C e autorização 7D — 07/12/2026

O responsável aprovou expressamente o aceite visual e autorizou nova grande onda em 07/12/2026. A disposição refere-se à Central 7A e aos relatórios 7B/7C indicados no parecer imediatamente anterior. Não é nova execução de testes nem comprovação de download físico, clipboard real ou acessibilidade assistiva integral. Preservar evidências e SHAs técnicos anteriores; não repetir gates. #21 permanece aberta para os residuais próprios e integração governada do perfil de demandas. REAL-02 NO-GO. O Codex local será escritor exclusivo após este encerramento documental.

[Mandato 7D](TFI-WAVE-07D.md). As referências anteriores de pendência são históricas.

## Encerramento técnico sintético — 07/12/2026

Candidato funcional `8a635a7202d946b6a7930d03897f0409043ffdad`, árvore `4c9c3a39f3d46b99104697f9bb3ea35e0075f690`. A entrada normal rodou em PowerShell Desktop 5.1.26100.9818 x64, SQLite WindowsNative, com Teams, Outlook e as duas fontes físicas de agenda. Seu HTML foi conferido pelo SHA-256 `efdb799ed7fd11d91033f1fe5c3e42e8ef490f6552a904d7c8961cd23085a0d4`. O gate reutilizou essa execução por nome, identidade SQLite e hash do HTML. `TFI_7C_GATE_OK`, exit 0. 25 verificações nativas, entre elas 16 contrastes focais do motor e do perfil, seguidas de payload reconciliado e 10 verificações no Chrome. O arquivo `evidence.json` com projeção, identidade e hash tem SHA-256 `3d43f6494294ff91dfa78bd919db26e2c2d89f344f1f67fa4e2e8b89aa98ec52`.

O relatório integrado observou oito entidades, uma multicanal, uma resposta vinculada de 60 s, cinco entidades com alteração, três com prazo identificado, duas com prazo transcorrido, uma com recorrência e quatro com situação inconclusiva. Nenhuma conclusão explícita no corpus integrado. O contraste independente da fixture operacional comprovou o caminho de conclusão explícita e o bloqueio por contradição. As seis declarações do relatório terminaram com três vínculos comprovados no corpus, dois múltiplos e um contraditório. Os casos focais também comprovaram abstenção por ausência de alvo ou hash divergente e o tratamento de associações meramente contextuais.

A recuperação interrompeu o filho de leitura próprio, que mantinha o lease do laboratório. A reabertura com a mesma identidade confirmou integridade SQLite, fronteiras, revisões e ausência de duplicação. Snapshot SHA-256 `1d35186d4bfc3ce5829cc02bb4f4d696fc63bd8fe00ad4cf78cf178185abd828`. Esta é evidência após interrupção da leitura analítica. A evidência de queda após commit Outlook pertence à 7B.

| Revisões | Entidades | Vínculos | P50 (ms) | P95 (ms) | Pico privado amostrado do processo (bytes) |
|---:|---:|---:|---:|---:|---:|
| 600 | 200 | 200 | 1.171,09 | 1.453,91 | 136.650.752 |
| 3.000 | 1.744 | 256 | 6.150,94 | 6.299,15 | 225.062.912 |
| 6.000 | 3.744 | 256 | 9.276,35 | 9.685,43 | 318.242.816 |

Benchmark do motor nativo em memória. Um aquecimento e cinco rodadas por perfil. O P95 usa o posto mais próximo e coincide com o máximo das cinco rodadas. O pico privado é de todo o processo. O ensaio não mede aquisição, SQLite sob volume representativo, nem o tempo do pipeline. `benchmark.json` SHA-256 `3e12f2fc79269bbcd8a506c23eb11effd58870d084b6636d1ef8d59b44cc3bc8`.

A revisão de apresentação `29a56b869ed688f044e736f55570f0356f09953b`, árvore `6ba5263e8a90b6ab8c76ee2e906ddbafa3bd4e48`, colocou o acesso ao detalhe na primeira coluna, incluiu filtro de prioridade inconclusiva e deixou a criação de botões limitada à página visível. Residual preservou byte a byte os payloads de demandas, atuação e agenda, confirmou opt-in e executou 11 verificações Chrome, com CSP aprovada, zero erros JavaScript, zero HTTP observado e remoção do perfil. HTML final SHA-256 `bea6ab4266bfc854cd48f5e4cfb82629fafc2f07d27de6a970827031878c68c0`.

Evidências locais em `%TEMP%/tfi-wave07c-ec673fe39b8f40cca92224afd27b7b30` (gate, benchmark e recuperação) e `%TEMP%/tfi-wave07c-7a4e299a40b44e02a9eccf1e825784b3` (HTML final e três capturas). Aceite visual humano pendente. #1, #9, #18, #19 e #21 abertas. **REAL-02 NO-GO.**

Próximo lote recomendado após aceite visual: qualificar a associação com referência cega revisada por humanos, medir SQLite e relatório em escala sintética e provar recuperação durante a transação em laboratório novo. Registrar decisões humanas de associação versionadas conforme os resultados. A autorização institucional e provedores externos seguem em trilhas próprias.

## Operação sintética e perfil

A entrada normal é `src/Start-TfiMultichannelMonitor.ps1` com `-DemandProfile`, execução finita e configuração `TFI.Multichannel/1.4` com IA desligada. Um laboratório não governado precisa ser novo. A retomada governada usa o vínculo de laboratório já exigido pelo monitor. A projeção é calculada na publicação final, com um snapshot SQLite, sem gravação de novas entidades e sem executar regras de acompanhamento a cada mensagem.

```powershell
. .\src\MultichannelSynthetic.ps1
$cfg = Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
$cfg.Outlook.Enabled = $true
$cfg.Calendar.Enabled = $true
$profile = Read-TfiSyntheticFixture 'config/demand.synthetic.v1.json'
$lab = 'wave05-ai-' + [guid]::NewGuid().ToString('N')
.\src\Start-TfiMultichannelMonitor.ps1 -Name $lab -Configuration $cfg -MaxPolls 180 -DemandProfile $profile
```

O Panorama inclui o painel **Acompanhamento de demandas**. A abertura do painel carrega a análise offline, com datas, canal, situação, prioridade e granularidade para a evolução. As evidências podem ser abertas por entidade. Inclui temas por canal, fila de revisão, coexistência por dia civil, cobertura e associações. Os horários locais exibem `dd/MM/yyyy HH:mm:ss` em São Paulo. Prazo civil de data ou minuto preserva a precisão original.

A Central 7A mantém seus bundles fechados 1.0/1.1. Para preservar a compatibilidade de Inspect/Register e o hash dos pacotes, esta onda usa o perfil separado `TFI.Demand.Profile/1.0`. Os helpers `hint_` do painel descrevem finalidade, efeito e limites de cada controle. O PowerShell valida tipos, faixas e vocabulário; o relatório registra a revisão e o SHA-256 canônico do perfil. O método de associação é fixo nesta versão. Evidências insuficientes são registradas como abstenção, com visibilidade de fila configurável. A revisão humana pode consultar o detalhe. Registro de decisões humanas, novas rotas de IA e edição guiada do perfil no pacote central ficam em evolução própria.

## Evidência, temporalidade e limites

- As revisões vêm do SQLite sintético schema 6. Teams fornece classificação, prioridade, tipo de conversa e observação UTC. Outlook fornece sinal de solicitação, prazo e resposta apontando para uma revisão pai. O instante Outlook disponível é o de ocorrência da mensagem, com o dia da observação preservado nas projeções 7B. Agenda fornece ocorrência, revisões, superfície e observação UTC. Os relógios de origem são declarados por contrato.
- `synthetic-data/demand/evidence.v1.json` contém anotações artificiais de cenário. Uma anotação exige canal, escopo, item, revisão e SHA-256 de ambos os extremos. As anotações Teams usam somente esse catálogo fechado e status de texto conhecido. Grupos e canais recebem ordinais dentro do snapshot. Assunto Teams não é inferido. As famílias compatíveis de Outlook permanecem disponíveis por partição com o método temático 7B.
- As unidades de comunicação e agenda preservam denominadores. Agenda mantém uma ocorrência por calendário e identidade, inclusive com duas superfícies. Apenas identidade explícita entre solicitações consolida a entidade. Uma relação contextual, concorrente ou contraditória fica para revisão. Sem encadeamento transitivo. O relatório apresenta idade, tempo desde última evidência, prioridade da solicitação principal, prazos, alterações, respostas verificadas, conclusão explícita e recorrência por referência explícita. Uma evidência de resposta não atesta conclusão. A regra temporal sinaliza triagem, sem criar obrigação.
- A metodologia é determinística, independente da IA. Roteamento, provedores e prompts ficam nos contratos existentes. Nenhuma migração, credencial, coleta real, retenção de texto adicional, alerta físico ou chamada externa. **REAL-02 NO-GO.**
- O teto é 6.000 revisões e 4 MiB de JSON de apresentação. Acima do teto, a projeção fica indisponível. Cada conjunto de referências do catálogo é limitado a 512 entradas. O cálculo usa índices em memória por revisão e item, sem comparação par a par de mensagens. A interface pagina tabelas. O ciclo mantém escritor único. Janela, partição e cobertura devem acompanhar a leitura dos indicadores. O relatório sintético não sustenta desempenho individual ou extrapolação para operação corporativa.

## Verificação seletiva

`powershell.exe -NoProfile -File .\tests\engineering\Test-TfiWave07C.ps1` em `main` limpa. O gate executa parser, contrastes sintéticos separados da fixture operacional, benchmark do motor nativo, entrada do monitor, reconciliação com o HTML, interrupção do filho de leitura, Chrome e hashes. O gate aceita `-Lab`, `-DatabaseId` e `-ReportHash` para aproveitar uma execução da entrada já concluída. A retomada confere o artefato e recalcula o snapshot. Os artefatos privados são preservados. Uma cópia por hash é usada no Chrome.

| Área afetada | Cobertura |
|---|---|
| Perfil, regras, contratos e limites | Parser Desktop 5.1, validação e contrastes de identidade, revisão, temporalidade, conclusão, abstenção e volume |
| SQLite e recuperação | Leitura consistente e retomada após interromper apenas o filho de leitura. Verifica lease, integridade, mesmas fronteiras e ausência de duplicação |
| Relatório e ativos | HTML efetivo reconciliado, Chrome offline, teclado, filtros, responsividade, CSP e ausência de tráfego HTTP observado |
| Ondas 6C–6F, 7A e 7B | Evidências preservadas. O gate faz checagens apenas do caminho impactado de relatório/persistência, sem executar suites anteriores |

[Contrato do perfil e da projeção](../../contracts/communication/demand-v1/README.md).
