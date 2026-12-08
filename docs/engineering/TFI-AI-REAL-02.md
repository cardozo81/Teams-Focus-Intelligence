# AI-REAL-02 — avaliação externa integrada, candidato acumulado (08/12/2026)

Base AI-REAL-01 11b70d857249f3c5bdb8e9e3ac7ba22027ba1f6d; main 32834596a7f61df8b4a11c06d8125d58acd89dbc preservada. Candidato em tfi/ai-real-01-probe-candidate. ALT-09 não incorporado. REAL-02 NO-GO.

## Entrega e limites

- As quatro APIs P0 reutilizam a mesma fronteira HTTP do diagnóstico, agora com solicitação categórica fechada MessageSemantics/CalendarSemantics. Sem texto original, identificação da fonte, ferramentas, prompt livre ou transferência corporativa. O resultado é JSON estrito com abstenção ou valor respaldado pelo sinal admitido. O núcleo determinístico e a simulação continuam intactos; avaliação externa comparativa, não substituição do motor nem enriquecimento operacional de dados reais.
- Contrato privado TFI.Ai.ExternalEvaluation/1.0, quatro canais, referências a conexões, limites de reservas por sessão/conexão/minuto e circuito por falhas acumuladas. Fingerprint exclusivamente do plano sanitizado; rotação de credencial não o modifica. Inspecionar com InspectExternalAi. JSON privado fora do Git e em disco local; nenhuma chave em banco, relatório ou fingerprint. O rascunho da Central não é configuração ativa.
- Execução opt-in apenas em laboratório sintético novo, governado, finito, IA sintética habilitada. Após a aquisição e drenagem existentes, lê até 256 trabalhos elegíveis da fila ai_work (exclui cancelados, configuração alterada e conflito de agenda). Registra total e seleção. Não bloqueia aquisição durante HTTP; pode alongar a fase final. Sem fallback, retry ou replay. Máximo 32 reservas por laboratório, não limite global de conta. Não requer API para dry-run.
- Duas tabelas auxiliares SQLite versionadas v1 somente em laboratório novo, sem alterar migrações 001–006 nem user_version. Reserva transacional antes do POST; chave única work_id e attempt_id, sem repetição. Fase Prepared/Running/Completed/Failed; Reserved sem conclusão indica entrega/cobrança desconhecidas. Não reabrir a execução comercial por Resume. Status consulta o histórico persistido. As reservas em micro-USD são declaradas pelo operador, mantidas inclusive em falhas, não tarifas, custo calculado ou fatura. Tokens ausentes permanecem nulos. Custos reais, tarifas verificadas, reconciliação de cobrança e limites globais por dia/mês ainda pendentes.
- Central offline ampliada com seleção de rotas por canal, limites, helpers, importação/exportação privada e sanitizada, controle de diagnósticos. Dashboard de laboratório governado recebe atalho global Configurações quando os dois ativos offline puderem ser publicados na pasta privada de relatórios; sem cópia de JSON privado. Painel de IA inclui tabelas separadas para avaliação externa, indicadores, configuração vinculada, reservas, latências, estados, tokens, filtros por conexão/modelo/provedor/canal/estado.
- Controle operacional WinForms candidato: Start-TfiControlCenter.ps1. Abre Central, seleciona/valida/registra/exporta bundle, consulta histórico/restaura revisão para novo laboratório, seleciona/valida JSON externo, inicia processo finito próprio, abre relatório e consulta Status. Sem servidor local ou requisições pelo navegador. Não altera banco existente. Uma confirmação explícita para consumo comercial. GUI não é homologada; sem integração automática de dados privados no navegador.
- P1, modos locais Ollama/LM Studio, outros protocolos, modelos descobertos, esforços, prompts reais customizáveis, relações e insights prospectivos permanecem pendentes. Nenhuma homologação externa comercial. Nenhuma autorização institucional inferida. O exemplo tem conexões desabilitadas e chaves vazias.

## Evidências

Engenharia: 24 contrastes do modelo de avaliação em V8, sintaxe JS e reconstrução integral da baseline HTML anterior antes do novo build. SQL reproduzido isoladamente em SQLite 3.46.1/Linux com 14 verificações de constraints, FK, reserva, nulos e agregação; não é execução de WindowsNative nem do pipeline PowerShell. Código PS5.1 e WinForms, Chrome, build Node no checkout e API real não executados neste ambiente. Gate focal preparado, não aprovado. Preservar os 30 contrastes anteriores e evitar reexecutar ondas sem impacto.

## Uso pessoal após gate

Na raiz do candidato, em PowerShell Desktop 5.1 x64 não elevado:

    powershell.exe -NoProfile -STA -File .\src\Start-TfiControlCenter.ps1

Na Central, habilitar IA exclusivamente simulada no bundle operacional e exportar o bundle. Na área externa, informar o modelo oficial, conexão habilitada, chave local, rotas e reservas; exportar avaliação privada para pasta pessoal fora do Git. No controle, importar/validar/aplicar bundle, importar/validar IA, selecionar avaliação externa e ciclos finitos, deixar consumo desmarcado inicialmente. Iniciar novo laboratório. Consultar Status e relatório após saída. Somente após autorização financeira específica marcar consumo e confirmar a caixa; a assinatura do chat não equivale a crédito da API. Não compartilhar JSON privado.

Alternativa de engenharia: Inspect do bundle e InspectExternalAi do arquivo privado; executar Run com ExpectedFingerprint, ExternalAiPath, ExpectedExternalFingerprint e MaxPolls positivo; sem AuthorizeExternalAiSpend nenhuma comunicação externa. As rotas habilitadas continuam dependentes da política do provedor, saldo, modelo e rede.

Gate consolidado focal (zero rede):

    powershell.exe -NoProfile -File .\tests\engineering\Test-TfiAiExternalEvaluation.ps1 -Integrated

Inclui parser, fixtures dos quatro protocolos, contrato de evidência, segredo/fingerprint, reserva, circuito, duplicidade, pin de autorização, monitor finito, relatório e status. Verificar o build com node src/operational/build-editor.js --verify e os testes de editor se Node estiver disponível; não instalar ferramentas na estação corporativa. Gate nativo ainda não executado pelo agente. Não autorizar gasto no teste. A prova comercial é separada e depende de credencial e autorização privadas.
