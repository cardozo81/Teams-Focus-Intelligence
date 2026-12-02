# ENG-03 — TFI.Integrity 0.1.0 (TFI-F1B-004)

Estado: motor mínimo implementado; validação local aprovada (62/62) e homologação humana concedida para avanço em 02/12/2026. Teams sintético exclusivamente. Sem acesso a clientes, mensagens reais, rede operacional ou armazenamento.

## Porta e estado

`Resolve-TfiIntegrityBatch -CanonicalEvents <array> [-StateJson <string>] [-MaxTrackedDeliveries <int>]`. Lote 1–1000 eventos canônicos de uma única partição e configuração/perfil; estado inicial null. Valida contrato CanonicalEvent, política sintética fixa, modo, UTC e linhagem antes de processar. Estado interno v1 retornado como string JSON, sem estado oculto de módulo, sem persistência. Partição: canal, modo, instância, ID/versão de adaptador e superfície; IDs comparados por chave ordinal. Mudança de versão do adaptador não inicia silenciosamente um histórico novo: rejeitar estado incompatível até migração autorizada. Configuração pode mudar entre lotes sem redefinir identidade de mensagem. Limites: até 10.000 entregas distintas e revisões, teto reduzível pelo chamador; JSON até 16 Mi caracteres. Sem expurgo automático: ao atingir limite, falhar fechado, preservar estado anterior.

Ledger de revisões: EventId, EventRevision, Fingerprint, EventKind, ConversationId, Direction, ConversationKind, PolicyVersion, ConfigurationVersion, ChannelProfileVersion, Applied, DeliveryIds. Sem texto ou trecho; identificadores e hashes somente sintéticos. SHA-256 de representação JSON ordenada da revisão (identidade, revisão, ocorrência UTC normalizada, direção/conversa, tipo, menção e estado/texto) permite detectar mudanças, excluindo DeliveryId, ObservedAtUtc, ProcessedAtUtc e versões de configuração/política. Não é anonimização, assinatura, nem mecanismo de autorização; não usar hash de texto real sem avaliação e gate próprio. Estado confiável do chamador; validação estrutural/relacional e consistência de Applied com a sequência não autentica ou recupera histórico adulterado. Não logar o ledger ou fingerprints em dados reais. Estado limitado, não durável.

## Decisões v1 e reconciliação

Resultado State=Available, Decisions (uma linha por entrega, na ordem), NextStateJson e Error=null. Cada linha tem DeliveryId, Decision (IntegrityDecision canônico v1), Previous (referência destacada à maior revisão conhecida anterior, ou null: revisão, tipo, versões e Applied). Não retorna texto nem evento canônico; chamador mantém correlação posicional e só encaminha eventos adequados. Applied indica revisão aceita pelo motor para contribuição futura, não comprova persistência de métrica ou alerta. Previous não representa sempre contribuição aplicada; verificar Applied e Decision. Falha estrutural/política/limite: State=Error, Decisions vazio, NextStateJson=null, ContractError sanitizado. Não confirmar cursor ou estado novo antes de concluir etapas exigidas. Rejected/Inconclusive são decisões por entrega, não erros fatais de envelope; chamador deve encaminhar para tratamento explícito, sem alertar ou contabilizar como nova mensagem.

| Situação | Decisão / ReasonCode |
|---|---|
| Primeira criação rev. 1 | Accepted / NewEvent |
| Mesma entrega e revisão equivalente | Duplicate / RepeatedDelivery |
| Nova entrega de revisão equivalente conhecida | Duplicate / RepeatedRevision (StaleRevision se menor que a maior conhecida) |
| Reutilização incompatível de entrega ou revisão | Rejected / DeliveryConflict ou RevisionConflict |
| Conversa/direção conhecidas incompatíveis | Rejected / IdentityConflict |
| Tipo/revisão inválidos para a PoC | Rejected / InvalidRevisionKind |
| Edição/exclusão posterior a revisão aplicada | Correction / EditedRevision ou DeletedRevision |
| Salto de revisão | Correction / EditedRevisionGap ou DeletedRevisionGap; não afirma observação das revisões faltantes |
| Edição/exclusão órfã ou cadeia sem baseline | Inconclusive / MissingBaseline; retém marca de revisão, Applied=false |
| Revisão antiga inédita | Inconclusive / UnseenStaleRevision; não regride a revisão atual |
| Nova revisão superior após exclusão | Rejected / AfterDeletion; sem ressurreição automática |

Mesmo EventId em outro estado/partição não é duplicata. Não correlacionar entre adaptadores. Preservar identidade conhecida ao observar valores desconhecidos. Conflitos rejeitados não avançam estado nem reservam ID de entrega; exigem tratamento posterior e não podem ser contabilizados como sucesso. Revisões inconclusivas ficam registradas para impedir reprocessamento automático; futura reconciliação explícita necessária, não há recuperação automática de baseline. Revisões antigas nunca substituem a maior conhecida. Tombstone preservado. Histórico de ocorrência de uma comunicação não é apagado por exclusão. A definição de métricas históricas, ativas e substituição/retração de contribuições ficará no ENG-08/09, sem apagar silenciosamente indicadores.

## Testes e limites

`& ./tests/unit/Test-TfiIntegrity.ps1` em sessão limpa de desenvolvimento após [gate de ambientes](../governance/EXECUTION-ENVIRONMENTS.md). 62/62 asserções aprovadas, parser 13/13 arquivos; unitários e integração ENG-04/01/02/03 com simulador. Resultado sintético aprovado: 37 entregas, 34 Accepted, 2 Correction, 1 Duplicate, 36 revisões e entregas distintas, 34 identidades lógicas (33 não excluídas, 1 excluída), duas interrupções. Reexecução com estado preservado não reaplica revisões; testes de retomada após reimportação, conflitos, limites e partição. Nenhuma alteração nos 18 contratos v1 ou motores anteriores. Não comprova desempenho, persistência, retomada após falha real, idempotência transacional entre motores, classificação ou integridade de origem real. Estado e cursor precisam de commit coordenado futuro.

TFI-RF-003 parcialmente implementado no núcleo sintético; validação local aprovada e homologação concedida para avanço no escopo sintético. Ambiente local possui Teams pessoal segundo responsável, mas não é necessário para ENG-03 nem equivalente ao corporativo. Não acessar o cliente nesta atividade.
