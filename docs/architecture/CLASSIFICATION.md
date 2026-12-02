# ENG-06 · Classification mínimo 0.1.0

TFI-F1B-006 / M2 / ADR-086. Candidato sintético, validação Windows e homologação B pendentes.

## Porta

`Get-TfiMessageClassification -MessageAnalysis <v1> -CanonicalEvent <v1> -SnapshotJson <string ENG-04>`. O evento canônico é a fonte de direção/conversa/estado do corpo e correlação; não há matching ou leitura semântica do corpo neste motor. A composição confiável fornece análise de evento elegível do ENG-05; o contrato MessageAnalysis v1 não contém DeliveryId, portanto não é autenticação de entrega, nem a decisão de integridade é refeita aqui. Valida contratos, linhagem/versões, política, vigência e integridade do snapshot; erros retornam State=Error, Classification=null, ContractError sanitizado. Resultado válido State=Available, Classification=ClassificationResult v1, Error=null; inconclusivo é resultado válido, não falha estrutural. Não propaga corpo, padrões, IDs de regras pessoais, aliases reais ou códigos livres. Sem I/O operacional ou IA.

## Projeção LexicalMethodV1 → ClassificationRulesV1

Sinais de Greeting, PersonalAlias, RelevantSubject, Urgency, Farewell, Thanks, Acknowledgment e Technical: presença do código validado = Yes; falta de código com texto conhecido e família de termos ativa = No lexical, não negativa semântica; caso contrário Unknown. Prova de saudação exclusiva do ENG-05 resolve vetos lexicais conforme o método. DemandDetected preserva DemandSignal; NeutralRemainder usa prova do ENG-05. PersonalMention/CollectiveMention = Unknown se alvo formal não observável, No se FormalMention=No; CollectiveReference produz veto CollectiveMention=Yes somente para avaliação de regra, sem atribuir alvo formal. Contradições materiais entre campos e códigos resultam em abstenção, sem usar sinais contraditórios para prioridade. Método desconhecido ou código fora de vocabulário rejeitado sem ecoar conteúdo.

Regras ativas do snapshot já resolvido, prioridades 1–1000 distintas, máximo 64 regras. AllOf: falso domina, desconhecido se nenhum falso e ao menos um desconhecido; AnyOf: verdadeiro domina, falso se todos falsos, vazio neutro; NoneOf: verdadeiro veta, desconhecido impede negação, vazio neutro. Combinação por conjunção. Menor número primeiro; primeiro verdadeiro seleciona; desconhecido superior bloqueia regras inferiores. Resultados disponíveis no formato v1: ExclusiveGreeting, OperationalDemand, Inconclusive. Uma regra não pode confirmar saudação exclusiva ou demanda sem prova correspondente do ENG-05. Falta de regra ou evidência decisiva = Inconclusive. Outros tipos primários (despedida exclusiva, social, não trabalho, estratégico, etc.) não são inferidos sem método que comprove; os sinais lexicais coexistentes são secundários, não novas mensagens nem confirmação de categoria integral.

## Projeção de dimensões

| Situação | Categoria / relevância / urgência | Prioridade e atuação |
|---|---|---|
| Saudação exclusiva comprovada | ExclusiveGreeting / Low / Low | P4 / None |
| Demanda lexical positiva, recebida | OperationalDemand / Medium (High se assunto/referência) / High se sinal, senão Unknown | P2 / Recommended; P1 se relevância High, urgência High e confiança nominal >= limiar |
| Demanda recebida abaixo de limiar | OperationalDemand / idem | P3 / Recommended |
| Demanda enviada | OperationalDemand / idem | P3 / Optional |
| Demanda de direção desconhecida | OperationalDemand / idem | PX / Unknown |
| Regra inconclusiva, conflito ou desconhecido decisivo | Inconclusive / Inconclusive / High somente se sinal não contraditório, senão Unknown | PX / Unknown |

Involvement=Potential para referência textual, menção formal conhecida ou conversa direta (não prova alvo); None apenas para saudação exclusiva; Unknown nos demais casos ou conflito. Responsibility sempre Unknown, nunca Owner/Contributor por heurística. Não emitir Mandatory, P0 nem urgência Immediate com a evidência atual. Direction não existe em ClassificationResult v1; códigos DirectionReceived/DirectionSent e limitação DirectionUnknown são projeção, evento correlacionado permanece fonte autoritativa para ENG-07/08. AiStatus=Disabled. ClassificationVersion=1.0; RulesOnly e EvidenceType=Inferred nos dois resultados comprovados, Inconclusive e Unavailable na abstenção. HeuristicConfidence 0,90 para saudação e 0,80 para demanda; null para abstenção. Valores nominais declarados de política (não probabilidade, precisão ou avaliação de IA), usados com PriorityThreshold do snapshot para prioridade de demanda recebida. Limitação NoEmpiricalConfidence sempre registrada.

ReasonCodes: ClassificationRulesV1, vocabulário fechado de evidências ENG-05, DirectionReceived, DirectionSent, RuleMatched, RuleInconclusive. SecondaryCategories: subconjunto fechado de sinais coexistentes (GreetingDetected, FarewellDetected, ThanksDetected, AcknowledgmentDetected, TechnicalDetected, RelevantSubject, UrgencyDetected, DemandTermMatched, PersonalAlias, CollectiveReference). LimitationCodes: vocabulário ENG-05 mais ResponsibilityNotEstablished, NoEmpiricalConfidence, DirectionUnknown, EvidenceConflict, ClassificationTextUnavailable, HigherRuleUnknown, NoApplicableRule, ExclusiveGreetingNotProven, DemandNotProven, BelowPriorityThreshold. ENG-07 deve tratar códigos e classificação como sinais, não comprovação de responsabilidade ou alerta já emitido. Métricas devem separar inconclusivos e método.

## Testes e riscos

50 casos previstos; teste de composição dos seis motores e simulador, 37 entregas, 35 classificações válidas (incluindo inconclusivas), uma duplicata, uma exclusão, duas interrupções. Gate M2: 435 casos esperados em nove suítes; validação Windows não executada nesta sessão. Limites: não é classificador semântico geral; não prova relevância real, destinatário, responsabilidade, produtividade ou calibração. Regras superiores desconhecidas podem elevar a taxa de abstenção; decisão conservadora para não ocultar demandas. Não há classificação automática de Não Trabalho. M3 somente após aprovação técnica M2. Rollback por revert controlado.
