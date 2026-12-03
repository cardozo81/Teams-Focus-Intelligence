# ENG-07 · Attention 0.1.0 — candidato M3

TFI-F1B-007. Somente simulação, gate Windows pendente. A porta Get-TfiAttentionDecision recebe evento canônico, envelope do ENG-03 (DeliveryId, Decision, Previous), classificação v1 ou nulo, SnapshotJson, contexto explícito (FocusState Active/Inactive/Unknown, EpisodeId opcional), StateJson e limite de revisões. Retorna State, Attention, NextStateJson, Error. Available inclui AttentionDecision v1; Duplicate/Deleted/Rejected/Inconclusive da integridade não produzem nova decisão pública; Error não produz estado candidato. Não há notificação, fila operacional, IA ou leitura semântica de texto. A composição deve confirmar o estado em conjunto com cursor e integridade; nenhuma chamada modifica o estado de entrada.

## Política Attention v1

| Caso | Decisão simulada |
|---|---|
| Saudação exclusiva comprovada recebida P4 | Suppress / ExclusiveProtocol |
| Comunicação enviada | Suppress / SentCommunication |
| Direção desconhecida ou evidência insuficiente | Inconclusive |
| Demanda P1, urgência e relevância altas, limiar atendido | Alert, inclusive em foco |
| Demanda P2, limiar atendido e foco inativo | Alert |
| P2 com foco ativo ou desconhecido | Defer |
| Demanda P3 | Defer |
| P0 não representável pelo ENG-06 atual | Inconclusive / UnsupportedPriority |

Menção, referência e conversa direta não demonstram responsabilidade. A política não converte recomendação em obrigação; a prioridade de classificação permanece no contrato. Contexto explícito é fornecido pela composição sintética confiável: não há inferência automática de episódio. EpisodeId é um identificador derivado de escopo (partição, conversa, versões e token explícito), não texto original. Um episódio ou a mesma identidade com alerta simulado anterior de prioridade igual ou superior suprime repetição dentro das mesmas versões. Escalonamento P2 → P1 é permitido. Sem episódio explícito não há agrupamento entre mensagens distintas. Não há janela de expiração nesta versão: cabe à composição fornecer tokens diferentes para episódios distintos. Alterações de configuração separam decisões. Histórico de alertas simulados não é apagado por edição ou exclusão; a exclusão registra tombstone interno, sem produzir nova decisão pública. Adiamento não representa agendamento ou emissão futura.

Estado em JSON limitado a 10.000 revisões/16 Mi caracteres; validação de contrato, partição, sequência e limites; sem texto. Estado e classificação são entradas da composição confiável, não assinatura/autenticação. O envelope ENG-03 fornece correlação de entrega; a classificação v1 não contém DeliveryId. Não persistir operacionalmente. A política não calcula relevância nem eficácia real.

## Integração M4/M5 (especificação, não implementação)

ENG-08 receberá evento, envelope de integridade, classificação/atenção opcionais e catálogo versionado. Entregas observadas (incluindo duplicatas) são distintas de eventos lógicos, revisões e estoque atual. Duplicatas de replay não reaplicam contribuição; a identidade de entrega está no envelope, não em MetricContribution v1, devendo integrar ContributionId determinístico. A exclusão retrai contribuições vigentes sem apagar histórico; a decisão de atenção passada não comprova alerta emitido. Métricas de decisão simulada devem ter IDs próprios, separados de ALERT_COUNT real. Atenção desconhecida/indisponível não equivale a zero. ENG-09 receberá contribuições e contexto de cobertura/janela, partições e versão explícitas, com reconciliação por numerador/denominador, janelas semiabertas e estado candidato. A consolidação não somará razões nem misturará configurações incompatíveis. A classificação vigente deve ser substituível por revisão, não duplicada. O contexto de cobertura não pode ser inferido apenas da presença de contribuições. Contratos v1 inalterados; se não representarem um indicador, documentar limitação e solicitar autorização antes de alterá-los.

## Gate M3

43 asserções previstas; corpus complementar versionado em tests/fixtures/attention/scenarios.v1.json, separado do perfil de termos profile.v1.json; preservação da integração de 37 entregas, 35 decisões, uma duplicata, uma exclusão e duas interrupções; replay de 37 duplicatas. Sem medição de acurácia empírica. O teste do catálogo usa o snapshot ampliado da suíte M2, não altera o catálogo versionado nem suas evidências. A suíte compara lotes 7 e 3, incluindo estado final de integridade e atenção; ampliar os cenários de reconciliação em M4/M5. Windows PowerShell 5.1 ainda não executado neste candidato. M4 bloqueado até o gate aprovado.

M3 aprovado tecnicamente em 02/12/2026 no SHA `0509220b91dfdb19d2e8f567eee1b502d229d462`, evidência Windows fornecida pelo responsável: Windows 10.0.26300.0, PS Desktop 5.1.26100.9818, 64 bits; identidade/codificação 45/45, parser 32/32 (19/19 na suíte), Attention 43/43, exit 0, workspace preservado. Integração: 37 entregas, 35 decisões, uma duplicata, uma exclusão, duas interrupções, lotes 7/3 equivalentes e replay integral de 37 duplicatas sem alteração. Distribuição histórica preservada (Greeting=1, Demand=0, Inconclusive=34); corpus complementar 13/13 cenários. 436 evidências anteriores preservadas em SHAs distintos, não reexecutadas; total acumulado 479 casos. M4 liberado dentro do mandato B, homologação humana final pendente. Não confundir testes funcionais com acurácia semântica.

## Candidato M5-PERF-04

O motor mantém um contexto privado por instância carregada, ligado à origem, ao snapshot exato, ao validador efetivo e ao JSON v1 recebido. Cabeças de eventos e alertas por escopo permitem validar e decidir a chegada corrente com reaproveitamento de provas históricas. Estado externo, mudança de dependência ou reimportação seguem pela leitura integral. Quando o prefixo é emitido pelo próprio motor, a atualização serializa uma linha e anexa seu fragmento. Mantêm-se a política de episódios, a correlação de entrega pelo ENG-03, os tombstones, os limites e a confirmação coordenada pelo chamador. O parâmetro final opcional `-Telemetry ([ref]$amostra)` preenche medidas sintéticas fora do resultado v1. [Equivalência, medidas e limites](../engineering/M5-PERF-04.md).
