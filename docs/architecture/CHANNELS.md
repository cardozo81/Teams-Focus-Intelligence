# Canais, fontes e capacidades

| Canal | PoC | Evolução |
|---|---|---|
| Teams desktop Windows | Simulador primeiro; real condicionado | Integração oficial autorizada |
| Outlook desktop Windows | Apenas arquitetura | Trilha independente (clássico e novo) |
| Web/mobile como fontes | Fora de escopo local | Revisão formal |

O dashboard no navegador local não é fonte web de mensagens. Mensagem sincronizada não comprova dispositivo de origem. Cliente desktop ausente indica fonte indisponível ou cobertura desconhecida; histórico próprio e simulador continuam acessíveis. Não abrir clientes automaticamente.

Identificar separadamente CommunicationChannel, SourceAdapterId, SourceAdapterVersion, SourceMode e ClientSurface. Capacidades: tipos observáveis, campos, identidade e revisões, retomada, limites, cobertura, latência e autorização. Perfil semântico mapeia unidades e regras; fontes/ canais novos registrados explicitamente e desabilitados por padrão.

## Investigação futura

Priorizar interfaces oficiais, autorização e menor impacto. Candidatos a avaliar em atividade específica: notificações Windows, UI Automation, logs e metadados de arquivos; caches IndexedDB/LevelDB não têm conteúdo ou viabilidade comprovados. Alteração de arquivo não representa mensagem. Microsoft Graph e Teams Custom App são possibilidades futuras. Não acessar conteúdo real sem autorização, nem usar técnica que altere estado ou contorne controles. Segurança e autorização eliminatórias; pesos candidatos de seleção: segurança 25%, cobertura 25%, hardware 20%, integridade 15%, latência 10%, manutenção 5%.

## Semântica

Teams: chat individual/grupo/canal, menção formal, episódio e mensagem inteira. Outlook futuro: destinatário direto/cópia, conversa de e-mail, texto novo distinguível de assinatura/histórico. Estar em cópia não comprova demanda. Se separação do conteúdo for incerta, classificar inconclusivo. Não acessar anexos, caixas delegadas, PST/OST ou diagnosticar Outlook na PoC. Não pressupor equivalência de interfaces entre clássico e novo Outlook.

Relatórios, filtros, persistência, denominadores e indicadores separados por canal e modo. Não somar mensagens de chat e e-mails nem criar ranking multicanal. Testar extensibilidade com perfil fictício antes de implementar novo canal.

## Diretriz de integridade temporal

Diretriz temporal solicitada pelo responsável: cada adaptador identifica semântica do timestamp, formato, cultura, precisão, fuso/offset e origem (aplicativo versus SO) por capacidade verificável; nunca interpretar data ambígua pela cultura do processo ou assumir fuso do SO para timestamp do aplicativo sem evidência. Preferir timestamp estruturado com offset/UTC; preservar desconhecido se não resolvível; distinguir ocorrência, observação, processamento e horário de reunião, sem imputação silenciosa. Normalização interna ISO 8601 UTC; regra civil por fuso configurado, padrão Windows `E. South America Standard Time` / IANA `America/Sao_Paulo`; sem offset fixo. Testar locale divergente, data ambígua, precisão, virada de dia, horário de verão histórico e horário desconhecido. HTML exibe `dd/MM/yyyy HH:mm:ss` (24h), horário de São Paulo explicitado; exemplo 02/12/2026 14:35:08. Ordenar/filtrar por timestamp UTC, não string de apresentação; intervalos de datas civis convertidos em janelas semiabertas. Não alterar contratos v1 ou coletar aplicativos reais nesta etapa.
