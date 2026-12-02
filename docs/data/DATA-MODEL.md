# Modelo de dados e contratos v1

F0-004 implementa o [catálogo canônico v1](../../contracts/v1/registry.json), com 18 definições fechadas, tipos, nulabilidade, enums, limites e exemplos. A documentação abaixo descreve fronteiras e não substitui o schema. O módulo TFI.Contracts valida objetos desserializados e invariantes específicas; execução em Windows PowerShell 5.1 aprovada no reteste F0-004. Parse JSON não equivale a validação.

| Contrato | Fronteira | Persistência permitida |
|---|---|---|
| SourceCapabilities | Canal, versão, capacidades, estado e limitações | Metadados minimizados |
| SourceEvent | Identidade, revisão, tempos, conteúdo autorizado | Transitório |
| CanonicalEvent | Envelope e semântica normalizada | Transitório |
| IntegrityDecision | Aceito, duplicado, correção, inconclusivo e motivo | Estado mínimo |
| EffectiveConfiguration | Snapshot versionado, origem, vigência | Própria, protegida, sem segredo |
| MessageAnalysis | Evidências e características | Derivados, sem texto |
| ClassificationResult | Dimensões, método, confiança, limitações | Derivados autorizados |
| AttentionDecision | Prioridade, episódio, deduplicação | Derivados autorizados |
| AiEnrichmentResult | Evidência estruturada, estado e proveniência | Sem prompt/resposta bruta |
| AiQualityEvaluation | Referência, amostra, métricas e versões | Estatísticas minimizadas |
| MetricContribution | Chave idempotente, revisão, valor | Retenção limitada |
| ConsolidatedMetric | Período, unidade, valor, linhagem, qualidade | Própria protegida |
| ShareableMetric | Projeção mínima e escopo autorizado | Futuro |
| HumanFeedback / AuditEvent | Rótulo/ação estruturada e resultado | Própria sanitizada |

Envelope de referência (campos variam por contrato): SchemaVersion, CommunicationChannel, SourceMode, SourceAdapterId, SourceAdapterVersion, ClientSurface, InstanceId, EventId, EventRevision, OccurredAtUtc, ObservedAtUtc, ProcessedAtUtc, PolicyVersion, ConfigurationVersion, ChannelProfileVersion. Identidade de entrega, evento lógico, revisão e contribuição não são equivalentes. Minimizar identificadores; não pressupor equivalência de IDs entre adaptadores. Campos desconhecidos e não suportados explícitos.

## Exemplos e evolução

Consultar [fixtures sintéticas canônicas](../../contracts/v1/examples/synthetic-contracts.json), incluindo ConsolidatedMetric, configuração mínima, perfis de canal e erro estruturado. Janelas [início, fim), UTC com fuso de negócio explícito. Não imputar horário desconhecido. O catálogo v1 tem campos explícitos de versão, identidade, entrega/revisão, estado de valor, cobertura, método, proveniência e qualidade. Validação estrutural não autoriza operação real. Identidade entre fontes, deduplicação, reconciliação, cálculo empírico de métricas, precedência de políticas e persistência serão implementados em seus motores próprios. Referências: [métricas](METRICS.md), [qualidade IA](AI-QUALITY.md), [privacidade](../governance/PRIVACY.md), [limites do validador](../../contracts/v1/README.md).
