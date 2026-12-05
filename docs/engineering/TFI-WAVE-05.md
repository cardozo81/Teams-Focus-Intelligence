# Onda 5 · Motor de evidência de IA multiprovedor

Candidato sintético com gate humano aprovado para a [issue #1](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/1). [Estudo e decisão AI-01](TFI-WAVE-05-AI-01.md) · [Contratos aditivos](../../contracts/ai/v1/README.md) · [Gate integrado](../../tests/engineering/Test-TfiWave05.ps1).

TFI.Multichannel/1.4 e SQLite 6 exigem laboratório pessoal novo `wave05-ai-*`, WindowsNative e escritor único. A entrada e os exemplos anteriores conservam o comportamento. No exemplo 1.4 a IA, Outlook e Agenda começam desabilitados, com aquisição sequencial. O modo de aquisição concorrente opt-in continua com até dois trabalhadores. A IA usa uma vaga local no coordenador, sem esperar rede ou dormir para simular latência.

## Uso sintético

```powershell
$config = Get-Content -Raw -Encoding UTF8 .\config\multichannel.ai.synthetic.example.json | ConvertFrom-Json
$config.Ai.Enabled = $true
$config.Outlook.Enabled = $true
$config.Calendar.Enabled = $true
$lab = 'wave05-ai-' + [guid]::NewGuid().ToString('N')
$result = .\Start-TFI.ps1 -Multichannel -Name $lab -MultichannelConfiguration $config -MaxPolls 900
$result.ReportPath
```

Editar uma cópia local da configuração. `-AiPromptCatalog` aceita um objeto validado carregado pelo operador, com os seis IDs existentes. Sem esse argumento é usado o catálogo versionado do repositório. Escolher `PromptVersion` para cada finalidade/canal. O catálogo permite rollback selecionando a versão anterior. O fingerprint abrange a configuração de IA e o catálogo completo. Reordenar o JSON pode alterar o fingerprint. Guardar a configuração e o catálogo efetivos localmente para reprodução. A troca de perfil/provedor, modelo/esforço, prompt ou idioma entra no próximo início de execução. A configuração aceita dois idiomas de apresentação da seção de IA, pt-BR e en-US. O restante do relatório continua em português brasileiro. O catálogo entregue tem templates en-US. Outro idioma de prompt requer variante do mesmo ID e versão, explicitamente disponível. Nenhuma tradução automática de entradas ou enums.

A política vem antes de `ExplicitProfile`, do perfil da rota, da preferência do prompt e do default compatível de um único adaptador. Em caso de ambiguidade, a configuração é recusada. Ambos os simuladores têm limites, tarifas fictícias, latência e capacidade de esforço/temperatura configuráveis. O segundo usa regra conservadora para evidência de reunião em esforço mínimo. Os cenários permitem falha, tempo limite, cancelamento, resposta inválida, abstenção e referência de credencial fictícia ausente ou inválida. A instrução textual do template participa do fingerprint. O simulador executa a rubrica e o modo de evidência tipados, sem interpretar texto livre. Não há resolução de segredo, telemetria externa, transferência, ferramentas ou ações.

## Persistência e recuperação

Triggers do schema 6 enfileiram a partir das transações de revisão e observação. Qualificam apenas revisões novas e aplicadas. Mensagens com demanda explícita, sinais mistos ou inconclusivos e metadados selecionados de agenda podem entrar. Exclusões, replays, duplicatas, notificações e correções tardias ou órfãs ficam fora. Calendário compartilhado usa calendário/ocorrência/revisão/tarefa, com atribuição à superfície que confirmou primeiro. Os registros de IA permanecem paralelos aos resultados determinísticos. O conflito de agenda conhecido impede nova atividade para aquela ocorrência. Uma evidência histórica pode ter sido registrada antes do conflito. Consultar a qualidade de Agenda antes de interpretar a ocorrência.

Uma transação curta reserva a estimativa, grava as dimensões e consome a cota de tentativa. O adaptador roda em seguida, fora da transação. A atualização final exige a mesma reserva e reconcilia o valor retornado. Resposta perdida, inválida ou reserva interrompida mantém a contabilização conservadora. Sem repetição automática. A retomada processa apenas pendências da mesma configuração. A mudança encerra pendências antigas como configuração alterada. As cotas diárias e mensais usam UTC e são globais no laboratório, inclusive após retomada ou troca de perfil. Limites por execução, tarefa e canal usam a execução corrente. O limite por minuto usa janela móvel. O circuito usa falhas consecutivas por provedor com novo teste após cooldown em revisão nova. Rejeições por saldo, cota, circuito aberto, token ou ritmo são terminais para a revisão; não criam fila de repetição.

O relatório exibe estimativa de admissibilidade, custo simulado retornado, valor contabilizado, unidade de entrada/saída e média de latência simulada. Nenhum valor é faturamento. A avaliação ENG-12 offline tem sua própria base e seus próprios denominadores. O corpus controlado tem 16 casos, oito por tarefa, inclusive rótulos ambíguos e sondas. Usa decisões assistidas contrafactuais apenas para mensuração, preservando a decisão canônica. As comparações são segmentadas por canal/tarefa, configuração, modelo, perfil/esforço, prompt e corpus. Os rótulos ficam fora da requisição. A amostra foi construída com a implementação e não permite estimar qualidade de provedor ou taxa de erro em produção. A seção de qualidade é calculada para a configuração atual e não representa acurácia do histórico operacional. Quando a IA está desligada, a qualidade atual fica explicitamente não avaliada.

Para desativar, reiniciar o mesmo laboratório 1.4 com `Ai.Enabled = $false`. Para proteger uma cópia, usar `Backup-TfiPersistence` com o banco aberto, seguido de `Restore-TfiPersistence -Multichannel -OutlookSemantic -Calendar -Ai` em outro `wave05-ai-*` novo. Um backup guarda a fotografia do livro de cotas. Uma restauração ramifica o laboratório, sem coordenação de quotas entre cópias independentes. Não restaurar sobre a base ativa nem tentar downgrade. Para voltar ao runtime legado, usar os laboratórios anteriores com suas versões e configurações originais.

## Gate e critérios residuais

Em 05/12/2026, o responsável aprovou o gate humano e enviou os marcadores `WAVE05_OK` e `EXIT GATE: 0`, com 45 verificações no SHA `01599dd1123ec30ad39ae6ae29e90534a6617dfb` e árvore `4ca7fdbf574a1b896534738d87b073bce83706d5`. O resultado confirmou 38 tentativas simuladas nos quatro canais, 16 evidências validadas, 22 abstenções e 24 partições de avaliação. A agenda registrou 810 minutos únicos de ocupação e 30 de conflito. O ambiente exato não apareceu no trecho recebido. Essa aprovação encerra o gate técnico do candidato sintético.

Na revisão de interface solicitada em seguida, o relatório de mensagens do Teams passou a fornecer a estrutura principal do painel multicanal. O menu e as visões existentes do Teams convivem com E-mails do Outlook, Agenda e ocupação e IA multicanal no mesmo documento. A revisão reaproveita o CSS e os componentes da verificação de mensagens e preserva o escopo de cada filtro e indicador. [Arquitetura, rastreabilidade e reconciliação da interface](TFI-UX-MULTICANAL.md).


O procedimento fixado usou `Test-TfiWave05.ps1` no candidato indicado por SHA e árvore e previa PowerShell Desktop 5.1 x64 e Windows 10.0.26300.0. Ele verifica configuração, linhagem, contrastes adversariais, perspectiva e retomada, SQLite, relatório e os limites afetados. O teste simula a passagem do tempo alterando o relógio do registro de falha em um laboratório de contraste próprio. `WAVE05_ENV`, `WAVE05_RESULT`, `WAVE05_OK` e `RELATORIO_ACEITE` são os marcadores. Os laboratórios e o HTML ficam na raiz local protegida TFI-PERSIST-02.

Semântica de mensagem e semântica de agenda têm rotas prospectivas. Os IDs de contexto, relações de agenda, grupo e insights estão catalogados para validação e versionamento. A ativação requer entradas e evidências específicas, ligadas a revisões observadas, inclusive autorização de candidatos, denominadores e cobertura conforme a tarefa. Prova com fonte real, integração de provedor e avaliação semântica independente continuam pendentes. A revisão de interface tem aceite próprio. #1, #9, #18 e #19 permanecem abertas. Onda 6 conserva seus residuais de recorrência, correlação, grade, recomputação, pendências, agrupamento, UX e volumetria. Após a aprovação humana da Onda 5, revisar seu delta e decidir os critérios residuais de #1 antes de autorizar a próxima onda. REAL-02 segue NO-GO.
