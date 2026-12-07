# TFI · Revisão de interface multicanal

## Onda 7B — atuação, temas e qualidade analítica (06/12/2026)

Painel aditivo de atuação e coexistência no Panorama, sem criar uma navegação adicional. Seis controles locais com helpers, cinco cartões e onze tabelas paginadas; reutiliza tokens visuais da baseline. Diferencia temas Outlook candidatos de famílias de classificação Teams, e coexistência de vínculo causal. 17 contrastes DOM simulado; Chrome/Windows e aceite visual pendentes. [Registro](TFI-WAVE-07B.md).

## Onda 7A — encerramento do gate técnico humano (06/12/2026)

Gate residual aprovado pelo responsável em Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64, SHA `cf536b317a74e403d9b8e5cf18844ffa3a560a88`, árvore `5ce72782fbdac1d6b95d5fc830cfe6aef2fddbe3`. Build e 85 contrastes Node (175 instâncias estruturadas) preservados da base `4221efc22503f3e20e0e2e79adc60137378a9609`; hashes dos dois bundles conferidos. Chrome: 77 verificações, CSP ok, zero erros JS, zero HTTP, Enter abriu e Space fechou, processo exit 0 e perfil removido. Inspect: quatro pacotes aprovados, versões 1.0/1.1. `TFI_7A_GATE_OK`, exit residual 0. Total de contrastes reportados nas três etapas: 166 (85+77+4), não são casos de negócio distintos. Não repetir gates inalterados. Aceite técnico no perímetro sintético; aceite visual humano, download físico e clipboard real não comprovados. #21 permanece aberta para disposição de aceite; tarefas prospectivas e fontes reais não autorizadas. REAL-02 NO-GO.

## Central de Configurações TFI — candidato 7A

A central é uma interface offline separada do relatório, reutiliza tokens da baseline, 13 áreas de navegação, rascunho único, 20 blocos estruturados e 98 definições configuráveis. Os dados de estado do relatório continuam observacionais; a central opera sobre plano declarado e evidências explicitamente importadas, nunca estado conectado inferido. [Manual e gate](TFI-WAVE-07A-CENTRAL.md).

## Escopo aprovado e evidências de origem

A revisão parte do candidato da Onda 5 `01599dd1123ec30ad39ae6ae29e90534a6617dfb`, árvore `4ca7fdbf574a1b896534738d87b073bce83706d5`. A execução humana de 05/12/2026 aprovou 45 verificações. Os marcadores `WAVE05_RESULT`, `WAVE05_OK`, `RELATORIO_ACEITE` e `EXIT GATE: 0` foram recuperados da saída enviada pelo responsável. O trecho e os arquivos do laboratório não continham `WAVE05_ENV`. O procedimento indicava Windows PowerShell Desktop 5.1 x64, mas a identidade completa do ambiente humano permanece ausente do log disponível.

O HTML humano original tem SHA-256 `4b588f016e02022d57d33d52cb7b0fe96b4018d5b5b0340cf43fadba60fe6cc8`. A publicação da revisão usa a base aprovada aberta em modo somente leitura e o publicador normal de reporting, com `multichannel-ux.html` como nome de saída. O relatório original conserva os mesmos bytes. Nenhuma aquisição foi iniciada. O gate integrado histórico foi preservado.

## Arquitetura de informação

O produto é Teams Focus Intelligence — TFI. Teams Mensagens, Outlook E-mail, Teams Agenda e Outlook Agenda são canais. Comunicação, ocupação e confiabilidade são domínios. A visão executiva apresenta resultados por unidade e período de origem. A agenda compartilhada aplica a reconciliação do domínio canônico. O painel mantém a agenda separada das contagens de mensagens.

| Área | Visões e capacidades | Escopo de interação |
|---|---|---|
| Visão executiva | Panorama do TFI e os componentes existentes de análise executiva do Teams | Total de cada domínio na publicação. Os filtros abaixo do panorama pertencem à análise de mensagens do Teams. |
| Comunicação | Análise detalhada, E-mails do Outlook, Grupos e canais, Atenção e alertas e Histórico e períodos | Teams mantém período, subtipo, grupo, direção, categoria, prioridade e configuração. Outlook usa revisão observada, versão de classificação, direção, pasta, vínculo, prioridade, atenção e natureza da notificação. |
| Agenda | Agenda e ocupação | Dia, semana, mês ou janela atuam sobre ocupação, tendência e lista. Categoria, resposta, organizador, proveniência e elegibilidade afetam somente a exploração de compromissos. O detalhamento da duração permanece recortado à janela da publicação. |
| Confiabilidade | Qualidade e governança, IA multicanal e IA no Teams | Controles de qualidade das regras e da cobertura do Teams, evidências simuladas com as próprias unidades e limites, e estado de avaliação do snapshot das mensagens do Teams. |
| Configurações | Operação e preferências, na visão de Operação já existente | Consulta de estado, atualização manual e atualização automática local. Operações sobre captura, classificação, provedores e cotas continuam no mecanismo de configuração correspondente. |
| Evolução e aceite | Evoluções previstas e Validação e aceite | Recursos futuros marcados como pendentes, checklist de revisão da sessão e decisão de aceite humano. |

As 13 visões compartilham a estrutura visual e a navegação de mensagens, com os mesmos tokens, tipografia, cartões, estados e controles. A visão executiva preserva os componentes originais do Teams. O relatório mapeia a referência de [UX e reporting](../design/baselines/TFI-UX-BASELINE-001/TFI-Diretriz-UX-Reporting.txt) para o menu, hierarquia, gráficos e controles existentes, e a [diretriz multicanal](../design/baselines/TFI-UX-BASELINE-001/TFI-Diretriz-Multicanal.txt) para identidade de produto, partições e escopo de canais. A [baseline](../design/baselines/TFI-UX-BASELINE-001/README.md) permanece íntegra, incluindo o protótipo com SHA-256 `af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938`.

## Reconciliação

| Domínio | Valores reconciliados com o SQLite e o HTML |
|---|---|
| Teams Mensagens | 8 observações, 7 entregas, 5 identidades, 7 revisões e 1 intenção simulada de alerta |
| Outlook E-mail | 58 observações, 55 entregas, 45 identidades, 52 revisões e 43 mensagens vigentes |
| Agenda | 34 observações, 33 entregas, 22 revisões e 9 notificações. Na janela de 07/12/2026 a 14/12/2026 com fim exclusivo, 840 minutos brutos, 810 únicos, 30 em conflito, 390 dentro e 420 fora da jornada. Cobertura parcial, com percentual e tempo livre não aferidos. |
| IA multicanal | 38 tentativas, 16 evidências validadas, 22 abstenções e 24 partições de avaliação. Outlook Agenda 9/8/1, Outlook E-mail 25/7/18, Teams Agenda 1/1/0 e Teams Mensagens 3/0/3, em tentativas/evidências/abstenções. Entre 16 decisões comparáveis no corpus do gate, zero divergências observadas. |

O Chrome valida os agregados no documento. Para a agenda, o contraste soma as linhas diárias antes de verificar o filtro de 07/12, que mostra 90 minutos únicos. O painel de IA usa os registros da configuração em uso no resumo. Os gráficos de distribuição de e-mails usam o total do recorte indicado e taxas de evidência em IA exibem os respectivos denominadores. Nenhum desses indicadores implica cobertura corporativa ou qualidade independente.

## Verificações e trilha

- PowerShell Desktop 5.1.26100.9818, quatro arquivos de script aprovados no parser. SQLite WindowsNative para leitura do laboratório e publicação real. O SHA-256 do HTML operacional validado é `bf9dcfde4862ea6c5be6628637ba88464385448302ce38f50375784a96dd1703`. A prévia é cópia de bytes da mesma saída.
- `node tests/engineering/Test-TfiMultichannelReporting.js <HTML> <Chrome>` exercita as 13 visões, as seis áreas, rotas e foco, teclado, recortes independentes, restauração de estado após F5, preferências, ausência de IDs duplicados, reflow a 390 px, CSP por hashes e ausência de requisições HTTP em um perfil isolado. O ensaio em Chrome 158.0.8127.108 retornou `TFI_UI_OK` e saída 0. Também passou com a visão multicanal sem dados e o relatório autônomo de mensagens com suas dez visões.
- Escopo do delta em reporting, ativos locais, documentação e teste focal. Engines determinísticos e de IA, persistência, contratos, migrações e gates aprovados ficam no baseline. As últimas versões dos dados sintéticos estão registradas na [Onda 5](TFI-WAVE-05.md).
- Issues de referência [#1](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/1), [#9](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/9), [#10](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/10), [#18](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/18) e [#19](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/19).

## Aceite visual

Em 05/12/2026, o responsável confirmou no chat: “aceite aprovado”. O registro se refere à revisão publicada em `db220bcdb65d2c75a090c56287c780860e86ce99`, árvore `115adfdcb3929e1b3cc42f753c7a3927b8a6ac13`, e ao HTML `multichannel-ux.html` de SHA-256 `bf9dcfde4862ea6c5be6628637ba88464385448302ce38f50375784a96dd1703`. O aceite se aplica à interface multicanal no laboratório sintético.

## Limites e próximo lote

O relatório é local e sintético. A validação de teclado e largura é focal. Uma avaliação específica com tecnologia assistiva permanece possível. As preferências pertencem à aba. A avaliação independente de qualidade semântica, a verificação com volumetria representativa e as integrações externas continuam pendentes. REAL-02 permanece NO-GO.

A [Onda 6B](TFI-WAVE-06B.md) evolui a mesma interface com grade e recálculo de ocupação. O aceite de db220bc se mantém registrado para a revisão anterior. A Agenda 6B tem seu próprio roteiro de aceite humano.
