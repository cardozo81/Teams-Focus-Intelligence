# Teams Focus Intelligence (TFI)

**PoC experimental | ENG-03 homologado para avanço | M0 aprovado (323/323) | ENG-05 homologado para avanço | Entrega B autorizada | ENG-06 validado tecnicamente (51/51) | M3 aprovado tecnicamente (43/43)**

O TFI pretende melhorar a gestão pessoal da atenção em comunicações corporativas, identificando demandas, relevância e padrões de comunicação. A volumetria de mensagens não equivale à produtividade.

## Situação atual

Esta entrega contém fundação documental, contratos v1, TFI.Contracts 0.1.1 homologado para avanço e adaptador sintético 0.1.0 validado localmente em PowerShell 5.1 (50/50 casos), homologado para avanço; suíte integrada F0-006 aprovada localmente em PS5.1 (24/24), homologada para avanço. ENG-01 mínimo (TFI.Collection 0.1.0) implementado e validado localmente em PS5.1 (35/35), homologado para avanço. ENG-04/Policy mínimo (TFI.Configuration 0.1.0) implementado e validado localmente em PS5.1 (52/52), homologado para avanço. ENG-02 mínimo (TFI.Normalization 0.1.0) implementado e validado localmente em PS5.1 (51/51), homologado para avanço. ENG-03 mínimo (TFI.Integrity 0.1.0) implementado e validado localmente (62/62), homologado para avanço pelo responsável em 02/12/2026. ENG-05 mínimo (TFI.MessageAnalysis 0.1.0) implementado e validado localmente em Windows PowerShell 5.1 (62/62; regressão integral M1 385/385), homologado para avanço em 02/12/2026. ENG-06 mínimo (TFI.Classification 0.1.0) implementado e validado tecnicamente no reteste focalizado em PS5.1 (51/51); homologação final da entrega B pendente. No catálogo padrão, 34 de 35 classificações foram inconclusivas e nenhuma demanda foi classificada; a utilidade analítica ainda exige validação com cenários sintéticos representativos. ENG-07 Attention 0.1.0 aprovado tecnicamente em PS5.1 (43/43); M4 liberado. Coletor real, demais motores, dashboard, IA e armazenamento operacional ainda não foram implementados. O diagnóstico histórico, relatado como executado em Windows PowerShell 5.1, não integra esta entrega.

## Escopo e execução

- Baseline: Windows PowerShell 5.1; PowerShell 7 como compatibilidade complementar.
- PoC: Teams desktop para Windows, inicialmente por fonte sintética. Coleta real depende de autorização e homologação.
- Outlook desktop: evolução independente, sem código ou dependência na PoC.
- IA opcional; o núcleo não depende de saldo, provedor ou conectividade.
- Nenhum dado corporativo real, credencial ou mensagem original pertence a este repositório.

Ainda não há comando de execução da aplicação. Para validar os contratos, execute no workspace sincronizado: `& ./tests/contracts/Test-TfiContracts.ps1`. Não confundir especificações com funcionalidades existentes.

[Catálogo de contratos v1](contracts/v1/README.md)

## Documentação

[Instruções de agentes](AGENTS.md) · [Arquitetura](docs/architecture/ARCHITECTURE.md) · [Requisitos](docs/requirements/REQUIREMENTS.md) · [Segurança](docs/governance/SECURITY.md) · [Roadmap](docs/project/ROADMAP.md) · [Status](docs/project/PROJECT-STATUS.md) · [Contribuição](docs/engineering/CONTRIBUTING.md) · [Histórico](CHANGELOG.md)

[Simulador sintético](docs/architecture/SYNTHETIC-SOURCE.md) — teste específico: `& ./tests/synthetic/Test-TfiSynthetic.ps1`.

[Gate integrado da fundação](docs/project/FOUNDATION-GATE.md) — teste específico: `& ./tests/integration/Test-TfiFoundation.ps1`.

[Motor de coleta ENG-01](docs/architecture/COLLECTION.md) — teste: `& ./tests/unit/Test-TfiCollection.ps1`. [Gate de ambientes e integridade](docs/governance/EXECUTION-ENVIRONMENTS.md): executar apenas em desenvolvimento local nesta atividade.

[Motor de configuração ENG-04](docs/architecture/CONFIGURATION.md) — teste: `& ./tests/unit/Test-TfiConfiguration.ps1` (somente desenvolvimento local).

[Motor de normalização ENG-02](docs/architecture/NORMALIZATION.md) — teste: `& ./tests/unit/Test-TfiNormalization.ps1` (somente desenvolvimento local).

[Motor de integridade ENG-03](docs/architecture/INTEGRITY.md) — teste: `& ./tests/unit/Test-TfiIntegrity.ps1` (somente desenvolvimento local sintético).

Operação futura por ponto de entrada único, arquivos de configuração próprios e acesso simplificado aos relatórios: [issue #3](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/3). Os comandos de engenharia acima não são a interface de uso final.

[Plano do piloto sintético](docs/project/TFI-PILOT-001.md) · [Mandato remoto vigente M0–M1](docs/engineering/TFI-PILOT-001-REMOTE.md) · [Diretrizes de relatórios interativos](docs/architecture/REPORTING.md). Desenvolvimento exclusivo em `main`; a implementação não equivale à homologação.

Atualização M4: ENG-08 Metrics 0.1.0 candidato sintético (76 definições de catálogo, 41 casos previstos); gate Windows pendente. ENG-09 somente após M4 aprovado. [Método](docs/architecture/METRIC-CONTRIBUTIONS.md).

## Atualização de estado

M4 aprovado tecnicamente (41/41, 520 casos acumulados em SHAs distintos). M5 liberado, ainda não implementado. [Catálogo de tarefas e prompts IA](docs/architecture/AI-TASKS-AND-PROMPTS.md) — especificação futura, sem dependência operacional.

M5 / ENG-09 Consolidation 0.1.0: candidato sintético implementado, gate Windows pendente (48 casos previstos). [Porta, reconciliação e limitações](docs/architecture/CONSOLIDATION.md). Entrega B não homologada; C não autorizada.
