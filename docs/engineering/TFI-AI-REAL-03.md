# AI-REAL-03 — catálogo internacional consolidado (08/12/2026)

Base candidata AI-REAL-02: 7b4dc4ebf13fcc4c10f7cbcac174cdcda6e1725e. Main preservada em 32834596a7f61df8b4a11c06d8125d58acd89dbc; ALT-09 não incorporado. REAL-02 corporativo NO-GO.

## Entrega

Catálogo versionado config/ai/providers.v1.json: 16 opções, 14 serviços remotos e 2 servidores loopback. Prioridades do responsável aparecem primeiro: OpenAI/ChatGPT, Anthropic/Claude, Xiaomi MiMo, DeepSeek, Perplexity. Também Gemini, Grok/xAI, Mistral, Groq, OpenRouter, Together, Fireworks, Azure OpenAI, Qwen/Alibaba, Ollama e LM Studio. Llama, Kimi, GLM, MiniMax e outras famílias podem ser selecionadas via gateway/servidor compatível quando disponíveis; não são novos adaptadores diretos homologados. ID de modelo informado pelo operador, não promessa de disponibilidade.

- OpenAI, Azure OpenAI e Perplexity: Responses; Anthropic: Messages; Gemini: GenerateContent; demais: Chat Completions conforme catálogo. MiMo usa api-key e max_completion_tokens no endpoint de consumo oficial. Perplexity usa Agent API via /v1/responses, não Sonar legado (suporte encerrado em 27/09/2026 segundo documentação). Modelo qualificado explícito, tools=[] e max_tool_calls=0; sem preset de esforço agente que habilite ferramentas. Não presumir ausência de processamento pelo servidor. Respostas que indicam ferramentas são rejeitadas.
- Azure aceita apenas HTTPS de recurso *.openai.azure.com/openai/v1/responses. Qwen aceita apenas HTTPS de workspace maas.aliyuncs.com nas regiões fechadas do validador e caminho compatible-mode/v1/chat/completions. Sem URL arbitrária, query, porta alternativa, credenciais na URL ou redirecionamento.
- Ollama e LM Studio usam 127.0.0.1 nas portas padrão, sem proxy e chave opcional. Loopback não comprova processamento exclusivamente local: servidor pode usar nuvem ou plugins; manter somente corpus sintético. Não instala, baixa ou inicia modelos. OpenRouter usa modelo explícito, allow_fallbacks=false, require_parameters=true e data_collection=deny; a escolha de fornecedor do gateway não é uma prova de isolamento. Sem auto-routing, presets online ou Groq Compound. Não há troca automática de fornecedor pelo TFI.
- Catálogo nativo e modelo JS conferidos no build; Central oferece 16 conexões iniciais desabilitadas, com chaves vazias, nomes de modelo marcadores, cadastro adicional até 32, endpoint guiado Azure/Qwen e importação/exportação privada ou sanitizada. O exemplo de quatro provedores permanece para gates históricos; botão de catálogo adiciona faltantes sem sobrescrever conexões.
- Descoberta de modelos: GET explícito, uma página/uma requisição, até 500 IDs, 2 MiB de resposta, nenhuma inferência ou retry. 12 destinos: OpenAI, Anthropic, MiMo, DeepSeek, Perplexity, Gemini, xAI, Mistral, Groq, OpenRouter, Ollama, LM Studio. Para os quatro restantes informe modelo/deployment manualmente. Perplexity lista pública sem transmitir chave; demais conforme autenticação. Lista parcial ou filtrada é sinalizada. IDs listados não comprovam capacidade, autorização de inferência ou preço. IDs de modelos podem ser privados.
- Controle nativo: importar JSON de conexões, selecionar conexão, validar offline, consultar modelos após consentimento de rede, testar inferência fictícia após consentimento de consumo, exportar resultado. Usa processo próprio sem mostrar stderr bruto; fingerprint sanitizado fixa conexão, modelo, endpoint, limites e presença de credencial entre confirmação e releitura. A rotação da chave não altera o pin se presença permanece igual. Central importa resultado de modelos e permite aplicação explícita ao rascunho da conexão correspondente; sem rede no navegador.
- Roteamento e SQLite auxiliares anteriores preservados. Plano público passa a fixar destino da rota e apresentá-lo no Dashboard; registros anteriores sem destino são rotulados como não registrados. Leitura privada limitada, disco fixo, sem reparse, fora do Git quando houver credenciais. Chaves continuam texto simples no arquivo privado; não há cofre nem garantia ACL automática.
- Padrões seguros: nenhum provedor habilitado, nenhum gasto automático, sem dados corporativos, sem alteração de decisões canônicas, sem retentativa. A inferência permanece avaliação comparativa após aquisição sintética finita; não é modo externo independente nem produção corporativa. Limite financeiro é reserva declarada por laboratório, não tarifa verificada ou fatura. Preços, reconciliação, orçamento global/dia/mês e capacidades avançadas de raciocínio por modelo permanecem pendentes.

## Uso após gate nativo

Na raiz do candidato em Windows PowerShell Desktop 5.1 x64 não elevado:

    powershell.exe -NoProfile -STA -File .\src\Start-TfiControlCenter.ps1

Central > Inteligência artificial: editar conexão, chave, modelo e limites; exportar JSON privado de conexões fora do Git. Controle operacional > Importar conexões IA (JSON) > selecionar conexão > Validar conexão (offline). Consultar modelos (GET) exige confirmação; Testar conexão (inferência) exige confirmação de eventual cobrança. Exportar resultado e importar na Central em Catálogo de modelos ou Diagnóstico nativo. Para avaliação integrada, exportar JSON privado de avaliação e usar fluxo AI-REAL-02. Não confundir assinatura de chat com acesso/saldo de API.

Alternativa CLI (descoberta sem autorização apenas valida o caminho/configuração e não conecta):

    powershell.exe -NoProfile -File .\src\Invoke-TfiAiConnectionProbe.ps1 -ConfigurationPath <arquivo-privado> -ConnectionId mimo -ListModels

Acrescentar -AuthorizeNetwork somente após consentimento para GET. Inferência fictícia: sem -ListModels, acrescentar -AuthorizePaidProbe somente após autorização de consumo. Nenhuma requisição comercial foi executada nesta engenharia.

## Gate seletivo

85 contrastes do modelo JS internacional em V8 na versão com importação de catálogo e validação de resultados. Build HTML/CSP atualizado e sintaxe JS analisada. Novo gate PowerShell focal Test-TfiAiInternationalProviders.ps1 preparado para 16 protocolos, endpoints, chaves, respostas e 12 consultas de catálogo sem rede. Não executado no Windows. Gate integrado AI-REAL-02 permanece pendente; GUI WinForms, Chrome nativo, APIs e SQLite WindowsNative não foram homologados. Não repetir gates de ondas não afetadas. Manter candidato isolado.

    node src/operational/build-editor.js --verify
    node tests/engineering/Test-TfiAiInternationalEditor.js
    powershell.exe -NoProfile -File .\tests\engineering\Test-TfiAiInternationalProviders.ps1
    powershell.exe -NoProfile -File .\tests\engineering\Test-TfiAiExternalEvaluation.ps1 -Integrated

Fontes de protocolos e URLs registradas no catálogo. Descoberta: https://developers.openai.com/api/reference/resources/models/methods/list ; https://platform.claude.com/docs/en/api/models/list ; https://mimo.mi.com/docs/en-US/api/model/list-models ; https://api-docs.deepseek.com/api/list-models/ ; https://docs.perplexity.ai/docs/agent-api/openai-compatibility ; https://ai.google.dev/api/models ; https://docs.grok.com/developers/rest-api-reference/inference/models ; https://docs.mistral.ai/api/endpoint/models ; https://console.groq.com/docs/models ; https://openrouter.ai/docs/api/api-reference/models/get-models ; https://docs.ollama.com/api/openai-compatibility ; https://lmstudio.ai/docs/developer/openai-compat/models . Migração Sonar: https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/how-to .
