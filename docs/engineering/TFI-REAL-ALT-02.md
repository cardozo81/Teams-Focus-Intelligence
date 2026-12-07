# ALT-02 — Outlook clássico: candidato de aquisição nativa restrita ao laboratório

## Situação e prioridade

Base 3666a31b22471b76c7ddebb6012c24442de532ed. #22 P0; ALT-001 e 7E.3 preservados. REAL-02 Graph NO-GO. Não há autorização de coleta corporativa. Esta entrega implementa uma interface COM real (não um feed simulado), mas só admite um PST fictício criado e selecionado manualmente em ambiente pessoal de laboratório. Não é homologação de fonte operacional.

## Matriz de viabilidade

| Superfície | Interface | Disposição |
|---|---|---|
| Teams Mensagens | Graph/Teams Export oficiais; cache local sem contrato comprovado | Local não comprovada; Graph dependente de autorização |
| Outlook E-mail clássico | Outlook Object Model (OOM) | Parcialmente viável documentalmente; candidato nativo, gate pendente |
| Outlook Agenda clássico | OOM AppointmentItem | Parcialmente viável documentalmente; candidato nativo, gate pendente |
| Outlook novo | Web add-ins/Graph; não presumir COM/OOM do clássico | Local contínua não comprovada |
| Teams Agenda | Integração Teams/Exchange, potencial calendário compartilhado | Associação física e identidade não comprovadas; não duplicar |
 
Referências oficiais consultadas em 07/12/2026:
- https://learn.microsoft.com/en-us/office/client-developer/outlook/selecting-an-api-or-technology-for-developing-solutions-for-outlook
- https://learn.microsoft.com/en-us/office/vba/api/outlook.store.filepath
- https://learn.microsoft.com/en-us/office/vba/outlook/how-to/security/protected-properties-and-methods
- https://learn.microsoft.com/en-us/office/vba/outlook/how-to/items-folders-and-stores/working-with-entryids-and-storeids
- https://learn.microsoft.com/en-us/office/vba/api/outlook.appointmentitem.globalappointmentid
- https://learn.microsoft.com/en-us/office/vba/api/outlook.items.includerecurrences
- https://learn.microsoft.com/en-us/office/vba/api/outlook.items.itemadd
- https://learn.microsoft.com/en-us/office/vba/api/outlook.items.itemremove
- https://learn.microsoft.com/deployoffice/outlook/get-started/migrate-com-to-web-addins
- https://learn.microsoft.com/en-us/troubleshoot/exchange/send-emails/ews-not-support-access-teams-data
- https://learn.microsoft.com/en-us/troubleshoot/microsoftteams/exchange-integration/teams-exchange-interaction-issue

## Entrega executável

Módulo TFI.Source.OutlookClassicLab 0.1.0, sem dependência nova: conexão somente com Outlook já aberto via GetActiveObject, STA Windows PowerShell 5.1 x64 não elevado; usa pasta ativa explicitamente escolhida, verifica PST de laboratório em diretório dedicado sob TEMP, sem reparse observável, store não Exchange, nome e tipo de pasta. Recusa itens sem prefixo TFI-LAB-. Não abre cliente, não enumera contas, não lê arquivos PST diretamente, não chama Save/Send/Move/Delete/Logon e não altera políticas. A validação de caminho não é sandbox contra corridas ou garantia de que conteúdo é fictício: depende também de perfil de laboratório exclusivo e confirmação do operador.

Snapshot até 100 itens, projeção até 4 MiB, comparação por identidade local (store + EntryID) e fingerprint. Identidade de pasta e superfície vinculadas; mudança da opção Body invalida comparação. Falha não emite delta. Ausência vira NotObserved, jamais tombstone. Comparação detecta diferenças entre amostras, não todas as revisões entre elas; movimentação entre stores pode mudar EntryID. Count inicial/final detecta parte das mutações, não atomicidade. Sem checkpoint, sem persistência, sem monitoramento contínuo. Não há garantia de latência máxima em chamadas COM.

E-mail: assunto, ConversationID, estado Sent, horários locais sem imputação de UTC, modificação local; direção Unknown; Body opcional com autorização explícita de laboratório, sem leitura de destinatários/remetentes/endereços ou anexos. Body é protegido pelo Object Model Guard: não contornar prompts, não confirmar acesso inesperado, interromper manualmente se ocorrer; o gate padrão não lê Body. Opção -ReadLabBody exige marcador fictício TFI-LAB-BODY no corpo de pelo menos um e-mail do laboratório e prova acesso textual sem imprimir conteúdo. Sent não determina direção. Datas de rascunho podem conter valores sentinela; não transformar em ocorrência canônica.

Agenda: GlobalAppointmentID hash, StartUTC/EndUTC, duração, recorrência, estado de reunião/ocupação, dia inteiro. Não expande séries nem resolve exceções/participantes; não usar para calcular ocupação real. Hash global é evidência candidata, não prova de equivalência Teams. Nenhuma classificação, relatório ou ingestão no SQLite; SourceMode LocalLab jamais é rotulado Synthetic.

## Gate focal pessoal (único script)

Pré-condição: perfil Outlook clássico pessoal exclusivo, sem conta corporativa ou dados reais; aprovação para laboratório. Se indisponível, não instalar nem modificar políticas. Criar manualmente pasta temporária com nome tfi-outlook-alt- seguido de GUID de 32 hexadecimais minúsculos. No Outlook, criar manualmente PST novo tfi-lab.pst nessa pasta, com duas subpastas TFI-LAB-MAIL (e-mails) e TFI-LAB-CALENDAR (calendário). Criar manualmente pelo menos um item fictício salvo em cada uma, assunto iniciando TFI-LAB-; não enviar e-mails nem convidar pessoas. Não reutilizar PST existente. O gate solicita seleção manual de cada pasta, lê duas amostras consecutivas e imprime apenas contagem, estado, tempo e indicação booleana de leitura textual. Para qualificar a rota textual, inclua manualmente TFI-LAB-BODY no corpo de um e-mail fictício e use -ReadLabBody. Para agenda, inclua compromisso de duração positiva. Se surgir aviso de segurança, negar/interromper, sem alterar proteções. Executar em sessão limpa PowerShell Desktop -STA não elevada com checkout fixado e limpo.

tests/engineering/Test-TfiOutlookClassicLab.ps1 -ExpectedSha <SHA> -ExpectedTree <TREE> -LabPstPath <PST> -AuthorizedFictionalLab [-ReadLabBody]

Sem LabPstPath executa só parser, BOM e contrastes novos, sem COM. Não repetir ALT-001 nem 7E.3. Evidências a compartilhar: somente TFI_ALT02_ENV, TFI_ALT02_CHECK, TFI_ALT02_NATIVE, TFI_ALT02_GATE_OK (ou código de falha), sem caminho, IDs ou conteúdo. Nenhuma execução Windows ocorreu na criação deste candidato.

## Próxima fronteira, condicionada à evidência

A porta Collection/SourcePort e Get-TfiOutlookBatch/Get-TfiCalendarBatch continuam com contratos vigentes sintéticos; integração real exige contrato versionado de origem e identidade, timestamps/recorrência, autorização, cursor pós-commit e limites. Eventos OOM podem perder notificações em lote; combinar aviso incremental e reconciliação limitada por janela/identidade; não executar OOM em runspaces de aquisição paralela sem arquitetura compatível com STA. Não transformar snapshot limitado em delta confiável ou expandir limites. ALT-03/04 e Central dependem da qualificação da fonte; catálogo conceitual de campos e hints ALT-001 permanece. Não alterar bundles, persistência ou motores neste candidato. Não encerrar issues.
