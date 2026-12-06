'use strict';
// Metadados de apresentação; a autoridade de validação permanece no modelo e no runtime.
const TfiOperationalFields=[
  {
    "id": "revision",
    "path": [
      "Revision"
    ],
    "label": "Identificador da revisão",
    "type": "text",
    "section": "overview",
    "consumer": "Registro operacional",
    "short": "Nomeia o pacote para reconhecimento no histórico.",
    "detail": "Use letras, números, ponto, hífen ou sublinhado (1–64 caracteres; primeiro alfanumérico). O nome não substitui o SHA-256 dos bytes. Uma revisão diferente não altera um laboratório existente.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "example": "synthetic-002",
    "maxLength": 64
  },
  {
    "id": "teams",
    "path": [
      "Configuration",
      "Teams",
      "Enabled"
    ],
    "label": "Teams Mensagens",
    "type": "bool",
    "section": "channels",
    "consumer": "Supervisor de aquisição",
    "short": "Inclui a fonte sintética de mensagens Teams no plano.",
    "detail": "Não implica conexão com o cliente real. Ao menos um domínio deve permanecer habilitado. Alterações de pacote exigem novo laboratório.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "teams-from",
    "path": [
      "Configuration",
      "Teams",
      "FromUtc"
    ],
    "label": "Capturar Teams a partir de",
    "type": "utc",
    "section": "monitor",
    "consumer": "Supervisor de aquisição",
    "short": "Define a fronteira inclusiva de captura.",
    "detail": "Digite data e hora de São Paulo ou deixe vazio para ausência de corte explícito. O valor é convertido em UTC. Não garante cobertura histórica. Ambiguidades e horários inexistentes são recusados.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "example": "07/12/2026 09:00:00"
  },
  {
    "id": "outlook",
    "path": [
      "Configuration",
      "Outlook",
      "Enabled"
    ],
    "label": "Outlook E-mail",
    "type": "bool",
    "section": "channels",
    "consumer": "Supervisor de aquisição",
    "short": "Inclui a fonte sintética de e-mails no plano.",
    "detail": "Não comprova disponibilidade nem acesso a correio real. Ao menos um domínio deve permanecer habilitado.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "outlook-from",
    "path": [
      "Configuration",
      "Outlook",
      "FromUtc"
    ],
    "label": "Capturar Outlook a partir de",
    "type": "utc",
    "section": "monitor",
    "consumer": "Supervisor de aquisição",
    "short": "Define o corte inclusivo para e-mails.",
    "detail": "Campo vazio significa ausência de corte explícito. A fronteira não garante cobertura histórica; a captura usa UTC, a edição usa São Paulo.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "example": "07/12/2026 09:00:00"
  },
  {
    "id": "calendar",
    "path": [
      "Configuration",
      "Calendar",
      "Enabled"
    ],
    "label": "Domínio de agenda",
    "type": "bool",
    "section": "channels",
    "consumer": "Supervisor e motor de agenda",
    "short": "Habilita a aquisição sintética de agenda.",
    "detail": "Precisa de ao menos uma fonte física configurada. Desabilitar o domínio suspende a aquisição, sem apagar a seleção de fontes para eventual reativação.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "shared",
    "path": [
      "Configuration",
      "Calendar",
      "Sources",
      "cal-shared",
      "Enabled"
    ],
    "label": "Fonte compartilhada Teams/Outlook",
    "type": "source",
    "section": "channels",
    "consumer": "Supervisor e reconciliação de agenda",
    "short": "Uma fonte física pode alimentar duas superfícies lógicas.",
    "detail": "Teams Agenda e Outlook Agenda compartilham esta fonte. O motor consolida a ocorrência por identidade, sem somar duas vezes sua ocupação. Seleção só efetiva com domínio de agenda ativo.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "independent",
    "path": [
      "Configuration",
      "Calendar",
      "Sources",
      "cal-independent",
      "Enabled"
    ],
    "label": "Fonte independente Teams",
    "type": "source",
    "section": "channels",
    "consumer": "Supervisor e reconciliação de agenda",
    "short": "Acrescenta a fonte física independente de Teams Agenda.",
    "detail": "Não habilita Outlook Agenda por si só. Seleção só efetiva com domínio de agenda ativo.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "calendar-from",
    "path": [
      "Configuration",
      "Calendar",
      "FromUtc"
    ],
    "label": "Capturar agenda a partir de",
    "type": "utc",
    "section": "monitor",
    "consumer": "Supervisor de aquisição",
    "short": "Fronteira inclusiva de captura de agenda.",
    "detail": "Não confundir com janela analítica de compromissos. Vazio significa ausência de corte explícito. A conversão usa São Paulo e armazena UTC.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "example": "07/12/2026 09:00:00"
  },
  {
    "id": "poll",
    "path": [
      "Configuration",
      "PollMilliseconds"
    ],
    "label": "Intervalo de consulta",
    "type": "number",
    "section": "monitor",
    "consumer": "Supervisor",
    "short": "Intervalo configurado entre consultas.",
    "detail": "Valores menores aumentam a frequência de consulta; maiores podem retardar a aquisição. Não garantem latência final.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "ms",
    "min": 50,
    "max": 5000,
    "example": "250 ms"
  },
  {
    "id": "polls",
    "path": [
      "Runtime",
      "MaxPolls"
    ],
    "label": "Quantidade máxima de ciclos",
    "type": "number",
    "section": "monitor",
    "consumer": "Lançador e supervisor",
    "short": "Limita os ciclos da sessão; zero é modo interativo.",
    "detail": "Zero exige console interativo nas condições do lançador; vazio não é zero. O corpus pode terminar antes do limite. O parâmetro de sessão -MaxPolls pode sobrescrever o valor declarado.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "ciclos",
    "min": 0,
    "max": 10000,
    "example": "1 para uma sessão limitada"
  },
  {
    "id": "mode",
    "path": [
      "Configuration",
      "Mode"
    ],
    "label": "Modo de processamento",
    "type": "select",
    "section": "performance",
    "consumer": "Supervisor",
    "short": "Define aquisição sequencial ou concorrente.",
    "detail": "Sequencial utiliza um trabalhador efetivo; concorrente admite paralelismo limitado. A confirmação persistente continua coordenada. Concorrência não garante ganho de desempenho.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "options": [
      [
        "Sequential",
        "Sequencial"
      ],
      [
        "Concurrent",
        "Concorrente"
      ]
    ]
  },
  {
    "id": "workers",
    "path": [
      "Configuration",
      "Workers"
    ],
    "label": "Trabalhadores",
    "type": "number",
    "section": "performance",
    "consumer": "Supervisor",
    "short": "Limite configurado de trabalhadores de aquisição.",
    "detail": "No modo sequencial apenas um trabalhador é efetivamente utilizado. Mais concorrência pode elevar CPU e memória. Workers × tamanho do lote deve caber no backlog, inclusive na configuração sequencial.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "trabalhadores",
    "min": 1,
    "max": 2,
    "example": "2 no modo concorrente"
  },
  {
    "id": "batch",
    "path": [
      "Configuration",
      "BatchSize"
    ],
    "label": "Tamanho do lote",
    "type": "number",
    "section": "performance",
    "consumer": "Supervisor",
    "short": "Quantidade máxima de itens por lote de aquisição.",
    "detail": "Lotes maiores podem amortizar operações, mas aumentam a quantidade admitida por trabalhador. Respeite a relação com workers e backlog.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "itens",
    "min": 1,
    "max": 7
  },
  {
    "id": "backlog",
    "path": [
      "Configuration",
      "MaxBacklog"
    ],
    "label": "Capacidade de backlog",
    "type": "number",
    "section": "performance",
    "consumer": "Supervisor",
    "short": "Limite de itens admitidos para processamento.",
    "detail": "Mais capacidade pode absorver picos e elevar consumo de recursos. Deve ser pelo menos workers × tamanho do lote. Não representa a quantidade observada na fila.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "itens",
    "min": 7,
    "max": 500
  },
  {
    "id": "timeout",
    "path": [
      "Configuration",
      "TimeoutMilliseconds"
    ],
    "label": "Tempo limite de aquisição",
    "type": "number",
    "section": "performance",
    "consumer": "Supervisor",
    "short": "Prazo máximo de uma operação de aquisição.",
    "detail": "Muito baixo pode causar falhas em fontes lentas; elevado pode atrasar a detecção de indisponibilidade. Não é o timeout de IA.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "ms",
    "min": 100,
    "max": 60000
  },
  {
    "id": "start",
    "path": [
      "Configuration",
      "Calendar",
      "WindowStart"
    ],
    "label": "Janela de análise — início",
    "type": "date",
    "section": "agenda",
    "consumer": "Motor de ocupação",
    "short": "Primeiro dia civil da janela analítica.",
    "detail": "A janela usa dias civis de São Paulo, não limita captura. Com o fim exclusivo, deve abranger de 1 a 31 dias (anos 2000–2100).",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "example": "07/12/2026"
  },
  {
    "id": "end",
    "path": [
      "Configuration",
      "Calendar",
      "WindowEnd"
    ],
    "label": "Janela de análise — fim exclusivo",
    "type": "date",
    "section": "agenda",
    "consumer": "Motor de ocupação",
    "short": "Primeiro dia que fica fora da análise.",
    "detail": "Deve ser posterior ao início, com intervalo de 1 a 31 dias. Ex.: início 07/12 e fim 14/12 inclui até 13/12.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "example": "14/12/2026"
  },
  {
    "id": "tentative",
    "path": [
      "Configuration",
      "Calendar",
      "IncludeTentative"
    ],
    "label": "Incluir compromissos provisórios",
    "type": "bool",
    "section": "agenda",
    "consumer": "Motor de ocupação",
    "short": "Inclui provisórios que atendam aos demais critérios de elegibilidade.",
    "detail": "Não transforma convite em presença nem ocupação em produtividade. O motor preserva união de intervalos, exclusões e conflitos.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "ai",
    "path": [
      "Configuration",
      "Ai",
      "Enabled"
    ],
    "label": "IA exclusivamente simulada",
    "type": "bool",
    "section": "ai",
    "consumer": "Motor de IA",
    "short": "Habilita enriquecimento simulado opcional.",
    "detail": "A classificação determinística continua independente. A IA pode abster-se por evidência, disponibilidade, limites ou orçamento. Sem IA externa, ferramentas, credenciais reais ou fallback de provedor.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js"
  },
  {
    "id": "disk",
    "path": [
      "Runtime",
      "MaxDiskMiB"
    ],
    "label": "Limite de armazenamento",
    "type": "number",
    "section": "storage",
    "consumer": "Persistência SQLite",
    "short": "Limite de capacidade configurado para persistência.",
    "detail": "Ao atingir a restrição, o motor aplica sua barreira de capacidade; não presumir exclusão, retenção automática ou espaço físico disponível. Não edita bancos existentes.",
    "reference": "src/OperationalConfiguration.ps1; src/operational/editor-model.js",
    "unit": "MiB",
    "min": 32,
    "max": 1024
  },
  {
    "id": "pref-TeamsMessage",
    "path": [
      "Preferences",
      "Channels",
      "TeamsMessage"
    ],
    "label": "Teams Mensagens",
    "type": "select",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Define o modo de acompanhamento simulado.",
    "detail": "Observar, priorizar ou silenciar o canal conforme política de atenção. Não altera captura, classificação, evidência ou disponibilidade e não emite alertas.",
    "reference": "src/OperationalPreferences.ps1",
    "options": [
      [
        "Observe",
        "Observar"
      ],
      [
        "Prioritize",
        "Priorizar"
      ],
      [
        "Mute",
        "Silenciar"
      ]
    ],
    "sample": "Observe"
  },
  {
    "id": "pref-OutlookEmail",
    "path": [
      "Preferences",
      "Channels",
      "OutlookEmail"
    ],
    "label": "Outlook E-mail",
    "type": "select",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Define o modo de acompanhamento simulado.",
    "detail": "Observar, priorizar ou silenciar o canal conforme política de atenção. Não altera captura, classificação, evidência ou disponibilidade e não emite alertas.",
    "reference": "src/OperationalPreferences.ps1",
    "options": [
      [
        "Observe",
        "Observar"
      ],
      [
        "Prioritize",
        "Priorizar"
      ],
      [
        "Mute",
        "Silenciar"
      ]
    ],
    "sample": "Observe"
  },
  {
    "id": "pref-TeamsAgenda",
    "path": [
      "Preferences",
      "Channels",
      "TeamsAgenda"
    ],
    "label": "Teams Agenda",
    "type": "select",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Define o modo de acompanhamento simulado.",
    "detail": "Observar, priorizar ou silenciar o canal conforme política de atenção. Não altera captura, classificação, evidência ou disponibilidade e não emite alertas.",
    "reference": "src/OperationalPreferences.ps1",
    "options": [
      [
        "Observe",
        "Observar"
      ],
      [
        "Prioritize",
        "Priorizar"
      ],
      [
        "Mute",
        "Silenciar"
      ]
    ],
    "sample": "Observe"
  },
  {
    "id": "pref-OutlookAgenda",
    "path": [
      "Preferences",
      "Channels",
      "OutlookAgenda"
    ],
    "label": "Outlook Agenda",
    "type": "select",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Define o modo de acompanhamento simulado.",
    "detail": "Observar, priorizar ou silenciar o canal conforme política de atenção. Não altera captura, classificação, evidência ou disponibilidade e não emite alertas.",
    "reference": "src/OperationalPreferences.ps1",
    "options": [
      [
        "Observe",
        "Observar"
      ],
      [
        "Prioritize",
        "Priorizar"
      ],
      [
        "Mute",
        "Silenciar"
      ]
    ],
    "sample": "Observe"
  },
  {
    "id": "pref-P1",
    "path": [
      "Preferences",
      "Priorities",
      "P1"
    ],
    "label": "Incluir P1",
    "type": "priority",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Inclui a prioridade no recorte da simulação.",
    "detail": "Não reclassifica mensagens ou agenda nem emite alertas.",
    "reference": "src/OperationalPreferences.ps1",
    "sample": true
  },
  {
    "id": "pref-P2",
    "path": [
      "Preferences",
      "Priorities",
      "P2"
    ],
    "label": "Incluir P2",
    "type": "priority",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Inclui a prioridade no recorte da simulação.",
    "detail": "Não reclassifica mensagens ou agenda nem emite alertas.",
    "reference": "src/OperationalPreferences.ps1",
    "sample": true
  },
  {
    "id": "quiet-enabled",
    "path": [
      "Preferences",
      "QuietHours"
    ],
    "label": "Horário de silêncio (São Paulo)",
    "type": "quiet",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Ativa um período local de silêncio.",
    "detail": "Silêncio incide na política simulada, não interrompe aquisição ou classificação. O intervalo pode atravessar meia-noite; extremos iguais são inválidos.",
    "reference": "src/OperationalPreferences.ps1",
    "sample": false
  },
  {
    "id": "quiet-from",
    "path": [
      "Preferences",
      "QuietHours",
      "StartMinute"
    ],
    "label": "Silêncio a partir de",
    "type": "minute",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Início local do período de silêncio.",
    "detail": "Armazenado em minutos desde meia-noite (0–1439). Se o fim for anterior ao início, o período atravessa a meia-noite. Só efetivo quando ativado.",
    "reference": "src/OperationalPreferences.ps1",
    "sample": "22:00",
    "example": "22:00"
  },
  {
    "id": "quiet-to",
    "path": [
      "Preferences",
      "QuietHours",
      "EndMinute"
    ],
    "label": "Silêncio até",
    "type": "minute",
    "section": "prefs",
    "consumer": "Simulação de atenção",
    "short": "Fim local do período de silêncio.",
    "detail": "Armazenado em minutos desde meia-noite (0–1439). Não pode ser igual ao início; fim anterior representa período noturno que atravessa meia-noite.",
    "reference": "src/OperationalPreferences.ps1",
    "sample": "07:00",
    "example": "07:00"
  }
];
