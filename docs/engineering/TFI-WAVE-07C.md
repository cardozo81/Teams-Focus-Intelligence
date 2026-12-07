# Onda 7C — inteligência de demandas e entidades de trabalho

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
