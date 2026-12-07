# ALT-04B — prova de exportação explícita do Novo Outlook

## Viabilidade verificada

Microsoft confirma que o Novo Outlook conserva cópias offline de e-mails, compromissos e contatos, mas essa documentação não estabelece uma API local externa suportada ou integridade/cobertura de cache. A ação oficial Salvar como permite exportar manualmente uma mensagem. Add-ins por eventos têm implantação administrativa, dependência de conexão e escopo de leitura/composição; não equivalem a observador passivo de chegada de todas as mensagens. Novo Outlook possui exportação PST recente, mas suporte e requisitos variam; PST não representa fluxo contínuo e não será interpretado diretamente. Agenda do novo cliente permanece sem rota local incremental qualificada. Não publicar calendários nem examinar cache. Teams segue sem prova local.

Referências verificadas em 07/12/2026:
- https://support.microsoft.com/pt-br/outlook/getstarted/how-to-work-offline-in-outlook-for-windows
- https://support.microsoft.com/en-us/outlook/mail/save-an-outlook-message-as-a-eml-file-a-pdf-file-or-as-a-draft
- https://learn.microsoft.com/en-us/office/dev/add-ins/develop/event-based-activation
- https://support.microsoft.com/pt-br/outlook/open-and-find-items-in-an-outlook-data-file-pst

## Entrega executável

TFI.Source.OutlookExportLab: parser restrito de EML/MIME e prova sanitizada, em Node (já disponível em desenvolvimento). Lê exatamente um arquivo tfi-lab.eml, em diretório tfi-outlook-export-<guid N> imediatamente sob TEMP resolvido, explicitamente informado e com flag de laboratório fictício. Sem rede, COM, abertura de Outlook, enumeração de pastas ou escrita na origem. Limite 4 MiB; rejeita redirecionamentos/hardlink observáveis, mudanças observáveis durante leitura e estrutura ambígua. Não é sandbox contra corrida maliciosa ou garantia de que dados são fictícios. Operador deve usar conta/ambiente exclusivamente fictício. Não acessar emails reais nem cache.

Suporta texto simples, MIME multipart mixed/alternative/related com uma única parte text/plain não anexada, UTF-8, ASCII, Latin1, Windows-1252, base64, quoted-printable e assunto RFC2047 simples. Limites 32 partes, profundidade 4, texto 64 KiB; ignora HTML e anexos, não renderiza, não executa conteúdo, não interpreta agenda anexa, recusa MIME ambíguo/incompatível. Confirma marcador TFI-LAB- no assunto e TFI-LAB-BODY no corpo; saída apenas estado, marcadores booleanos, presença sintática Message-ID e offset explícito no Date, contagens. Não imprime conteúdo, caminho, IDs ou hashes de mensagem. Não converte Data em ocorrência canônica nem infere direção, revisão, identidade lógica ou ausência. Exportação manual não prova monitoramento passivo ou capacidade real do cliente. Sem checkpoint real, persistência, supervisor, integração analítica ou modificação dos contratos vigentes.

Engenharia: TFI_EML_LAB_OK checks=24 em V8 sobre o parser e testes candidatos com assert simulado. Sintaxe V8 do CLI; filesystem Windows e aquisição exportada ainda não executados. ALT-04A: 100 verificações JS preservadas. Gate único Test-TfiWaveAlt04.ps1, apenas candidato acumulado (não repetir ALT-001/7E.3), parser focal, build de dois HTMLs, novos JS, novos inspectores/seleção, inventário e hash; fase EML opcional. Não executa OOM; não exige Outlook clássico. O gate também usa Chrome local em perfil exclusivo, preservando teardown existente; testa apenas nova Central, vínculo por hash, invalidação, exportação Blob, campo Outlook, validação Graph e reflow, sem repetir suites visuais anteriores. Execução Chrome/Windows e aceite visual seguem pendentes.

## Validação pessoal mínima

Em uma conta exclusiva fictícia previamente autorizada, usar mensagem fictícia existente, assunto TFI-LAB-Exemplo e corpo TFI-LAB-BODY; ação oficial Salvar como para arquivo EML em diretório dedicado, sem enviar mensagens a terceiros. Se houver apenas MSG/HTML ou nenhum texto simples, registrar limitação, sem alterar proteção ou improvisar. Nenhum arquivo corporativo. Rodar gate fixado com -LabEmlPath <caminho EML> -AuthorizedFictionalLab. Sem arquivo, valida apenas código/seleção e metadados de instalação. O gate cria evidência própria sob TEMP; compartilhar apenas marcadores e prova sanitizada. REAL-02 NO-GO. Main preservada.

## ALT-04C — fechamento de engenharia

Ajuste responsivo isolado (hashes longos), gate Chrome focal incorporado ao mesmo executor. Reproduções de ambos os builds --verify em V8 com filesystem/hash simulados sobre blobs remotos confirmaram igualdade literal antes deste ajuste; o build da nova página deverá ser reconferido no candidato final. Nenhum navegador ou PowerShell foi executado neste ambiente. Não afirmar homologação. Não houve acesso a Outlook ou Teams, instalação, rede de aquisição, alteração de banco ou fallback de cliente.
