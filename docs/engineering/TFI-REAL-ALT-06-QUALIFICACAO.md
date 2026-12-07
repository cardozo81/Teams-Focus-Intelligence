# ALT-06 — decisão de viabilidade e protocolo de liberação de fontes

Data: 07/12/2026. Base funcional publicada: `b741b1a98792986d6725a3b06241730b3bf4ea01`, árvore `5ed680f8b4ca48f667ecdbc6c4cdf5225b26744f`. ALT-04/05 aprovadas nos perímetros declarados, sem nova execução nativa. A aprovação técnica sintética não autoriza acesso operacional. REAL-02 Graph NO-GO.

## A — Outlook clássico: suspensão ambiental, não rejeição da tecnologia

Candidato isolado `aa20fe81f0d05c88ccf68ccb27c145dc6a04c377`, árvore `6ae0a7d9bdd003cc72beed46dfde2bedd500b5bd`, um commit à frente da base, somente documentação e gate clássico. Não publicar o candidato sem gate. Evidência humana: executável clássico localizado, tentativa /PIM abriu Outlook com conta já configurada; observado somente processo olk na listagem, GetActiveObject falhou com MK_E_UNAVAILABLE (0x800401E3); PST dedicado inexistente. Não houve amostra fictícia nem execução do gate. Redirecionamento para Novo Outlook é hipótese compatível, não causa comprovada.

A Microsoft documenta a opção **Usar o Outlook clássico desta vez**, na alternância do Novo Outlook, para abrir o clássico sem abandonar a preferência pelo novo. Documenta também /PIM para perfil clássico sem conta. A primeira opção não garante a constituição de perfil isolado; não acessar conta existente. Suspender ALT-06A até existir sessão clássica e perfil exclusivamente fictício constituído voluntariamente em máquina pessoal. Se a opção não estiver presente ou abrir conta existente, interromper; não alterar registro, padrão Windows, contas, políticas ou instalações. Não repetir inventário, criação de diretório ou tentativa COM anterior por rotina. Retomar somente o gate já preparado, depois de laboratório seguro confirmado e conferência de SHA/árvore. Não alterar o adaptador ALT-02, nem preferência Auto=New.

## B/C/D — matriz de viabilidade por rota

| Rota | Criação | Revisão/remoção | Limites e decisão |
|---|---|---|---|
| Novo Outlook OOM/MAPI | Não suportado | Não suportado | Microsoft distingue explicitamente as famílias. Não implementar COM para New. |
| Novo Outlook Web Add-ins | Eventos de composição/leitura em contextos documentados | Eventos do item/contexto, não feed integral | Não localizado contrato de observação passiva global de caixa e calendário. Exige implantação/autorização própria. |
| Novo Outlook offline/PST/EML | Armazenamento e exportações oferecidos pelo cliente conforme versão | Sem fluxo de mudanças externo comprovado | Exportação explícita não é monitoramento contínuo; não ler cache. |
| Outlook clássico OOM | Documentado, laboratório candidato | Amostragem e eventos com restrições; ausência não prova exclusão | Suspenso por ambiente, não qualificado; gate de cinco amostras não basta para garantia de continuidade. |
| Teams desktop local | Não comprovado | Não comprovado | UI, notificações e cache não constituem interface completa documentada. |
| Graph Outlook | Delta de mensagens por pasta | Revisões e removidos da coleção | Exige autorização; remoção de pasta pode ser movimento. REAL-02 NO-GO. |
| Graph Teams | Notificações por chat/canal, conforme permissão | Criação, alteração e exclusão documentadas | Exige autorização, renovação de assinatura e reconciliação; RSC não concede acesso global. REAL-02 NO-GO. |
| Graph calendário | Delta em janela calendarView | Inclui ocorrências e exceções; retirada da janela não é exclusão global | Rota documentada, não qualificada. REAL-02 NO-GO. |
| Workflows/Power Automate Teams | Gatilhos de chegada em chats e canais | Gatilho de nova mensagem em chat/canal não dispara em edição; gatilho de canal raiz não cobre respostas | Parcial. Não afirmar cobertura integral; reconciliar somente com leitura autorizada demonstrada. |
| Power Automate Office 365 Outlook | When a new email arrives (V3) | Não comprova cobertura de revisão/exclusão de caixa | Parcial por pasta; movimentação e filtros podem causar lacunas. |
| Power Automate Office 365 Outlook agenda | When an event is added, updated or deleted (V3) | Ações documentadas, mas repetição e janela afetam interpretação | Candidato institucional prioritário de agenda; nenhuma execução autorizada. |

Rota institucional por conectores gerenciados pode dispensar aplicativo Entra próprio do TFI, não autenticação/autorização do serviço. Licença e políticas do tenant precisam ser verificadas pela TI. Não é rota local/offline, não é fallback para Graph negado. Power Automate File System exige gateway local; não confundir com gravação direta no computador a partir de fluxo cloud. Nenhum endpoint, gateway, fluxo ou conector foi criado. Conectores possuem limites de volume, throttling e atrasos; não assumir SLA, entrega exatamente uma vez ou replay ilimitado. A documentação de Outlook alerta para disparos de agenda por ocorrência, atualizações internas Exchange, atrasos raros de até uma hora e classificação Deleted fora da janela. Tratar esses casos como riscos de cobertura e não como cancelamentos comprovados.

### Referências oficiais consultadas

- [Alternância para Outlook clássico](https://support.microsoft.com/pt-br/outlook/toggle-out-of-the-new-outlook-for-windows)
- [Perfil clássico sem conta](https://support.microsoft.com/pt-br/outlook/use-outlook-without-an-email-account)
- [Comparação de recursos Outlook](https://support.microsoft.com/en-us/outlook/getstarted/feature-comparison-between-new-outlook-and-classic-outlook)
- [Eventos Office Add-ins](https://learn.microsoft.com/en-us/office/dev/add-ins/develop/event-based-activation)
- [Release notes Novo Outlook](https://learn.microsoft.com/en-us/officeupdates/release-notes-outlook-new)
- [Teams connector](https://learn.microsoft.com/en-us/connectors/teams/)
- [Office 365 Outlook connector](https://learn.microsoft.com/en-us/connectors/office365/)
- [File System connector](https://learn.microsoft.com/en-us/connectors/filesystem/)
- [Licenciamento Power Automate](https://learn.microsoft.com/en-us/power-platform/admin/power-automate-licensing/types)
- [Políticas de dados DLP](https://learn.microsoft.com/en-us/power-platform/admin/wp-data-loss-prevention)
- [Teams change notifications](https://learn.microsoft.com/en-us/graph/teams-changenotifications-chatmessage)
- [Delta mensagens](https://learn.microsoft.com/en-us/graph/delta-query-messages)
- [Delta calendário](https://learn.microsoft.com/en-us/graph/delta-query-events)
- [IDs imutáveis Outlook](https://learn.microsoft.com/en-us/graph/outlook-immutable-id)
- [Interação Teams/Exchange](https://learn.microsoft.com/pt-br/microsoftteams/exchange-teams-interact)

## E — identidade física e ocupação

Teams Agenda e Outlook Agenda podem representar o mesmo calendário Exchange, mas isso não é regra universal. No piloto, confirmar escopo autorizado de mailbox/calendário e correspondência das duas superfícies por identificadores de origem verificáveis, não assunto, horário ou link de reunião isoladamente. Identificador imutável Graph é estável enquanto o item permanece na mesma mailbox; não usar como chave global sem namespace. Manter identidade de item, série, ocorrência/exceção, revisão e notificação distintas; conferir comportamento do identificador iCalUId/GlobalAppointmentID por interface e tipo antes de correlacionar. Não equiparar identificadores de conectores distintos por igualdade textual. Uma representação de agenda adicional é evidência da mesma origem quando o vínculo for comprovado; convite é mensagem, não ocorrência adicional. Em caso de vínculo inconclusivo não apresentar ocupação combinada como medida exata. Preservar partições, cobertura e conflitos; união temporal somente sobre eventos comparáveis segundo motor CAL existente. Alteração de horário substitui revisão vigente sem destruir histórico. Cancelamento explícito, remoção confirmada, saída de janela e ausência de amostra são estados diferentes.

## F/G/H/I — fronteiras existentes e condição de implementação

Reusar portas Collection/SourcePort, Get-TfiOutlookBatch e Get-TfiCalendarBatch conforme contrato realmente qualificado; ALT-001 e ALT-05 não admitem dados reais sob rótulo Synthetic. O cursor é confirmado somente após commit durável no escritor SQLite único; posição por origem física e escopo, sem reaproveitar checkpoint de modo/identidade diferentes. Não criar novo banco ou migração. Uma notificação do provedor não é por si só checkpoint confiável; provar replay/reconciliação e parada segura antes de integração.

A inspeção existente src/operational/Inspect-TfiAcquisition.ps1 separa ConfigurationState, Qualification, Authorization, Availability e Coverage, preservando CanAcquire=false, OperationalReady=false e FallbackOnDenied=false. Seleção e inventário Outlook são independentes da prova de fonte. Manter Central e hints homologados, sem novo modo de configuração ou alteração de layout antes de qualificar rota. Quando houver prova, acrescentar estado e evidência por superfície: última confirmação de aquisição e atraso medido, fronteira confirmada, lacuna, recuperação, janela e impacto na validade do indicador. Ausência de observação não vira zero; manter último estoque confirmado com atualidade/cobertura explícitas. Limitar polling, lotes, memória e retries; aplicar backoff e não reconstruir histórico a cada evento. Provar recuperação de processo, indisponibilidade isolada, revogação e retorno sem perda/duplicação. Nenhuma implementação operacional autorizada pelo presente parecer.

## J/K — sequência de liberação seletiva

1. Autorização institucional escrita para a rota e ambiente específicos; não utilizar conta pessoal real como substituto. Para clássico, ambiente fictício exclusivo e gate A já preparado.
2. Prova de interface em recursos fictícios com referência independente (registro de ocorrências criado manualmente pelo operador autorizado). Sem dados reais, sem escrita nos clientes pelo TFI. Delimitar superfícies, pastas, chats/canais, janelas, direitos e identidades.
3. Provar capacidade por operação e escopo, não só uma conexão bem-sucedida. Qualquer operação não observável fica explicitamente não suportada; não é aprovada por ausência de falha.
4. Somente após essa prova, contrato versionado de fonte e integração mínima, preservando corpus e blobs validados. Gate Windows seletivo único para novos deltas com SHA/árvore pinados, workspace isolado, PS5.1 x64 não elevado e banco novo.
5. Piloto real autorizado separado, com reconciliação de jornada, limites de recursos e latência acordados antes da execução. Aceite visual e semântico humano separado; revisão cega de classificação, cobertura e denominadores. Não repetir ALT-04/05 ou 7E.3 inalteradas.
6. ZIP somente se houver código novo apto à atividade autorizada; montagem e teste em ambiente pessoal, SHA-256, manifesto de arquivos, dependências mínimas, sem segredos/dados, rollback sem migrar banco. Nesta etapa não há novo executável a distribuir.

### Matriz de prova de fonte (não executada)

| Caso | Evidência exigida |
|---|---|
| Início prospectivo e corte | Fronteira inicial e janela, registro anterior não contado; registro na fronteira contado conforme política explícita |
| Chegada | Identidade e revisão, referência independente, confirmação durável e latência medida |
| Revisão/movimento | Identidade preservada quando documentado, mudança material identificada; sem falso cancelamento por movimento |
| Exclusão/cancelamento | Sinal explícito ou reconciliação comprovada; saída de janela e ausência não convertidas em exclusão global |
| Teams | Chat individual/grupo, raiz e resposta de canal, edição e exclusão; restrição de escopo identificada |
| E-mail | Pasta, mudança de pasta, duplicata, conteúdo mínimo autorizado, revisão e exclusão observáveis |
| Agenda | Instância única, série, exceção, alteração de duração, cancelamento, fuso, janela e vínculo Teams/Outlook |
| Entrega | Repetição, atraso, ordem invertida, falha antes/depois de commit, retomada com referência independente |
| Indisponibilidade | Fonte isolada, negativa sem fallback, fronteira não avança, indicadores não zerados |
| Recursos | CPU, memória, volume, fila, latência origem→persistência→relatório; sem inferir benchmark a partir de duração de gate |

O registro de evidência deve conter somente contagens esperadas/observadas, resultado por caso, janela, latências agregadas e códigos sanitizados, sem conteúdo, tokens, IDs de tenant/usuários ou caminhos privados no Git/ChatGPT. Sem perda silenciosa nem duplicação no perímetro declarado; qualquer lacuna não recuperável é bloqueante para alegação de cobertura integral. Limiares de produção ainda não acordados; não fabricar SLA.

## Solicitação institucional pronta para avaliação

Solicitar à TI autorização **apenas para prova de viabilidade em ambiente e recursos fictícios**, sem coleta corporativa real: (a) avaliar Graph com permissões mínimas de leitura por recurso, conforme política, e/ou (b) avaliar conectores gerenciados Microsoft Teams e Office 365 Outlook, sem aplicativo Entra próprio do TFI se a configuração oficial permitir. Para (b), confirmar licenciamento, ambiente Power Platform, identidade autorizada, DLP, retenção, logs de execução, limites e destino institucional aprovado. Caso haja transporte até o TFI local, TI deve aprovar canal, autenticação, armazenamento, acesso, criptografia, expurgo, recuperação e eventual gateway gerenciado; nenhuma instalação ou endpoint por iniciativa do TFI. Pedir resposta por rota: permitida em laboratório / negada / exige condições adicionais; escopos, responsável, limites, validade e critérios de encerramento. Proibir envio, alterações de itens, leitura de cache protegido, extração de credenciais, envio de conteúdo a terceiros e uso de dados reais. Autorização de piloto operacional, se desejado, será outra decisão. Se ambas as rotas institucionais forem negadas, declarar limitação de cobertura real do produto; não contornar.

## Resultado desta etapa

ALT-06A suspensa por ambiente; B/C concluídas como parecer documental, sem qualificação real; D avaliada documentalmente, aguardando TI; E regra e prova definidas, vínculo real pendente; F/G/H/I bloqueadas para integração operacional até interface/autorizações comprovadas; J não justificada sem delta executável; K protocolo preparado, homologação real bloqueada. Não ampliar infraestrutura sintética para simular entrega. Não fechar #1/#9/#12/#18/#19/#20/#21/#22 pelos gates de laboratório; #10 já encerrada com ressalvas, aceite residual de novos relatórios distinto. Nenhum código, contrato de runtime, pacote, banco ou configuração efetiva modificado; nenhuma nova execução nativa.
