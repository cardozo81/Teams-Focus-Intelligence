# TFI.Calendar.NoticeEvidence/1.0

Projeção de leitura aditiva em Calendar.Insights/1.0: Schema, State (Available, Empty, Unavailable), Rows. Cada linha: Surface, Nature, Direction, Role, Attention, RelationState, TargetState, Notices, Candidates. Unidades separadas: notificações confirmadas distintas por fonte/entrega e relações candidatas. A seleção é por fonte habilitada, não pela janela de ocupação.

RelationState: NoCandidate, Contradictory, MultipleCandidates, StableObserved, ContextualOnly, Unknown. Contradição prevalece sobre multiplicidade; multiplicidade impede afirmar alvo único. StableObserved é evidência registrada, não nova verificação. TargetState: TargetUnknown, TargetConflict, TargetCancelled, TargetDeleted, TargetObserved, NotEstablished. Só candidato estável único recebe avaliação atual do alvo pela chave composta calendário/ocorrência. Conflito na revisão atual prevalece sobre status. Não alterar evidência histórica, eventos, tempo ocupado ou classificação; ausência de registro não prova ausência de comunicação. Nenhum identificador de mensagem, ocorrência, calendário, fonte ou pessoa é apresentado. Superfície é uma categoria, não identificador.

Não equivale a vínculo com revisão persistida de mensagem Teams/Outlook. Sem migração ou dependência IA. Fontes reais e correlação transversal dependem de prova e autorização próprias.
