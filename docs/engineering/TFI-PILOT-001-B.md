# TFI-PILOT-001 · Mandato vigente B — M2 a M5

Decisão expressa do responsável pelo produto, 02/12/2026: homologar TFI-F1B-005 para avanço e autorizar a implementação de M2 a M5, preservando gates técnicos individuais, contratos homologados e escopo exclusivamente sintético. Base funcional A homologada: `4069378313a2b3328d8e3e7789d11dd833380c0d` (385/385 PS5.1). Base documental inicial B: `8f55335191e64c3c24cdf0e6f6a52c75130d20df`. Um escritor por vez, somente main, ChatGPT/GitHub. Nenhum Codex, branch nova, CI, dados reais, IA operacional ou C. Não alterar os 18 contratos sem decisão própria. Cada marco candidato exige teste Windows PS5.1 no SHA exato antes de implementar o próximo; sem nova autorização intermediária de escopo, sem presumir aprovação de teste ou homologação final B.

| Marco | Entrega | Gate |
|---|---|---|
| M2 / TFI-F1B-006 | Classification 0.1.0; regra triestado, categoria primária e dimensões | Aprovado tecnicamente: reteste focalizado 51/51; 385/385 anteriores preservados; homologação B pendente |
| M3 / TFI-F1B-007 (proposto) | Attention; decisão simulada, contexto de episódio explícito, revisão e repetição | Liberado para implementação; validar supressão/adiamento/alerta/inconclusivo, sem efeito externo; não inferir destinatário, responsabilidade ou episódio de texto |
| M4 | Metrics; contribuições v1 e catálogo versionado | Separar entrega observada, mensagem lógica, estoque atual, revisões e classificação; janelas semiabertas, direção, desconhecidos, origem e denominador |
| M5 | Consolidation; substituição/retração de contribuições e estado limitado | Totais independentes, replay zero, edição/exclusão, outra partição de lote, versões e completude; não misturar históricos e estoque nem somar razões |

M2 usa análise M1, contexto canônico correlacionado, snapshot ENG-04, regras v1; não reanalisa texto. Executar gate de ambiente e sincronização por fast-forward em main, depois `powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\engineering\Test-TfiPilotM2.ps1 -ExpectedCommit <SHA completo confirmado>`. O reteste M2 foi aprovado, conforme registro abaixo. Os motores seguintes ainda não implementados.

No final B, demonstrar classificação e atenção explicáveis, indicadores reconciliados por período, origem, configuração e método, sem dashboard final. Revisão humana e homologação da entrega B antes de C. [Plano](../project/TFI-PILOT-001.md) · [Status](../project/PROJECT-STATUS.md) · [Testes](TEST-PLAN.md).

## Ajuste vigente de validação por impacto

O responsável determinou em 02/12/2026 que não sejam reexecutadas automaticamente suítes inalteradas, pois não há implementação concorrente. A seleção por delta e dependências transitivas passa a valer para M2–M5. Identidade/ancestralidade, integridade, parser e integração pertinente continuam obrigatórios. As oito suítes anteriores tiveram 385/385 aprovados no SHA `39d22038422f5a511e9f0a5f7f74b513666cfed5`; Classification exit 1. Reteste após correção da fixture: executar somente Classification (51 casos previstos), com o executor M2 atualizado. Não alterar contratos ou módulos homologados para fazer testes passarem. A evidência reutilizada não equivale a nova execução. M3 permanece condicionado à aprovação do reteste. [Política e testes](TEST-PLAN.md).

## Retomada vigente — após M2 aprovado

M2: 51/51 no SHA `bf49897c8fa2603756afbe0ce4d65fef5cd5a500`, Windows PS5.1 Desktop 5.1.26100.9818, 64 bits; 385/385 anteriores no SHA `39d22038422f5a511e9f0a5f7f74b513666cfed5` preservados sem nova execução. Entrega B já autorizada pelo responsável; implementar M3 agora, M4 após gate M3 aprovado, M5 após gate M4 aprovado. Não solicitar nova aprovação de escopo intermediária. Não implementar C, IA, coleta real, persistência operacional ou CI. Cada módulo independente com contrato v1, testes próprios, executor seletivo, documentação e commit atômico em main. É permitido preparar antecipadamente a especificação de M4/M5 e critérios integrados, sem publicar código dependente antes do gate anterior.

Risco de valor: no catálogo padrão, 1 saudação exclusiva, 0 demandas, 34 inconclusivas em 35 classificações. Preservar a referência original; complementar com perfil sintético explicitamente separado e corpus de avaliação independente que exercite demanda, urgência, foco/adiamento, repetição, edições, exclusões, desconhecidos e diferentes direções. Não mascarar inconclusivos, inventar cobertura ou forçar classificação para melhorar taxa. Não atribuir responsabilidade por alias/menção. Não alterar contratos ou motores homologados silenciosamente. Registrar resultado por perfil, versão e referência. O gate técnico M2 não equivale a aceite de utilidade gerencial; esta evidência deve estar presente na avaliação humana ao final de B.

Meta da entrega B: demonstração sintética integrada com decisões de atenção simuladas (sem emissão externa) e indicadores reconciliados, apta a alimentar relatórios futuros. Manter envelopes e dados derivados sanitizados, distinguir observações de entregas de identidades e revisões, separar histórico de estoque vigente, janelas semiabertas, denominadores/indisponibilidade e replay idempotente. Resultados comparáveis somente dentro de versões e partições compatíveis. [Plano de testes](TEST-PLAN.md) · [Status](../project/PROJECT-STATUS.md) · [Requisitos de apresentação futura](../architecture/REPORTING.md).

M3 / TFI-F1B-007: candidato Attention 0.1.0 implementado; 43 casos previstos e gate Windows pendente. A especificação de integração M4/M5 está em [ATTENTION.md](../architecture/ATTENTION.md). Não publicar implementação M4 antes de aprovação M3.

## M3 aprovado — M4 liberado

M3 aprovado tecnicamente em 02/12/2026 no SHA `0509220b91dfdb19d2e8f567eee1b502d229d462`, evidência Windows fornecida pelo responsável: Windows 10.0.26300.0, PS Desktop 5.1.26100.9818, 64 bits; identidade/codificação 45/45, parser 32/32 (19/19 na suíte), Attention 43/43, exit 0, workspace preservado. Integração: 37 entregas, 35 decisões, uma duplicata, uma exclusão, duas interrupções, lotes 7/3 equivalentes e replay integral de 37 duplicatas sem alteração. Distribuição histórica preservada (Greeting=1, Demand=0, Inconclusive=34); corpus complementar 13/13 cenários. 436 evidências anteriores preservadas em SHAs distintos, não reexecutadas; total acumulado 479 casos. M4 liberado dentro do mandato B, homologação humana final pendente. Não confundir testes funcionais com acurácia semântica.

## M4 / TFI-F1B-008 — candidato

TFI-F1B-008 / M4: ENG-08 Metrics 0.1.0, candidato sintético, catálogo v1 de 76 definições e 41 casos previstos no gate seletivo. Base funcional aprovada M3 `0509220b91dfdb19d2e8f567eee1b502d229d462`; 479 casos anteriores em SHAs distintos preservados, não reexecutados. Sem alterações aos contratos v1, módulos anteriores ou fixtures anteriores. Gate Windows pendente; M5 condicionado ao resultado. [Especificação da porta e semântica](../architecture/METRIC-CONTRIBUTIONS.md). M5 deverá distinguir histórico e estoque vigente com substituição/retração entre janelas e versões e preservar cobertura, método e idempotência. Não antecipar C ou implementar issues #5–#7 nesta entrega.

## M4 aprovado — M5 liberado

M4 / TFI-F1B-008 aprovado tecnicamente em 02/12/2026 no SHA `4a86d62aef8ff8bfb0ad1a475a13e894ced22007`: Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818, 64 bits; identidade/codificação 49/49, parser 36/36 (21/21 na suíte), Metrics 41/41, exit 0, workspace preservado. Duas execuções equivalentes no mesmo SHA, contabilizadas uma vez. Integração: 37 observações, 36 entregas distintas, 34 criações, uma edição, uma exclusão, duas interrupções, 35 classificações (Greeting=1; Demand=0; Inconclusive=34), replay sem novas contribuições. 479 casos anteriores preservados em SHAs distintos sem reexecução; total acumulado 520. M5 liberado pelo mandato B, ainda não implementado nesta atualização documental; homologação humana B pendente.

## M5 / TFI-F1B-009 — candidato

TFI-F1B-009 / M5: ENG-09 Consolidation 0.1.0 implementado como candidato exclusivamente sintético; 48 asserções previstas na suíte própria, incluindo integração de nove motores, lotes 7/3 e replay. Base funcional M4 `4a86d62aef8ff8bfb0ad1a475a13e894ced22007`; 520 casos anteriores em onze suítes, SHAs distintos, preservados por delta, não reexecutados. Contratos v1, motores anteriores, configurações e fixtures inalterados. Gate Windows PS5.1 pendente. Entrega B ainda não homologada; C não autorizada. [Porta e método](../architecture/CONSOLIDATION.md). Executar gate seletivo com Test-TfiPilotM5.ps1 e SHA exato. Após aprovação técnica, preparar homologação humana da entrega B, incluindo lacuna de utilidade semântica. Não iniciar C.
