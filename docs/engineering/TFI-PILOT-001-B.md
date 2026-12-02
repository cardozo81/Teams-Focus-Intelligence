# TFI-PILOT-001 · Mandato vigente B — M2 a M5

Decisão expressa do responsável pelo produto, 02/12/2026: homologar TFI-F1B-005 para avanço e autorizar a implementação de M2 a M5, preservando gates técnicos individuais, contratos homologados e escopo exclusivamente sintético. Base funcional A homologada: `4069378313a2b3328d8e3e7789d11dd833380c0d` (385/385 PS5.1). Base documental inicial B: `8f55335191e64c3c24cdf0e6f6a52c75130d20df`. Um escritor por vez, somente main, ChatGPT/GitHub. Nenhum Codex, branch nova, CI, dados reais, IA operacional ou C. Não alterar os 18 contratos sem decisão própria. Cada marco candidato exige teste Windows PS5.1 no SHA exato antes de implementar o próximo; sem nova autorização intermediária de escopo, sem presumir aprovação de teste ou homologação final B.

| Marco | Entrega | Gate |
|---|---|---|
| M2 / TFI-F1B-006 | Classification 0.1.0; regra triestado, categoria primária e dimensões | Candidato implementado; primeira execução reprovada, 385 anteriores aprovados; reteste focalizado 51 casos pendente |
| M3 | Attention; decisão simulada, contexto de episódio explícito, revisão e repetição | Validar supressão/adiamento/alerta/inconclusivo, sem efeito externo; não inferir destinatário, responsabilidade ou episódio de texto |
| M4 | Metrics; contribuições v1 e catálogo versionado | Separar entrega observada, mensagem lógica, estoque atual, revisões e classificação; janelas semiabertas, direção, desconhecidos, origem e denominador |
| M5 | Consolidation; substituição/retração de contribuições e estado limitado | Totais independentes, replay zero, edição/exclusão, outra partição de lote, versões e completude; não misturar históricos e estoque nem somar razões |

M2 usa análise M1, contexto canônico correlacionado, snapshot ENG-04, regras v1; não reanalisa texto. Executar gate de ambiente e sincronização por fast-forward em main, depois `powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\engineering\Test-TfiPilotM2.ps1 -ExpectedCommit <SHA completo confirmado>`. Revisar resultados e limitações, corrigir causa de falha, registrar evidências antes de M3. Os motores seguintes ainda não implementados.

No final B, demonstrar classificação e atenção explicáveis, indicadores reconciliados por período, origem, configuração e método, sem dashboard final. Revisão humana e homologação da entrega B antes de C. [Plano](../project/TFI-PILOT-001.md) · [Status](../project/PROJECT-STATUS.md) · [Testes](TEST-PLAN.md).

## Ajuste vigente de validação por impacto

O responsável determinou em 02/12/2026 que não sejam reexecutadas automaticamente suítes inalteradas, pois não há implementação concorrente. A seleção por delta e dependências transitivas passa a valer para M2–M5. Identidade/ancestralidade, integridade, parser e integração pertinente continuam obrigatórios. As oito suítes anteriores tiveram 385/385 aprovados no SHA `39d22038422f5a511e9f0a5f7f74b513666cfed5`; Classification exit 1. Reteste após correção da fixture: executar somente Classification (51 casos previstos), com o executor M2 atualizado. Não alterar contratos ou módulos homologados para fazer testes passarem. A evidência reutilizada não equivale a nova execução. M3 permanece condicionado à aprovação do reteste. [Política e testes](TEST-PLAN.md).
