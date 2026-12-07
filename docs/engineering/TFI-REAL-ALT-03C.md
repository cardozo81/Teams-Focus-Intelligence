# ALT-03C — seleção de família Outlook, candidato

Decisão expressa do responsável: contemplar Novo Outlook e Outlook clássico; preferência padrão Novo se ambos detectados; opção explícita Clássico. A Microsoft confirma coexistência dos clientes e ausência de OOM/MAPI no novo: https://support.microsoft.com/en-us/outlook/getstarted/run-new-outlook-and-classic-outlook-side-by-side e https://support.microsoft.com/en-us/outlook/getstarted/feature-comparison-between-new-outlook-and-classic-outlook . Web add-ins têm eventos limitados às superfícies documentadas: https://learn.microsoft.com/en-us/office/dev/add-ins/develop/event-based-activation .

## Comportamento

| Preferência | Inventário | Seleção |
|---|---|---|
| Auto | Novo presente (com ou sem clássico) | New |
| Auto | Novo não detectado, clássico presente | Classic |
| Auto | Novo desconhecido, clássico presente | Não selecionar até esclarecer inventário |
| Auto | Nenhum detectado | NoClientDetected |
| New | Qualquer | New; estado explícito de indisponibilidade se não detectado |
| Classic | Qualquer | Classic; estado explícito de indisponibilidade se não detectado |

Seleção compartilhada por Outlook E-mail e Outlook Agenda na estratégia Local. Não executar duas instâncias para a mesma origem por causa de coexistência. Graph e Synthetic continuam independentes da família de cliente. Não alterar aplicativo padrão Windows, não iniciar Outlook, não mudar para clássico por ausência de capacidade ou erro do novo. Uma troca explícita exige revisão futura da identidade, checkpoint e cobertura; não reprocessar histórico automaticamente. CanAcquire=false, Coverage=Unknown, nenhuma fonte operacional liberada.

## Entrega

- TFI.Source.OutlookClient: inventário de pacote Appx Microsoft.OutlookForWindows do usuário atual, processos da sessão e App Paths clássico com binário local existente. Não acessar perfis, cache, contas, credenciais ou conteúdo. ProgID isolado não é prova de instalação. Inventário por sinais, não detecção exaustiva de instalações não registradas; NotDetected não significa ausência absoluta. Erro de consulta é Unknown.
- config/outlook-client.example.json: política separada TFI.OutlookClient.Policy/1.0, Preference Auto/New/Classic. Não alterar aquisição 1.0, bundle operacional nem banco.
- Inspector ALT-03/04: parâmetros opcionais OutlookPolicyPath e ProbeOutlookEnvironment. Sem opções, mantém saída 1.0; com opção, saída 1.1 e seleção comum projetada somente nas rotas locais Outlook. Sem probe, nenhum inventário realizado. Helper hint_OutlookClientPreference no catálogo para futura Central.
- Gate Test-TfiOutlookClient.ps1: 27 combinações de inventário/preferência e contrastes de estado, execução sem Outlook. Não executado no ambiente Windows; gate preparado.

## Uso futuro no candidato

src/operational/Inspect-TfiAcquisition.ps1 -ConfigurationPath config/acquisition.example.json -OutlookPolicyPath config/outlook-client.example.json -ProbeOutlookEnvironment

A operação somente inspeciona; não coleta. Para optar por clássico, usar cópia privada da política com Preference Classic. Central HTML ainda não vinculada. A rota OOM de laboratório está preservada para clássico; a rota local do novo permanece não comprovada (exportação explícita não equivale a monitoramento). O incremento de prova EML iniciado antes da interrupção não foi confirmado no GitHub e não é declarado entregue. REAL-02 Graph NO-GO. Main preservada, validações anteriores não repetidas.
