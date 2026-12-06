'use strict';
// Metadados reutilizados na edição e na pré-validação das coleções; Inspect continua autoridade.
const TfiOperationalStructuredCatalog={
  "specs": [
    {
      "id": "outlook-identity",
      "title": "Identidade física — Outlook",
      "panel": "channels",
      "path": [
        "Configuration",
        "Outlook"
      ],
      "mode": "object",
      "reference": "src/MultisourceSynthetic.ps1; src/MultichannelSynthetic.ps1; src/PersistentSynthetic.ps1",
      "fields": [
        {
          "key": "InstanceId",
          "label": "Identificador da instância",
          "type": "text",
          "short": "Chave da fonte física no laboratório.",
          "detail": "1–64 caracteres, primeiro alfanumérico; letras, números, hífen e sublinhado. Deve ser distinta da outra fonte e das chaves de agenda.",
          "pattern": "^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$",
          "length": 64
        }
      ]
    },
    {
      "id": "teams-identity",
      "title": "Identidade física — Teams",
      "panel": "channels",
      "path": [
        "Configuration",
        "Teams"
      ],
      "mode": "object",
      "reference": "src/MultisourceSynthetic.ps1; src/MultichannelSynthetic.ps1; src/PersistentSynthetic.ps1",
      "fields": [
        {
          "key": "InstanceId",
          "label": "Identificador da instância",
          "type": "text",
          "short": "Chave da fonte física no laboratório.",
          "detail": "1–64 caracteres, primeiro alfanumérico; letras, números, hífen e sublinhado. Deve ser distinta da outra fonte e das chaves de agenda.",
          "pattern": "^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$",
          "length": 64
        }
      ]
    },
    {
      "id": "teams-corpus",
      "title": "Corpus sintético de mensagens Teams",
      "panel": "monitor",
      "path": [
        "Configuration",
        "Teams"
      ],
      "mode": "object",
      "reference": "src/MultisourceSynthetic.ps1; src/MultichannelSynthetic.ps1; src/PersistentSynthetic.ps1; synthetic-data/scenarios/catalog.v1.json",
      "fields": [
        {
          "key": "Seed",
          "label": "Semente do corpus",
          "type": "int",
          "short": "Controla a geração determinística do corpus fictício.",
          "detail": "Alterar a semente ou a ordem de cenários altera a identidade do corpus e exige novo laboratório.",
          "min": 0,
          "max": 2147483647,
          "unit": "inteiro"
        },
        {
          "key": "ScenarioIds",
          "label": "Sequência de cenários sintéticos",
          "type": "lines",
          "short": "Lista ordenada de cenários do catálogo fechado.",
          "detail": "Informe 1–25 IDs, um por linha, na ordem desejada; repetições mantêm a semântica do corpus. Não descreve mensagens reais.\nSIM-001 — Mensagem recebida diretamente\nSIM-002 — Mensagem enviada\nSIM-003 — Mensagem em grupo\nSIM-004 — Mensagem em canal\nSIM-005 — Menção formal\nSIM-006 — Referência textual\nSIM-007 — Saudação exclusiva\nSIM-008 — Despedida exclusiva\nSIM-009 — Agradecimento exclusivo\nSIM-010 — Saudação com demanda\nSIM-011 — Solicitação operacional\nSIM-012 — Solicitação urgente\nSIM-013 — Comunicação social\nSIM-014 — Discussão técnica\nSIM-015 — Comunicação estratégica\nSIM-016 — Edição\nSIM-017 — Exclusão\nSIM-018 — Duplicata\nSIM-019 — Fora de ordem\nSIM-020 — Horário desconhecido\nSIM-021 — Conteúdo indisponível\nSIM-022 — Indisponibilidade\nSIM-023 — Retomada\nSIM-024 — Rajada\nSIM-025 — Unicode",
          "min": 1,
          "max": 25,
          "length": 7,
          "pattern": "^SIM-[0-9]{3}$"
        }
      ]
    },
    {
      "id": "teams-profile",
      "title": "Perfil de classificação do Teams",
      "panel": "classification",
      "path": [
        "Configuration",
        "Teams"
      ],
      "mode": "object",
      "reference": "src/MultisourceSynthetic.ps1; src/MultichannelSynthetic.ps1; src/PersistentSynthetic.ps1",
      "fields": [
        {
          "key": "ProductProfile",
          "label": "Perfil de produto",
          "type": "choice",
          "short": "Seleciona dicionário de produto versionado já existente.",
          "detail": "Não altera decisões históricas; o pacote alterado exige novo laboratório. O conteúdo do dicionário pertence ao motor, não ao bundle.",
          "choices": [
            "product-01",
            "sem02-product-1.0",
            "sem03-product-1.0",
            "sem03h1-product-1.0",
            "sem03h2-product-1.0",
            "sem03h3-product-1.0"
          ]
        }
      ]
    },
    {
      "id": "outlook-profile",
      "title": "Perfil semântico do Outlook",
      "panel": "classification",
      "path": [
        "Configuration",
        "Outlook",
        "SemanticProfile"
      ],
      "mode": "nullable",
      "fields": [
        {
          "key": "Aliases",
          "label": "Identidades sintéticas do usuário",
          "type": "lines",
          "short": "Reconhece remetente, destinatário ou cópia do usuário.",
          "detail": "Uma identidade .invalid por linha (1–32; até 100 caracteres). Não inserir endereços reais. O perfil é candidato literal.",
          "min": 1,
          "max": 32,
          "length": 100,
          "pattern": "^[a-z0-9][a-z0-9._+-]{0,63}@[a-z0-9][a-z0-9.-]{0,63}\\.invalid$",
          "unique": true
        },
        {
          "key": "InternalDomains",
          "label": "Domínios internos sintéticos",
          "type": "lines",
          "short": "Separa origem interna e externa na classificação.",
          "detail": "Um domínio .invalid por linha; não corresponde à organização real.",
          "min": 1,
          "max": 32,
          "length": 100,
          "pattern": "^[a-z0-9][a-z0-9.-]{0,63}\\.invalid$",
          "unique": true
        },
        {
          "key": "DemandPhrases",
          "label": "Expressões literais de demanda",
          "type": "lines",
          "short": "Evidencia pedidos explícitos.",
          "detail": "Uma frase por linha. Não são expressões regulares; ambiguidades, negações e destinatários ainda podem causar abstenção.",
          "min": 1,
          "max": 32,
          "length": 100,
          "unique": true
        },
        {
          "key": "UrgencyPhrases",
          "label": "Expressões literais de urgência",
          "type": "lines",
          "short": "Auxilia a distinção P1/P2 quando uma demanda é sustentada.",
          "detail": "Uma frase por linha; urgência isolada não garante alerta. Evite termos excessivamente amplos.",
          "min": 1,
          "max": 32,
          "length": 100,
          "unique": true
        }
      ],
      "reference": "src/OutlookSemanticCandidate.ps1",
      "fixed": {
        "Schema": "TFI.Outlook.SemanticProfile/2.0-candidate",
        "Version": "outlook-rules-2.0-candidate"
      },
      "nullableHelp": "Remover explicitamente o perfil retorna ao método anterior previsto pelo motor; reativar carrega o modelo sintético."
    },
    {
      "id": "calendar-rules",
      "title": "Regras de finalidade da agenda",
      "panel": "classification",
      "path": [
        "Configuration",
        "Calendar",
        "Classification",
        "Rules"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Category",
          "label": "Categoria",
          "type": "choice",
          "short": "Finalidade atribuída quando há evidência literal única.",
          "detail": "Cada categoria aparece no máximo uma vez. Múltiplas categorias compatíveis ou ausência de evidência geram Inconclusive.",
          "choices": [
            [
              "Operational",
              "Operacional"
            ],
            [
              "Strategic",
              "Estratégica"
            ],
            [
              "Project",
              "Projeto"
            ],
            [
              "Governance",
              "Governança"
            ],
            [
              "Leadership",
              "Liderança"
            ],
            [
              "Customer",
              "Cliente/fornecedor"
            ],
            [
              "Training",
              "Treinamento"
            ],
            [
              "Routine",
              "Rotina"
            ],
            [
              "Individual",
              "Individual"
            ],
            [
              "Focus",
              "Foco"
            ],
            [
              "Personal",
              "Pessoal"
            ]
          ]
        },
        {
          "key": "Phrases",
          "label": "Expressões literais",
          "type": "lines",
          "short": "Termos de finalidade para a categoria.",
          "detail": "1–20 frases, até 80 caracteres por linha. Não são expressões regulares; evite sobreposição semântica.",
          "min": 1,
          "max": 20,
          "length": 80
        }
      ],
      "reference": "src/CalendarSynthetic.ps1",
      "min": 1,
      "max": 11,
      "unique": "Category"
    },
    {
      "id": "group-rules",
      "title": "Preferências de grupo por vigência",
      "panel": "groups",
      "path": [
        "Preferences",
        "Groups"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Group",
          "label": "Identidade sintética do grupo",
          "type": "text",
          "short": "Identifica a chave do grupo no acompanhamento.",
          "detail": "Até 128 caracteres alfanuméricos, ponto, sublinhado, dois-pontos ou hífen; não é nome de grupo observado.",
          "pattern": "^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$",
          "length": 128
        },
        {
          "key": "Preference",
          "label": "Preferência",
          "type": "choice",
          "short": "Declara a preferência pessoal no intervalo.",
          "detail": "Não altera a classificação, a captura ou a associação real a um grupo; a simulação pode suprimir sinais do grupo.",
          "choices": [
            [
              "Follow",
              "Acompanhar"
            ],
            [
              "DoNotFollow",
              "Não acompanhar"
            ]
          ]
        },
        {
          "key": "FromUtc",
          "label": "Vigência a partir de (São Paulo)",
          "type": "utc",
          "short": "Início inclusivo da preferência.",
          "detail": "Obrigatório; dd/MM/yyyy HH:mm:ss, convertido em UTC. Não sobrepor vigências da mesma chave."
        },
        {
          "key": "UntilUtc",
          "label": "Vigência até (São Paulo)",
          "type": "utc",
          "short": "Fim exclusivo da preferência.",
          "detail": "Vazio = vigência aberta; se preenchido, deve ser posterior ao início. Não sobrepor vigências.",
          "nullable": true
        }
      ],
      "reference": "src/OperationalPreferences.ps1; src/FollowupSynthetic.ps1",
      "min": 0,
      "max": 256,
      "requiresPreferences": true,
      "seed": {
        "Group": "grupo-sintetico",
        "Preference": "Follow",
        "FromUtc": "2026-12-07T12:00:00Z",
        "UntilUtc": null
      }
    },
    {
      "id": "workdays",
      "title": "Dias úteis da jornada",
      "panel": "agenda",
      "path": [
        "Configuration",
        "Calendar"
      ],
      "mode": "object",
      "fields": [
        {
          "key": "Workdays",
          "label": "Dias úteis",
          "type": "multi",
          "short": "Define os dias com jornada teórica.",
          "detail": "Selecione os dias civis em São Paulo. Vazio = nenhuma jornada declarada. Não comprova disponibilidade real.",
          "choices": [
            [
              "0",
              "Domingo"
            ],
            [
              "1",
              "Segunda-feira"
            ],
            [
              "2",
              "Terça-feira"
            ],
            [
              "3",
              "Quarta-feira"
            ],
            [
              "4",
              "Quinta-feira"
            ],
            [
              "5",
              "Sexta-feira"
            ],
            [
              "6",
              "Sábado"
            ]
          ],
          "numeric": true,
          "min": 0,
          "max": 7
        }
      ],
      "reference": "src/CalendarSynthetic.ps1"
    },
    {
      "id": "workintervals",
      "title": "Intervalos de jornada",
      "panel": "agenda",
      "path": [
        "Configuration",
        "Calendar",
        "WorkIntervals"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Start",
          "label": "Início do intervalo",
          "type": "time",
          "short": "Início inclusivo do período de trabalho.",
          "detail": "HH:mm em São Paulo. Os intervalos devem estar em ordem, sem sobreposição."
        },
        {
          "key": "End",
          "label": "Fim do intervalo",
          "type": "time",
          "short": "Fim exclusivo do período de trabalho.",
          "detail": "HH:mm; posterior ao início. Até quatro intervalos no dia; não atravessar meia-noite neste contrato."
        }
      ],
      "reference": "src/CalendarSynthetic.ps1",
      "min": 0,
      "max": 4,
      "seed": {
        "Start": "09:00",
        "End": "12:00"
      }
    },
    {
      "id": "holidays",
      "title": "Feriados declarados",
      "panel": "agenda",
      "path": [
        "Configuration",
        "Calendar"
      ],
      "mode": "object",
      "fields": [
        {
          "key": "Holidays",
          "label": "Datas sem jornada",
          "type": "dates",
          "short": "Exclui a jornada teórica nos dias selecionados.",
          "detail": "Até 31 datas distintas dd/MM/yyyy (2000–2100), uma por linha. Não consulta calendário externo.",
          "min": 0,
          "max": 31
        }
      ],
      "reference": "src/CalendarSynthetic.ps1"
    },
    {
      "id": "source-health",
      "title": "Falhas simuladas de fontes",
      "panel": "channels",
      "path": [
        "Configuration"
      ],
      "mode": "object",
      "fields": [
        {
          "key": "OutlookUnavailable",
          "label": "Outlook indisponível na simulação",
          "type": "bool",
          "short": "Simula indisponibilidade, sem sondagem de aplicativo.",
          "detail": "Só produz efeito quando a fonte estiver habilitada; não é estado observado."
        }
      ],
      "reference": "src/MultichannelSynthetic.ps1"
    },
    {
      "id": "calendar-health",
      "title": "Disponibilidade simulada das fontes de agenda",
      "panel": "channels",
      "path": [
        "Configuration",
        "Calendar",
        "Sources"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Id",
          "label": "Identidade física",
          "type": "fixed",
          "short": "Chave fechada de fonte física.",
          "detail": "A fonte compartilhada pode alimentar duas superfícies; a independente somente Teams Agenda."
        },
        {
          "key": "Unavailable",
          "label": "Indisponibilidade simulada",
          "type": "bool",
          "short": "Induz cenário de fonte indisponível.",
          "detail": "Não altera a seleção da fonte nem prova disponibilidade real; somente no laboratório sintético."
        }
      ],
      "reference": "src/CalendarSynthetic.ps1",
      "min": 2,
      "max": 2,
      "locked": true
    },
    {
      "id": "sim-delay",
      "title": "Atrasos sintéticos de aquisição",
      "panel": "performance",
      "path": [
        "Configuration"
      ],
      "mode": "object",
      "fields": [
        {
          "key": "TeamsDelayMilliseconds",
          "label": "Atraso Teams",
          "type": "int",
          "short": "Simula atraso de aquisição.",
          "detail": "Pode provocar timeout ou aumentar latência do laboratório. Não é medição do Teams real.",
          "min": 0,
          "max": 10000,
          "unit": "ms"
        },
        {
          "key": "OutlookDelayMilliseconds",
          "label": "Atraso Outlook",
          "type": "int",
          "short": "Simula atraso de aquisição.",
          "detail": "Interage com timeout do supervisor; não representa latência real.",
          "min": 0,
          "max": 10000,
          "unit": "ms"
        }
      ],
      "reference": "src/MultichannelSynthetic.ps1"
    },
    {
      "id": "ai-locales",
      "title": "Idiomas da IA",
      "panel": "ai",
      "path": [
        "Configuration",
        "Ai"
      ],
      "mode": "object",
      "fields": [
        {
          "key": "PromptLocale",
          "label": "Idioma do prompt",
          "type": "text",
          "short": "Seleciona o idioma de resolução do catálogo.",
          "detail": "Formato aa-AA; as quatro rotas devem encontrar prompt compatível no idioma escolhido.",
          "pattern": "^[a-z]{2}-[A-Z]{2}$",
          "length": 5
        },
        {
          "key": "PresentationLocale",
          "label": "Idioma declarado da apresentação",
          "type": "choice",
          "short": "Idioma declarado para a evidência simulada.",
          "detail": "Não muda a interface do configurador (pt-BR) nem traduz automaticamente o conteúdo dos prompts.",
          "choices": [
            "pt-BR",
            "en-US"
          ]
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md"
    },
    {
      "id": "providers",
      "title": "Provedores simulados",
      "panel": "ai",
      "path": [
        "Configuration",
        "Ai",
        "Providers"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Id",
          "label": "Identificador do provedor",
          "type": "id",
          "short": "Chave de referência dos modelos.",
          "detail": "Identidade sintética única; renomear exige ajustar referências explicitamente."
        },
        {
          "key": "Adapter",
          "label": "Adaptador local",
          "type": "choice",
          "short": "Seleciona o adaptador simulado existente.",
          "detail": "Não conecta serviços externos. O comportamento depende do adaptador local, não de uma API real.",
          "choices": [
            "Literal",
            "Conservative"
          ]
        },
        {
          "key": "DefaultProfile",
          "label": "Perfil padrão do provedor",
          "type": "choice",
          "short": "Perfil para resolução quando a política permitir.",
          "detail": "Deve apontar para perfil de modelo do próprio provedor. Só é fallback de seleção quando há um único provedor e nenhuma seleção explícita ou preferida.",
          "choices": "profiles"
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md",
      "min": 1,
      "max": 32,
      "unique": "Id",
      "seed": {
        "Id": "novo-provedor",
        "Adapter": "Literal",
        "DefaultProfile": ""
      }
    },
    {
      "id": "models",
      "title": "Modelos e capacidades",
      "panel": "ai",
      "path": [
        "Configuration",
        "Ai",
        "Models"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Id",
          "label": "Identificador do modelo",
          "type": "id",
          "short": "Chave sintética de modelo.",
          "detail": "Único; alterações de identidade exigem atualizar perfis."
        },
        {
          "key": "Provider",
          "label": "Provedor",
          "type": "choice",
          "short": "Associa o modelo ao adaptador local.",
          "detail": "Provedor deve existir no catálogo e manter seu perfil padrão coerente.",
          "choices": "providers"
        },
        {
          "key": "Version",
          "label": "Versão do modelo",
          "type": "version",
          "short": "Identifica a revisão do modelo simulado.",
          "detail": "Formato número.número, até quatro dígitos por parte. Não representa versão comercial real."
        },
        {
          "key": "Efforts",
          "label": "Esforços declarados",
          "type": "multi",
          "short": "Lista níveis suportados pelo modelo.",
          "detail": "Somente capacidades declaradas podem ser escolhidas nos perfis; níveis não são equivalentes entre modelos, nem garantem qualidade.",
          "choices": [
            "Standard",
            "Deep",
            "Minimal",
            "Balanced"
          ],
          "min": 1,
          "max": 4
        },
        {
          "key": "Temperature",
          "label": "Suporta temperatura",
          "type": "bool",
          "short": "Declara capacidade de receber temperatura.",
          "detail": "Se falso, perfis desse modelo devem usar temperatura nula. O adaptador é sintético."
        },
        {
          "key": "MaxInput",
          "label": "Entrada máxima",
          "type": "int",
          "short": "Capacidade máxima declarada de entrada.",
          "detail": "Limites do perfil não podem exceder a capacidade; unidade não é token comercial.",
          "min": 1,
          "max": 10000,
          "unit": "unidades simuladas"
        },
        {
          "key": "MaxOutput",
          "label": "Saída máxima",
          "type": "int",
          "short": "Capacidade máxima declarada de saída.",
          "detail": "Limita a configuração de saída de cada perfil; não é custo real.",
          "min": 1,
          "max": 10000,
          "unit": "unidades simuladas"
        },
        {
          "key": "InputRate",
          "label": "Tarifa de entrada simulada",
          "type": "int",
          "short": "Multiplicador da reserva de orçamento.",
          "detail": "A reserva usa entrada × tarifa + saída limite × tarifa. Valor maior consome orçamento simulado mais rapidamente.",
          "min": 1,
          "max": 10000,
          "unit": "unidades de orçamento/unidade de entrada"
        },
        {
          "key": "OutputRate",
          "label": "Tarifa de saída simulada",
          "type": "int",
          "short": "Multiplicador de saída na reserva.",
          "detail": "A reserva considera o limite de saída do perfil; não equivale a preço em dinheiro.",
          "min": 1,
          "max": 10000,
          "unit": "unidades de orçamento/unidade de saída"
        },
        {
          "key": "LatencyMs",
          "label": "Latência simulada",
          "type": "int",
          "short": "Latência declarada do adaptador.",
          "detail": "Pode exceder timeout do perfil e provocar abstenção; não é benchmark.",
          "min": 1,
          "max": 10000,
          "unit": "ms"
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md",
      "min": 1,
      "max": 32,
      "unique": "Id",
      "seed": {
        "Id": "novo-modelo",
        "Provider": "sim-alpha",
        "Version": "1.0",
        "Efforts": [
          "Standard",
          "Deep"
        ],
        "Temperature": true,
        "MaxInput": 256,
        "MaxOutput": 128,
        "InputRate": 2,
        "OutputRate": 5,
        "LatencyMs": 18
      }
    },
    {
      "id": "profiles",
      "title": "Perfis de execução de IA",
      "panel": "ai",
      "path": [
        "Configuration",
        "Ai",
        "Profiles"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Id",
          "label": "Identificador do perfil",
          "type": "id",
          "short": "Chave utilizada no roteamento.",
          "detail": "Perfis podem representar estratégias diferentes do mesmo modelo; referências não são reescritas automaticamente."
        },
        {
          "key": "Model",
          "label": "Modelo",
          "type": "choice",
          "short": "Seleciona capacidade e provedor do perfil.",
          "detail": "Esforço, temperatura e limites devem respeitar o modelo selecionado.",
          "choices": "models"
        },
        {
          "key": "Deployment",
          "label": "Implantação sintética",
          "type": "id",
          "short": "Identificador de implantação no snapshot.",
          "detail": "Apenas rótulo sintético, sem endpoint ou credencial."
        },
        {
          "key": "Effort",
          "label": "Esforço solicitado",
          "type": "choice",
          "short": "Seleciona esforço suportado pelo modelo.",
          "detail": "A lista depende do modelo. Maior esforço não garante qualidade ou custo real; não selecionar valor incompatível.",
          "choices": "efforts"
        },
        {
          "key": "Temperature",
          "label": "Temperatura opcional",
          "type": "decimal",
          "short": "Parâmetro declarado somente quando suportado.",
          "detail": "Vazio = nulo. 0–2; modelo sem suporte exige nulo. Não implica efeito de modelo comercial.",
          "min": 0,
          "max": 2,
          "nullable": true
        },
        {
          "key": "TimeoutMs",
          "label": "Tempo limite do perfil",
          "type": "int",
          "short": "Limite de operação simulada de IA.",
          "detail": "Se menor que a latência declarada do modelo, pode provocar abstenção.",
          "min": 1,
          "max": 60000,
          "unit": "ms"
        },
        {
          "key": "InputLimit",
          "label": "Limite de entrada",
          "type": "int",
          "short": "Limita entrada admitida para o perfil.",
          "detail": "Não pode exceder MaxInput do modelo. Excesso leva à recusa por limite.",
          "min": 1,
          "max": 10000,
          "unit": "unidades simuladas"
        },
        {
          "key": "OutputLimit",
          "label": "Limite de saída",
          "type": "int",
          "short": "Limita saída e reserva máxima calculada.",
          "detail": "Não pode exceder MaxOutput. Aumentar pode elevar reserva de orçamento.",
          "min": 1,
          "max": 10000,
          "unit": "unidades simuladas"
        },
        {
          "key": "CredentialRef",
          "label": "Disponibilidade de credencial simulada",
          "type": "choice",
          "short": "Seleciona exclusivamente cenário sintético de credencial.",
          "detail": "Nenhuma credencial real é aceita ou resolvida.",
          "choices": [
            [
              "sim:present",
              "Presente (simulada)"
            ],
            [
              "sim:missing",
              "Ausente (simulada)"
            ],
            [
              "sim:invalid",
              "Inválida (simulada)"
            ]
          ]
        },
        {
          "key": "Scenario",
          "label": "Cenário do adaptador",
          "type": "choice",
          "short": "Controla cenário simulado de sucesso, falha ou abstenção.",
          "detail": "Não altera a decisão determinística. Indisponibilidade pode afetar os limites de falhas e cooldown.",
          "choices": [
            "Normal",
            "Unavailable",
            "Timeout",
            "InvalidResponse",
            "Cancelled",
            "Abstain"
          ]
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md",
      "min": 1,
      "max": 32,
      "unique": "Id",
      "seed": {
        "Id": "novo-perfil",
        "Model": "alpha-small",
        "Deployment": "lab-alpha",
        "Effort": "Standard",
        "Temperature": 0,
        "TimeoutMs": 100,
        "InputLimit": 128,
        "OutputLimit": 64,
        "CredentialRef": "sim:present",
        "Scenario": "Normal"
      }
    },
    {
      "id": "prompts",
      "title": "Catálogo versionado de prompts",
      "panel": "ai",
      "path": [
        "PromptCatalog",
        "Prompts"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Id",
          "label": "Identificador canônico",
          "type": "fixed",
          "short": "Identidade fechada da tarefa.",
          "detail": "Vinculado ao contrato de saída da tarefa; não é texto executável."
        },
        {
          "key": "Task",
          "label": "Tarefa do catálogo",
          "type": "fixed",
          "short": "Finalidade versionada do prompt.",
          "detail": "Somente MessageSemantics e CalendarSemantics possuem rota executável nesta onda. Outras tarefas são catálogo prospectivo."
        },
        {
          "key": "Version",
          "label": "Versão do prompt",
          "type": "version",
          "short": "Seleciona revisão exata do template.",
          "detail": "Formato número.número; combinação tarefa, versão e idioma deve ser única."
        },
        {
          "key": "Channels",
          "label": "Canais autorizados no catálogo",
          "type": "multi",
          "short": "Define canais compatíveis com a tarefa.",
          "detail": "Ao menos um canal permitido pela tarefa. Alterar exige revalidar as rotas.",
          "choices": "taskChannels",
          "min": 1,
          "max": 4
        },
        {
          "key": "Locale",
          "label": "Idioma do prompt",
          "type": "text",
          "short": "Idioma de resolução do template.",
          "detail": "Formato aa-AA. A versão escolhida na rota deve existir no idioma configurado.",
          "pattern": "^[a-z]{2}-[A-Z]{2}$",
          "length": 5
        },
        {
          "key": "Instructions",
          "label": "Instruções do prompt sintético",
          "type": "long",
          "short": "Texto versionado do catálogo, não conteúdo de mensagens.",
          "detail": "1–4096 caracteres; sem segredos, dados reais ou comandos externos. O adaptador local não é um LLM real; mudança de texto não prova efeito semântico.",
          "min": 1,
          "length": 4096
        },
        {
          "key": "Output",
          "label": "Contrato de saída",
          "type": "fixed",
          "short": "Tipo de evidência permitido pela tarefa.",
          "detail": "Fechado pelo motor; o editor não cria novos contratos."
        },
        {
          "key": "PreferredProfile",
          "label": "Perfil preferido do prompt",
          "type": "choice",
          "short": "Perfil utilizado quando não há seleção da rota.",
          "detail": "Opcional. Se ausente e nenhum perfil na rota, apenas provedor único com padrão permite resolução.",
          "choices": "profiles",
          "nullable": true
        },
        {
          "key": "EvidenceMode",
          "label": "Modo de evidência",
          "type": "choice",
          "short": "Política de corroboração ou restrição à ambiguidade.",
          "detail": "Não substitui classificação determinística; resultados do adaptador podem ser recusados ou abster-se.",
          "choices": [
            "Corroborate",
            "AmbiguityOnly"
          ]
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md",
      "min": 6,
      "max": 64,
      "cloneOnly": true
    },
    {
      "id": "routes",
      "title": "Edição das quatro rotas lógicas",
      "panel": "ai",
      "path": [
        "Configuration",
        "Ai",
        "Routing"
      ],
      "mode": "array",
      "fields": [
        {
          "key": "Channel",
          "label": "Canal lógico",
          "type": "fixed",
          "short": "Uma rota por canal lógico.",
          "detail": "A agenda compartilhada continua uma fonte física; esta matriz não altera deduplicação."
        },
        {
          "key": "Task",
          "label": "Tarefa executável",
          "type": "fixed",
          "short": "Tarefa fechada por tipo de canal.",
          "detail": "Mensagens usam MessageSemantics; agenda usa CalendarSemantics. As tarefas prospectivas não podem ser ativadas por esta rota."
        },
        {
          "key": "PromptVersion",
          "label": "Versão de prompt",
          "type": "choice",
          "short": "Versão compatível com canal, tarefa e idioma.",
          "detail": "Selecione versão existente; catálogo e idioma devem corresponder.",
          "choices": "promptVersions"
        },
        {
          "key": "Profile",
          "label": "Perfil declarado",
          "type": "choice",
          "short": "Escolha de perfil para a rota.",
          "detail": "Opcional; tem precedência sobre perfil preferido do prompt.",
          "choices": "profiles",
          "nullable": true
        },
        {
          "key": "ExplicitProfile",
          "label": "Sobrescrita explícita",
          "type": "choice",
          "short": "Perfil de maior precedência na resolução.",
          "detail": "Opcional; prevalece sobre Profile e preferências. Não é fallback de provedor externo.",
          "choices": "profiles",
          "nullable": true
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md",
      "min": 4,
      "max": 4,
      "locked": true,
      "unique": "Channel"
    },
    {
      "id": "ai-limits",
      "title": "Orçamento, cotas e proteção de IA",
      "panel": "ai",
      "path": [
        "Configuration",
        "Ai",
        "Limits"
      ],
      "mode": "object",
      "fields": [
        {
          "key": "PerCall",
          "label": "Orçamento por chamada",
          "type": "int",
          "short": "Restringe reserva de uma chamada.",
          "detail": "Recusa antes do adaptador se a estimativa exceder o teto.",
          "min": 1,
          "max": 100000000,
          "unit": "unidades de orçamento simuladas"
        },
        {
          "key": "PerRun",
          "label": "Orçamento por laboratório",
          "type": "int",
          "short": "Restringe reserva e cobrança acumuladas no ciclo de execução.",
          "detail": "Retomadas do laboratório preservam o identificador contábil e o saldo.",
          "min": 1,
          "max": 100000000,
          "unit": "unidades de orçamento simuladas"
        },
        {
          "key": "PerTask",
          "label": "Orçamento por tarefa",
          "type": "int",
          "short": "Restringe soma acumulada da tarefa.",
          "detail": "Tarefas diferentes não compartilham este recorte, mas também obedecem aos demais tetos.",
          "min": 1,
          "max": 100000000,
          "unit": "unidades de orçamento simuladas"
        },
        {
          "key": "PerChannel",
          "label": "Orçamento por canal",
          "type": "int",
          "short": "Restringe soma acumulada no canal lógico.",
          "detail": "As quatro rotas têm recortes próprios; não altera deduplicação de eventos.",
          "min": 1,
          "max": 100000000,
          "unit": "unidades de orçamento simuladas"
        },
        {
          "key": "Daily",
          "label": "Orçamento diário",
          "type": "int",
          "short": "Restringe consumo no recorte diário do livro de IA.",
          "detail": "Também se aplicam outros limites; não implica renovação de orçamento de laboratório.",
          "min": 1,
          "max": 100000000,
          "unit": "unidades de orçamento simuladas"
        },
        {
          "key": "Monthly",
          "label": "Orçamento mensal",
          "type": "int",
          "short": "Restringe consumo no recorte mensal do livro de IA.",
          "detail": "Não é cobrança comercial nem mensalidade.",
          "min": 1,
          "max": 100000000,
          "unit": "unidades de orçamento simuladas"
        },
        {
          "key": "DailyCalls",
          "label": "Cota diária de chamadas",
          "type": "int",
          "short": "Limita o número de chamadas no dia.",
          "detail": "Excesso leva à recusa de cota.",
          "min": 1,
          "max": 100000000,
          "unit": "chamadas/falhas"
        },
        {
          "key": "MonthlyCalls",
          "label": "Cota mensal de chamadas",
          "type": "int",
          "short": "Limita o número de chamadas no mês.",
          "detail": "Opera conjuntamente com cota diária e orçamentos.",
          "min": 1,
          "max": 100000000,
          "unit": "chamadas/falhas"
        },
        {
          "key": "CallsPerMinute",
          "label": "Chamadas por minuto",
          "type": "int",
          "short": "Limita chamadas na janela de minuto.",
          "detail": "Ajuda a conter picos; excesso leva a recusa por taxa.",
          "min": 1,
          "max": 100000000,
          "unit": "chamadas/falhas"
        },
        {
          "key": "FailureThreshold",
          "label": "Limiar de falhas",
          "type": "int",
          "short": "Quantidade de falhas considerada pela política de circuito.",
          "detail": "Combina-se com CooldownSeconds; não altera as retentativas de captura.",
          "min": 1,
          "max": 100000000,
          "unit": "chamadas/falhas"
        },
        {
          "key": "CooldownSeconds",
          "label": "Intervalo de resfriamento",
          "type": "int",
          "short": "Janela de proteção após falhas consecutivas.",
          "detail": "Valores maiores podem prolongar recusa temporária; a política é do livro de IA.",
          "min": 1,
          "max": 86400,
          "unit": "s"
        }
      ],
      "reference": "src/AiSynthetic.ps1; src/AiLedger.ps1; contracts/ai/v1/README.md"
    }
  ],
  "tasks": {
    "MessageSemantics": [
      "TFI-AI-MESSAGE-SEMANTICS",
      "MessageEvidence",
      [
        "TeamsMessage",
        "OutlookEmail"
      ]
    ],
    "ContextRelation": [
      "TFI-AI-CONTEXT-RELATION",
      "RelationEvidence",
      [
        "TeamsMessage",
        "OutlookEmail"
      ]
    ],
    "CalendarSemantics": [
      "TFI-AI-CALENDAR-SEMANTICS",
      "CalendarEvidence",
      [
        "TeamsAgenda",
        "OutlookAgenda"
      ]
    ],
    "CalendarRelation": [
      "TFI-AI-CALENDAR-RELATION",
      "RelationEvidence",
      [
        "TeamsMessage",
        "OutlookEmail",
        "TeamsAgenda",
        "OutlookAgenda"
      ]
    ],
    "GroupQualification": [
      "TFI-AI-GROUP-QUALIFICATION",
      "GroupEvidence",
      [
        "TeamsMessage"
      ]
    ],
    "Insights": [
      "TFI-AI-INSIGHTS",
      "InsightEvidence",
      [
        "TeamsMessage",
        "OutlookEmail",
        "TeamsAgenda",
        "OutlookAgenda"
      ]
    ]
  },
  "scenarioIds": [
    "SIM-001",
    "SIM-002",
    "SIM-003",
    "SIM-004",
    "SIM-005",
    "SIM-006",
    "SIM-007",
    "SIM-008",
    "SIM-009",
    "SIM-010",
    "SIM-011",
    "SIM-012",
    "SIM-013",
    "SIM-014",
    "SIM-015",
    "SIM-016",
    "SIM-017",
    "SIM-018",
    "SIM-019",
    "SIM-020",
    "SIM-021",
    "SIM-022",
    "SIM-023",
    "SIM-024",
    "SIM-025"
  ]
};
