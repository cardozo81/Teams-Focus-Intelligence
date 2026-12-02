# TFI-F0-006 — Gate integrado da fundação

Estado: suíte implementada e aprovada localmente em PS5.1 (24/24); homologação humana concedida em 02/12/2026. F0-005 homologada para avanço em 02/12/2026, com 50/50 casos; F0-004 já homologada, 49/49 casos. Evidências anteriores não substituem a nova suíte.

## Escopo e fronteiras

Integração de teste: configuração da aplicação + perfil Teams sintético + configuração do simulador → adaptador → SourceCapabilities/SourceEvent → validação, serialização em memória e projeção exclusivamente de teste para CanonicalEvent. Nenhuma implementação de ENG-01, ENG-02, ENG-03 ou ENG-04 nesta atividade. Nenhuma persistência, alertas, coleta real, Outlook ou IA. Projeção de teste utiliza PolicyVersion fictícia e ProcessedAtUtc igual a ObservedAtUtc; não constitui política resolvida, normalização ou tempo real de processamento.

| Fronteira | Verificação |
|---|---|
| Contracts → adaptador | Dependência explícita por caminho na chamada, sem dependência inversa |
| Configuração → perfil | Canal, modo, versão, habilitação e restrições da PoC |
| Adaptador → consumidor | Capacidade, linhagem, campos observáveis, lote, cursor, estado e falhas |
| SourceEvent → CanonicalEvent | Round-trip em memória, preservação de campos, versões e validação |
| CanonicalEvent → derivados | Exemplo de rejeição de texto bruto; não há análise efetiva |

Referência independente para configuração padrão v1: 37 entregas, 36 IDs de entrega distintos, 34 IDs lógicos distintos, duas revisões de nível 2 e dois estados de indisponibilidade. Contagens apenas para asserção, não deduplicação de produção. Comparação de sequência com lote 100, 1, 7 e 3 e retomada após reimportação; instância diferente exige cursor próprio.

## Achados e decisões de engenharia

| ID | Achado | Tratamento |
|---|---|---|
| FND-01 | ApplicationConfiguration admite MaxBatchSize até 1000, adaptador 1–100; capacidade não publica limite numérico | No teste, min(limite da aplicação, limite documentado do adaptador, tamanho pedido); futuro ENG-01/04 deve resolver limites por porta sem hardcode universal. Não alterar schema v1 agora. |
| FND-02 | Configurações válidas isoladamente podem ser incompatíveis entre si | Predicado explícito apenas na suíte. Futuro ENG-04/Policy deve validar composição e falhar fechado antes de coleta. |
| FND-03 | CanonicalEvent requer versão de política/configuração/perfil e ProcessedAtUtc; fluxo de roadmap posicionava configuração depois de normalização | Resolver política e snapshot mínimo antes de produzir CanonicalEvent; análise/classificação consomem snapshot. Não implementar resolução agora. |
| FND-04 | Cursor sintético depende da configuração e não é autenticado; sequência reconstruída em memória | Adequado à fundação; não usar como cursor real ou mecanismo de autorização. Medir desempenho e definir persistência em atividades próprias. |
| FND-05 | Cobertura Known é capacidade sintética, não cobertura real nem métrica validada | Não extrapolar para Teams; referência independente futura para cobertura de coleta. |
| FND-06 | PS7 não executado; parse de datas pode variar por versão | Suíte usa DateKind String quando disponível; PS5.1 é gate obrigatório, PS7 complementar continua pendente até teste próprio. |

Revisão estática do código e documentação não comprova ausência de todos os efeitos colaterais. O teste não acessa Teams, Outlook, credenciais ou rede; não escreve resultados em disco. Repositório e configuração somente sintéticos. Não há CI Windows implementada.

## Execução e gate

Em sessão PowerShell limpa (sem módulos TFI previamente carregados), no workspace sincronizado: `& ./tests/integration/Test-TfiFoundation.ps1`. A suíte verifica sintaxe nativa antes de importar, 24 asserções integradas, versões/exports, configuração, 18 contratos/fixtures disponíveis, envelopes, limites, erros e isolamento. As verificações de cada evento são pré-condições internas, não contadas como casos separados. Não repetir indiscriminadamente as suítes isoladas, cujo código permanece intacto.

Gate: codificação dos arquivos desta atividade aprovada; parser 5/5; 24/24 asserções; nenhum efeito indevido no workspace; evidências registradas; aprovação humana. Qualquer falha impede homologação. Não avançar automaticamente para Fase 1.

## Próxima fatia proposta (após gate)

1. TFI-F1B-001: contrato operacional de entrada/consumo e ENG-01 mínimo; estado, limites e cursor, somente fonte sintética.
2. TFI-F1B-002: ENG-04 mínimo e Policy para snapshot explícito; regras de precedência e bloqueios.
3. TFI-F1B-003: ENG-02 Normalization e testes isolados de CanonicalEvent.
4. TFI-F1B-004: ENG-03 Integrity; duplicatas, revisões e ordem; sem persistência real inicialmente.
5. Demais atividades: ENG-05/06, ENG-07, ENG-08/09, persistência própria, ENG-10/13 e HTML local; IA opcional posteriormente conforme issue #1.

TFI-F1B-001 a TFI-F1B-004 foram homologadas para avanço. Em 02/12/2026, o responsável autorizou iniciar o ENG-05 sintético após a regressão da base. Os marcos a partir do ENG-06 seguem propostos. Trilha de fontes reais independente, condicionada a autorização institucional; diagnóstico original e ADRs históricas pendentes, não reconstruir. Rollback por revert controlado dos commits desta atividade, sem reescrita.

## Resultado do gate técnico

Validação local aprovada no commit 179cc6239786e1f9c99a00eb8c4d03ec2ce8caf7: Windows PowerShell 5.1.26100.9818, encoding 10/10, parser 5/5, asserções 24/24, workspace preservado. Evidência detalhada em [PROJECT-STATUS.md](PROJECT-STATUS.md). Homologação humana concedida posteriormente; TFI-F1B-001 autorizada, somente sintética. Os achados FND-01–06 permanecem diretrizes/limitações a tratar nas atividades correspondentes, não funcionalidades implementadas.
