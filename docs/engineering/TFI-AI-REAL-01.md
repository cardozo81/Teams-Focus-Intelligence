# AI-REAL — candidato 01: fronteira de protocolos e prova de conexão

Mandato de 08/12/2026. Recorte inicial executável, não homologado, em branch isolada da main 32834596a7f61df8b4a11c06d8125d58acd89dbc. ALT-09 não incorporado nem modificado: candidato 983106a4076dba82eafc23897e200a2c5161e6ce possui quatro arquivos aditivos em admissão de fonte. REAL-02 NO-GO. Sem autorização de dados corporativos ou consumo comercial.

## Entrega

- Prova sintética por OpenAI Responses, Anthropic Messages, DeepSeek Chat Completions e Gemini GenerateContent; um POST, texto fixo, sem ferramentas ou conteúdo de fontes, sem redirecionamento, sem retentativa, TLS padrão do ambiente. Configuração privada JSON separada e múltiplas conexões selecionáveis por ID. Campos estritos; endpoint opcional deve corresponder ao oficial fixado.
- Resultado sanitizado em JSON: estado, início/fim UTC, latência, código HTTP, tokens informados quando válidos, identidade de tentativa; desconhecido não vira zero. Sem eco da credencial, cabeçalho, resposta ou prompt. Ausência de informação impede inferir cobrança. Gemini output representa tokens de candidatos, não total faturável.
- Sem autorização explícita de consumo, apenas validação local. A indicação ConfigurationValidNotTested não comprova conectividade.
- Catálogo de protocolo baseado nas referências oficiais: https://developers.openai.com/api/reference/resources/responses/methods/create ; https://platform.claude.com/docs/en/api/messages/create ; https://api-docs.deepseek.com/api/create-chat-completion/ ; https://ai.google.dev/api/generate-content .
- Preservados os contratos e motores existentes. Não há integração com ledger, supervisor ou Dashboard; a Central possui painel de diagnóstico, sem aplicação ao monitor; o contrato de resposta sintético v1 não é contrato de tokens comerciais. Roteamento externo e uso de dados permanecem bloqueados. Sem migração.

## Gate futuro consolidado

PowerShell Desktop 5.1 x64 pessoal, não elevado, candidato identificado e parser dos scripts novos aprovado. Executar tests/engineering/Test-TfiAiExternalProbe.ps1; fixtures sem rede. O gate foi escrito, não executado neste ambiente (sem PowerShell nativo). Antes de qualquer API comercial, obter autorização de consumo específica e confirmar política de rede pessoal; não executar em ambiente corporativo sem autorização institucional. Copiar config/ai/probe.example.json para diretório privado fora do Git, ajustar ID oficial do modelo, Enabled=true e ApiKey local; não compartilhar esse arquivo. A chave em texto simples pode ser lida por quem tiver acesso ao arquivo. Não passar chave na linha de comando. Não afirmar proteção ACL automática. O arquivo é configuração de diagnóstico, não bundle operacional.

Validação local: powershell.exe -NoProfile -File src/Invoke-TfiAiConnectionProbe.ps1 -ConfigurationPath <arquivo-privado> -ConnectionId openai

Somente depois da aprovação de consumo, acrescentar -AuthorizePaidProbe; um envio fictício por comando, ainda sujeito a cobrança e incerteza de entrega. Resultado sanitizado apenas; exit 0 significa sucesso ou validação local, distinguir State. Nenhum teste comercial executado por agente. Não publicar main até gate integrado aplicável. Próxima composição: evoluir contratos de tentativas/uso real, política de dados e reserva no ledger; integrar provedores, editor e menu global JSON, mantendo modo desabilitado/sintético. Não repetir suítes previamente aprovadas sem impacto.

## Limites

Sem cobertura P1, catálogo dinâmico, endpoint personalizado, credencial alternativa, orçamento financeiro durável, rate limit detalhado, auditoria ACL ou isolamento de proxy. Timeout e limites de buffer não são garantia de custo ou de cancelamento remoto. Não há diferenciação confiável entre quota e rate limit em HTTP 429 genérico; o resultado conserva a ambiguidade. Não há homologação nativa, comercial ou corporativa.

## Complemento UI — 08/12/2026

Área de conexões reais incorporada à seção Inteligência artificial da Central, sem alterar o bundle operacional: múltiplas conexões, helpers, chave mascarada/revelação, endpoint fixado por protocolo, importação/exportação separadas, exportação sanitizada, descarte de rascunho e painel de até 100 diagnósticos sanitizados importados. Sem rede no navegador e sem persistência de chaves no localStorage. Projeção não autenticada, não vincula o diagnóstico à revisão ativa e não representa o ledger. A exportação privada exige confirmação. O modelo teve 30 contrastes de comportamento em V8 (mais uma checagem da hash do build); sintaxe JS analisada por new Function, baseline do HTML reconstruída integralmente antes do build novo. Teste Node equivalente preparado, não executado via Node; DOM real, Chrome e PowerShell Desktop pendentes. Não confundir Central de diagnóstico com configuração operacional aplicada. O comando continua necessário para a prova local; menu global, integração de execução e telemetria no Dashboard permanecem pendentes.
