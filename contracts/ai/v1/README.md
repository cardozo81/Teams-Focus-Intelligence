# Contratos aditivos de evidência sintética

Os contratos fechados `AiEnrichmentResult`, `AiQualityEvaluation`, `EffectiveConfiguration` e `AuditEvent` do [registro v1](../../v1/README.md) continuam atendendo aos consumidores anteriores. TFI.Multichannel/1.4 usa os contratos adicionais abaixo no coordenador e não modifica as decisões dos domínios.

| Versão | Conteúdo |
|---|---|
| `TFI.Ai.Configuration/1.0` | Política fechada, catálogos de provedores e modelos, perfis, rotas, limites, idiomas e referências sintéticas de credencial. |
| `TFI.Ai.Prompts/1.0` | Seis IDs estáveis, templates estáticos, versão, tarefa, canais, idioma, critérios de evidência, parâmetros e contrato de saída. |
| `TFI.Ai.EffectiveConfiguration/1.0` | Snapshot por execução, fingerprint SHA-256, fornecedor/modelo/versão, deployment, perfil/esforço, prompt/versão/hash e limites resolvidos. A projeção pública exclui referências a credenciais. |
| `TFI.Ai.Request/1.0` | Tarefa e canal, snapshot, rota, idiomas, rubrica categórica e a única referência opaca do contexto atual. Identidade canônica e revisão permanecem na fila do coordenador. |
| `TFI.Ai.Response/1.0` | Estado fechado, esforço efetivo quando informado, unidades simuladas, latência simulada, abstenção ou atributo tipado com referência de suporte. |
| `TFI.Ai.QualityEvaluation/1.0` | Corpus e configuração por fingerprint, partição de canal/tarefa/modelo/versão/esforço/perfil/prompt, amostra, matrizes, métricas por classe, abstenção, divergência, regressão, contraste de acertos e recursos simulados. |
| `TFI.Ai.Insights/1.0` | Estado atual, configuração efetiva, saldo, agregados operacionais por partição, qualidade da configuração corrente. |

`MessageSemantics` aceita evidência de demanda ou caráter informativo mediante sinal categórico. `CalendarSemantics` aceita evidência de finalidade individual ou de coordenação mediante modalidade e papel verificados. Uma saída `Succeeded` exige suporte `signal-1` do próprio envelope, sem contraprova, com confiança nominal ausente. Conflito ou evidência precária implica abstenção ou recusa. A saída fechada não transporta texto, nomes, ferramentas, comandos ou alterações de estado de terceiros. Referências valem apenas dentro do envelope.

O registro durável do schema 6 associa decisão da camada IA, reserva e reconciliação à chave canônica de domínio/escopo/revisão/tarefa. O estado é um código sanitizado. A chave e os IDs de evento não integram a apresentação. Entrada de tema livre e saída de relações com alvos candidatos continuam fora do contrato executável. Os IDs de prompt para relações, grupo e insights têm versões de catálogo para futura especificação própria.
