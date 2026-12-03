# Registro de decisões arquiteturais

Registro de fundação. IDs históricos ADR-001 a ADR-064 foram mencionados em planejamento anterior, mas o texto individual não está disponível nesta entrega. Não reconstruir, renumerar ou afirmar homologação. Reservar esses IDs. As decisões seguintes recebem IDs novos a partir de ADR-065; aprovação de escopo/metodologia não é homologação funcional.

| ID | Status | Contexto e decisão | Justificativa, consequência e dependência |
|---|---|---|---|
| ADR-065 | Aprovada como metodologia | ChatGPT implementa por integração GitHub; remoto referência oficial | Elimina intermediação; commits delimitados por atividade; testes locais via script quando necessários |
| ADR-066 | Proposta de fundação | Monólito modular, portas/adaptadores e contratos | Isolamento sem processos redundantes; depende de testes de dependências |
| ADR-067 | Requisito obrigatório | Teams desktop sintético primeiro; Outlook futuro | Reduz escopo e risco; coleta real depende de autorização e homologação |
| ADR-068 | Requisito obrigatório | Somente leitura absoluta das origens, base própria e expurgo restrito | Evita efeitos colaterais e retenção indevida; testes de limites antes de operação real |
| ADR-069 | Requisito obrigatório | IA opcional, fallback determinístico, qualidade empírica distinta de confiança | Evita bloqueio e falsa precisão; exige testes comparativos |
| ADR-070 | Proposta de fundação | Configuração versionada, snapshot imutável e política superior | Rastreabilidade; exige validação de precedência |
| ADR-071 | Requisito obrigatório | Consolidação por canal, modo, período, unidade, versão e linhagem | Evita agregação inválida; exige reconciliação |
| ADR-072 | Proposta de fundação | UTF-8 BOM no PowerShell próprio, sem BOM em demais textos conforme padrão; LF | Compatibilidade 5.1 e Git; testar bytes/round-trip e preservar Diagnose.ps1 |
| ADR-073 | Proposta futura | Gestor consulta camada central autorizada, publicação unidirecional de indicadores | Sem acesso a estações; depende de patrocínio, autorização, RBAC e infraestrutura |
| ADR-074 | Proposta de fundação | Layout evolutivo, sem pastas vazias; contratos antes de simulador | Evita fachada; depende da homologação F0-003 e F0-004 |

| ADR-075 | Implementada, teste local aprovado e homologada para avanço | Catálogo v1 único em JSON Schema 2020-12, subconjunto explícito; validador de objetos PowerShell próprio e invariantes | Sem dependência externa obrigatória; versão fechada, não oferece validação JSON Schema genérica, parse bruto ou autorização; validar em PS5.1 antes do simulador |

| ADR-076 | Implementada, validada e homologada para avanço | Catálogo sintético separado do gerador determinístico, relógio virtual e cursor por configuração | Contratos v1 intactos; envelope operacional interno, sem persistência; ver SYNTHETIC-SOURCE.md |

| ADR-077 | Proposta de composição registrada em F0-006; validação integrada de teste aprovada; homologada para avanço da fundação | Resolver política/snapshot mínimo antes de CanonicalEvent e combinar limites de aplicação e capacidade de fonte | Preserva contratos v1; predicado e projeção de teste não são motores de produção; ver gate F0-006 |

| ADR-078 | Implementada em F1B-001; validada e homologada para avanço | Porta interna v1 injetada explicitamente, teto da fonte declarado, lote integral validado e erro sanitizado | Sem descoberta automática ou execução de código configurável; somente Teams sintético; contratos canônicos intactos; ver COLLECTION.md |

| ADR-079 | Implementada em F1B-002; validada e homologada para avanço | Política sintética fixa, camadas declarativas e snapshot JSON destacado/versionado; dicionários e regras tipadas sem execução arbitrária | Contratos v1 intactos; hashes internos apenas sintéticos, matching/avaliação e ativação persistente futuros; ver CONFIGURATION.md |

| ADR-080 | Implementada em F1B-003; validada e homologada para avanço | Normalização atômica em lote, snapshot íntegro e vigente no horário de processamento injetado; preservação dos 19 campos e versões | Sem deduplicação, classificação ou gravação; SHA-256 não autentica; composição deve vincular o snapshot à coleta; ver NORMALIZATION.md |

| ADR-081 | Implementada em F1B-004, validada e homologada para avanço | Ledger sintético por partição e revisão, sem texto; decisões v1 e referência anterior, limite sem expurgo, idempotência de entrega | Hash apenas sintético; estado confiável, sem persistência ou aplicação de métricas; baseline ausente inconclusivo; ver INTEGRITY.md |

Mudanças devem registrar contexto, decisão, consequências, dependências, status, evidência e relação com requisitos. Recuperar histórico sem sobrescrever estes registros; se houver colisão comprovada, reconciliar explicitamente. Requisitos em [REQUIREMENTS.md](../requirements/REQUIREMENTS.md).

## ADR-082 · Delegação supervisionada para o piloto sintético

**Proposta histórica, superada pela ADR-083.** O Codex local poderia ser designado como executor de um escopo enumerado, em ambiente Windows restrito, com um único escritor e um gate técnico por marco. O ChatGPT revisaria pelo GitHub. A regressão da base e o ENG-05 constituíam o primeiro mandato delimitado. Não usar esta proposta como instrução vigente.

## ADR-083 · Retomada remota e main exclusiva

**Aprovada como metodologia pelo responsável em 02/12/2026.** Restabelecer ADR-065 como fluxo de implementação: ChatGPT por integração GitHub, somente main, sem novas branches. Um escritor por vez, base fixa, commits delimitados, revisão de diff e avanço sem força; distinguir candidato de referência homologada. Revert controlado em caso de falha. A desativação da execução local pelo Codex não dispensa Windows PowerShell 5.1 nem permite executar em ambiente não autorizado. M0 antecede M1; B e C aguardam autorização. [Mandato remoto](../engineering/TFI-PILOT-001-REMOTE.md).

## ADR-084 · Apresentação analítica local

**Requisito de produto registrado, implementação futura.** ENG-13 consome modelos derivados autorizados, separa apresentação de cálculo de domínio e produz relatórios locais interativos com qualidade executiva, acessibilidade, rastreabilidade de filtros e cobertura. Sem texto original, CDN, telemetria ou IA obrigatória. A escolha de biblioteca, formato de exportação e raiz de gravação exige avaliação específica. [Diretrizes](REPORTING.md) · [Issue #5](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/5).

## ADR-085 · Evidências lexicais transitórias do ENG-05

Candidato TFI-F1B-005, sem homologação. Porta unitária por evento com correlação explícita da decisão ENG-03 e snapshot ENG-04; somente criações aceitas e edições aplicadas produzem MessageAnalysis v1. Exact/Phrase/Glob restritos, normalização configurável e prova conservadora do restante neutro por segmentos literais; alvo formal desconhecido, ausência lexical distinta de conclusão semântica, sem copiar conteúdo para derivados. Vocabulário estável e versionado pela evidência LexicalMethodV1. Não altera contratos nem avalia regras do ENG-06. Limites e testes em [MESSAGE-ANALYSIS.md](MESSAGE-ANALYSIS.md); aceite depende de PS5.1 e homologação humana.

Validação local da ADR-085: em 02/12/2026, 62/62 casos específicos e 385/385 no gate M1, no SHA `4069378313a2b3328d8e3e7789d11dd833380c0d`, conforme evidência de console do responsável. Homologação humana pendente. Sem alteração do método ou contratos neste registro.

## ADR-086 · Classificação determinística v1 e prioridade de regras

Candidato M2 autorizado. Avaliar AllOf/AnyOf/NoneOf em lógica triestado, menor prioridade numérica primeiro; condição superior desconhecida impede selecionar resultado inferior. Não ampliar os três resultados parametrizáveis v1. Guardas de evidência prevalecem sobre regra permissiva; sinais secundários permanecem códigos fechados, sem responsabilidade presumida. Confiança nominal versionada, não precisão empírica. [Método](CLASSIFICATION.md). A validação local é obrigatória antes de M3. M1 homologado para avanço pelo responsável em 02/12/2026, entrega B autorizada, C pendente.

Validação técnica da ADR-086: M2 aprovado no reteste focalizado (51/51, SHA `bf49897c8fa2603756afbe0ce4d65fef5cd5a500`, PS5.1). A distribuição padrão (1 saudação, 0 demandas, 34 inconclusivas) exige avaliação de utilidade com referência sintética complementar sem alterar o significado do método ou forçar resultados. M3 liberado dentro da autorização B; homologação humana final pendente.

## ADR-087 · Atenção simulada e estado candidato M3

Política de atenção v1 sem alteração de classificação, sem IA ou notificação. Contexto explícito, repetição por identidade/episódio e versões, escalonamento P1, tombstone e histórico preservado. Estado candidato confirmado coordenadamente pela composição; não persistir. [Método](ATTENTION.md). Gate Windows pendente.

## ADR-088 · Contribuições de métricas e estoque candidato

Catálogo v1 fechado; janela civil diária por ObservedAtUtc; contribuições de entrega, revisão histórica e estoque vigente separadas; IDs determinísticos, razão das somas, estados desconhecidos explícitos, decisão simulada não significa alerta emitido. Mesmo DeliveryId: replay sem novas contribuições; nova entrega da mesma revisão: contagem própria. Replace/Retract são instruções para consolidação futura, não estado operacional persistido. [Método](METRIC-CONTRIBUTIONS.md). Gate M4 pendente.

## ADR-089 · Persistência transacional local

Proposta do PERF-04. Avaliar SQLite primeiro, com compatibilidade .NET Framework, pacote x64 autorizado, confirmação de evento/cursor e projeções recuperáveis. Adoção e prova executável exigem mandato próprio. [Alternativas, dados e critérios](ADR-089-PERSISTENCIA-LOCAL.md).
