# Requisitos e rastreabilidade inicial

## Agenda analítica sintética — Onda 6B (#19, 05/12/2026)

| Critérios | Escopo rastreado |
| --- | --- |
| CAL-E01, E08 | Grade dia/semana/mês, lista e detalhe acessíveis, navegação integrada, estado por aba e HTML offline. |
| CAL-E02, E03 | Projeção imutável e versionada, filtros combináveis, recorte em segundos, união, sobreposição, pico e multiplicidade. |
| CAL-E04, E06 | Expansão controlada de recorrências, séries/exceções observadas e concentração por período. |
| CAL-E05, E09 | Jornada, feriados, provisórios, disponibilidade global e fragmentação configurável com cobertura suficiente. |
| CAL-E07 | Composição com denominadores, identidade canônica e superfícies observadas. |
| CAL-E10 | Reconciliação PS5.1/JS/HTML, Chrome offline e volumetria sintética de 31 dias. |

A extensão de apresentação é [TFI.Calendar.Analysis/1.0](../../contracts/calendar/analysis-v1/README.md). A matriz e os limites de aceite estão no [registro da Onda 6B](../engineering/TFI-WAVE-06B.md). CAL-01/03/06 reais, vínculos contextuais da #6 incorporados à #19 e avaliação independente seguem em trilhas próprias.

## Pacotes corporativos de validação — não produção (04/12/2026)

Decisão do responsável em 04/12/2026: a máquina corporativa receberá somente pacotes ZIP mínimos de validação, delimitados à atividade autorizada, sem clonar ou transportar o repositório completo. Esses artefatos são candidatos de engenharia para diagnóstico, prova de conceito e homologação controlada, não releases nem versões de produção. A identificação por marco, tentativa, SHA de origem e SHA-256 do pacote/arquivos é rastreabilidade técnica, não numeração de versão comercial. Exemplo futuro: TFI-REAL-02-TESTE-<sha-curto>.zip. Não criar tags, GitHub Releases, instaladores ou atualizadores de produção nesta fase. Não incluir Git, Codex, histórico, suítes de desenvolvimento ou dados desnecessários. Incluir apenas dependências transitivas estritamente necessárias à atividade, ponto de entrada quando aplicável, instruções, manifesto de integridade e configurações exemplificativas sem segredos. Separar código do banco, relatórios e parâmetros pessoais em raiz própria autorizada; preservar dados e configurações nas substituições de candidatos compatíveis, com procedimento de reversão revisado e sem migração implícita. Validar integridade e execução em ambiente pessoal antes de propor teste corporativo; autorização institucional específica permanece obrigatória para transferência, execução e tratamento. Nenhum pacote executável de coleta real está liberado: REAL-01B permanece pendente e REAL-02 depende de gate próprio. Não alterar runtime neste registro.

## Decisão vigente — M9E homologado com ressalvas / REAL-01 (04/12/2026)

REAL-01 (#20) autorizado apenas para preparação documental, diagnóstico de viabilidade e protocolo de exploração. Aprovação do produto não equivale a autorização institucional para estação, tenant, instalação, consentimento de aplicativo ou tratamento de mensagens. Inventário corporativo condicionado a autorização específica; primeira leitura controlada somente em REAL-02 mediante gate próprio. Sem Codex, sem alteração executável, sem sondagem de clientes ou coleta real. Não antecipar Outlook, agenda, IA ou paralelismo. RF-014 continua condicionado; não declarar RF-001/RNF-001 demonstrados em fonte real. [Mandato REAL-01](../engineering/TFI-REAL-01.md).

## M9D — execução concluída / M9E preparado (04/12/2026)

M9D concluído segundo marcador integral recebido (127 verificações, 156 avaliações); SEM02 sem falhas e New reproduz referência histórica. Comparação semântica integral e confirmação do cabeçalho da execução aguardam quatro linhas do console original. M9E preparado em caráter documental, sem homologação automática ou autorização de coleta real. [Dossiê M9E](../engineering/TFI-M9E.md).

## M8 — aplicação operacional (03/12/2026)

TFI-RF-017 e requisitos de monitoramento: entrada única, parâmetros próprios, início inclusivo por observação, cursor persistido, novos lotes, retomada, indisponibilidade, atualização do HTML independente do navegador e filtros preservados. Perímetro sintético, conforme [Mandato C2/M8](../engineering/TFI-PILOT-001-C2.md). M9 e coleta real permanecem bloqueados.

## Aplicação vigente a C1 — 03/12/2026

TFI-RF-008 e TFI-RF-018: implementar Insights e Reporting sintéticos consumindo a porta de consultas PERSIST-02, com geração/fronteira consistente e dez visões da baseline imutável TFI-UX-BASELINE-001 (#10), dados derivados reconciliados, filtros sustentados, lacunas explícitas e execução offline. Matriz de rastreabilidade em M7A. [Mandato C1](../engineering/TFI-PILOT-001-C1.md). Não ampliar escopo para coleta real, IA operacional, M8/M9 ou paralelismo.

IDs novos de fundação, com prefixo TFI-RF ou TFI-RNF. Caso haja IDs históricos recuperados, manter mapeamento e não renumerar silenciosamente. Estado de todos: especificado; implementação/teste/homologação pendentes, salvo fundação documental. TST-* referencia o [plano de testes](../engineering/TEST-PLAN.md), não evidências executadas.

| ID | Requisito funcional | Componente | Decisão / teste |
|---|---|---|---|
| TFI-RF-001 | Descobrir capacidades e estado sem acessar conteúdo não autorizado | Environment, ENG-01 | ADR-067 / TST-02 |
| TFI-RF-002 | Fonte sintética reproduzível, com duplicatas, lacunas e falhas | ENG-01 | ADR-067 / TST-03 |
| TFI-RF-003 | Normalizar eventos e manter campos desconhecidos; deduplicar e reconciliar revisões | ENG-02/03 | ADR-066 / TST-03 |
| TFI-RF-004 | Resolver configuração, contexto, regras e vigência com precedência de política | ENG-04 | ADR-070 / TST-04 |
| TFI-RF-005 | Extrair evidências e classificar relevância, urgência, natureza, demanda e envolvimento | ENG-05/06 | ADR-069 / TST-05 |
| TFI-RF-006 | Alertar e agrupar episódios sem excesso de interrupções | ENG-07 | ADR-066 / TST-05 |
| TFI-RF-007 | Calcular contribuições e consolidar por origem, período, unidade, versão e qualidade | ENG-08/09 | ADR-071 / TST-06 |
| TFI-RF-008 | Apresentar indicadores, histórico, relatórios diários e atualização local, sem texto original | ENG-10/13 | ADR-071 / TST-07 |
| TFI-RF-009 | IA opcional, controlada, validada e com fallback | ENG-11/12 | ADR-069 / TST-08 |
| TFI-RF-015 | Futuro: IA multiprovedor, perfis e prompts ajustáveis; en-US nos prompts e pt-BR na apresentação por padrão, idiomas independentes e editáveis | ENG-04/11/12/13 | ADR-069 / TST-08; issue #1 |
| TFI-RF-016 | Dicionários, variantes, aliases pessoais/coletivos e assuntos de interesse editáveis, com regras condicionais, exclusões, limites, versionamento e proteção de dados; sem anular demanda por saudação | ENG-04/05/06/07 | ADR-070 / TST-04/05/06/11; issue #2 |
| TFI-RF-018 | Dashboards e relatórios locais interativos, com filtros coordenados, detalhamento agregado, visões executiva/analítica/operacional/governança, metodologia e qualidade visual premium; sem conteúdo original ou rede externa | ENG-08/09/10/13 | ADR-084 / TST-07; issue #5 |
| TFI-RF-017 | Entrada de operação simples em um comando, arquivos de parâmetros editáveis em raiz própria, localização explícita e atalhos locais para pastas de configuração/relatórios; separar operação de engenharia | Orchestration/ENG-13/Fase 5 | Issue #3; aceite futuro |
| TFI-RF-010 | Receber feedback estruturado, sem autoalterar regras críticas | ENG-04/12 | ADR-070 / TST-04 |
| TFI-RF-011 | Persistir derivados autorizados, retomar com integridade e expurgar base própria | Persistence/Lifecycle | ADR-068 / TST-09 |
| TFI-RF-012 | Segregar Teams/Outlook, real/sintético e fontes incompatíveis | ENG-02/09/13 | ADR-067/071 / TST-06 |
| TFI-RF-013 | Futuro: disponibilizar indicadores autorizados via camada central, sem acesso às estações | Manager/Policy | ADR-073 / TST-12 |
| TFI-RF-014 | Fonte real Teams somente após viabilidade, autorização e prova de integridade | ENG-01 | ADR-067/068 / TST-10 |

| ID | Requisito não funcional | Decisão / teste |
|---|---|---|
| TFI-RNF-001 | Nunca alterar arquivos ou estado de Teams/Outlook, inclusive efeitos indiretos | ADR-068 / TST-10 |
| TFI-RNF-002 | Nenhum conteúdo original persistido/exibido; sem envio não autorizado, segredos ou dados reais no Git | ADR-068 / TST-09/10 |
| TFI-RNF-003 | Núcleo funciona sem IA, rede externa, tenant, administração ou Outlook | ADR-067/069 / TST-08 |
| TFI-RNF-004 | Baseline Windows PowerShell 5.1; PS7 complementar, UTF-8 e pt-BR sem mojibake | ADR-072 / TST-01/11 |
| TFI-RNF-005 | Módulos isolados, dependências acíclicas, efeitos de importação nulos | ADR-066 / TST-02 |
| TFI-RNF-006 | Orçamento de hardware medido; sem sacrificar integridade | ADR-066 / TST-11 |
| TFI-RNF-007 | Diferenciar ausência, desconhecido, inconclusivo, parcial, expurgado e não aplicável de zero | ADR-071 / TST-06/07 |
| TFI-RNF-008 | Rastreabilidade, versionamento, escopo e homologação por evidência | ADR-065/074 / TST-01 |
| TFI-RNF-009 | Operação independente por usuário; gestão futura com RBAC e finalidade | ADR-073 / TST-12 |
| TFI-RNF-010 | Minimizar dependências externas e instalação: SQLite WindowsNative preferencial por padrão, Embedded opcional explicitamente autorizado, sem ferramentas de engenharia no usuário final, downloads em operação, elevação ou contorno de políticas; porta comum e falhas explícitas sem perda de cursor | ADR-089 / TST-09/11; issues #13 e #14 (prova sintética homologada, candidato operacional local para revisão) |

Não inferir produtividade de volume, saudações ou exposição. Metas preliminares: cobertura controlada ≥95%; precisão de alertas ≥85%; detecção crítica ≥95%; redução potencial de triagem ≥40%; reconciliação 100%; zero duplicidade nos testes. São hipóteses, não resultados; segurança e integridade são critérios eliminatórios.

## Complementos de produto registrados em 02/12/2026

- TFI-RF-018: desktop first, filtros por intervalos/presets, acabamento corporativo premium com cores neutras e pastéis, UX/UI/UC e gestão de produto orientados a decisões. [Diretrizes](../architecture/REPORTING.md) · [Issue #5](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/5).
- Proposta futura transversal: inteligência de agendas, reunião/ocorrência/revisão, correlação contextual agenda–mensagens com confiabilidade individual por relação, evidência/método, abstenção, calibração independente e IA opcional. [Issue #6](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/6). Não modificar contrato v1 nem antecipar Outlook/agenda real.
- Proposta futura: adaptador de alerta sonoro local configurável, deduplicação, foco/silêncio, fallback, distinção de decisão versus efeito, sem interferência nos clientes. [Issue #7](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/7). Requer autorização específica e testes de ambiente.

Complementos não alteram o mandato da entrega B; C e extensões reais permanecem não autorizadas.

## Complementos — temporalidade, grupos e dependência de IA

Diretriz temporal solicitada pelo responsável: cada adaptador identifica semântica do timestamp, formato, cultura, precisão, fuso/offset e origem (aplicativo versus SO) por capacidade verificável; nunca interpretar data ambígua pela cultura do processo ou assumir fuso do SO para timestamp do aplicativo sem evidência. Preferir timestamp estruturado com offset/UTC; preservar desconhecido se não resolvível; distinguir ocorrência, observação, processamento e horário de reunião, sem imputação silenciosa. Normalização interna ISO 8601 UTC; regra civil por fuso configurado, padrão Windows `E. South America Standard Time` / IANA `America/Sao_Paulo`; sem offset fixo. Testar locale divergente, data ambígua, precisão, virada de dia, horário de verão histórico e horário desconhecido. HTML exibe `dd/MM/yyyy HH:mm:ss` (24h), horário de São Paulo explicitado; exemplo 02/12/2026 14:35:08. Ordenar/filtrar por timestamp UTC, não string de apresentação; intervalos de datas civis convertidos em janelas semiabertas. Não alterar contratos v1 ou coletar aplicativos reais nesta etapa.

Inteligência de grupos e canais ativos/acompanhados: separar atividade, preferência humana, atenção sustentada e recomendação contextual (issue #8). Para cada funcionalidade explicitar dependência de IA, motor consumidor, tarefa, prompt/versão, fallback e avaliação. [Catálogo candidato](../architecture/AI-TASKS-AND-PROMPTS.md), TFI-RF-009/015. IA opcional; regras e cálculos não delegados a modelo. Nenhuma extensão operacional autorizada por este registro.
