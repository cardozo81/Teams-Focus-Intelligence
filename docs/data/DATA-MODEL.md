# Modelo de dados e contratos candidatos

A F0-004 definirá schemas canônicos, tipos, nulabilidade, enums, invariantes, exemplos e validação compatível com Windows PowerShell 5.1. Parse JSON não equivale a validação. Não há schema executável nesta entrega.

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

Envelope candidato: SchemaVersion, CommunicationChannel, SourceMode, SourceAdapterId, SourceAdapterVersion, ClientSurface, InstanceId, EventId, EventRevision, OccurredAtUtc, ObservedAtUtc, ProcessedAtUtc, PolicyVersion, ConfigurationVersion, ChannelProfileVersion. Identidade de entrega, evento lógico, revisão e contribuição não são equivalentes. Minimizar identificadores; não pressupor equivalência de IDs entre adaptadores. Campos desconhecidos e não suportados explícitos.

## Exemplo ilustrativo, não schema definitivo

```json
{
  "SchemaVersion": "1.0",
  "CommunicationChannel": "Teams",
  "SourceMode": "Synthetic",
  "SourceLineage": [{"AdapterId": "Synthetic", "AdapterVersion": "0.1.0"}],
  "InstanceId": "demo-01",
  "MetricId": "EXCLUSIVE_GREETING_RATE",
  "MetricVersion": "1.0",
  "PeriodStartUtc": "2026-12-02T03:00:00Z",
  "PeriodEndUtc": "2026-12-03T03:00:00Z",
  "BusinessTimeZone": "E. South America Standard Time",
  "TimeBasis": "OccurredAtUtc",
  "Unit": "Ratio",
  "MetricNumerator": 15,
  "MetricDenominator": 100,
  "MetricValue": 0.15,
  "CoverageStatus": "Unknown",
  "CoverageRate": null,
  "PeriodStatus": "Provisional",
  "CompletenessStatus": "Unknown",
  "ClassificationVersion": "1.0",
  "ConfigurationVersion": "demo-config-01",
  "PolicyVersion": "demo-policy-01",
  "ChannelProfileVersion": "demo-teams-01",
  "ClassificationMethodBreakdown": {"RulesOnly": 100, "AiAssisted": 0, "HumanReviewed": 0, "Inconclusive": 0},
  "AiStatus": "Disabled",
  "AiQualityStatus": "NotEvaluated",
  "AiQualityEvaluationRef": null,
  "Revision": 1,
  "SharingScope": "Personal"
}
```

A razão de 15% se refere apenas aos elegíveis classificados; cobertura desconhecida. Sem texto original nos dados persistidos ou relatórios. Janelas [início, fim), UTC com fuso de negócio explícito. Separar horário do evento, observação, processamento e geração. Não imputar horário de envio desconhecido. Referências: [métricas](METRICS.md), [qualidade IA](AI-QUALITY.md), [privacidade](../governance/PRIVACY.md).
