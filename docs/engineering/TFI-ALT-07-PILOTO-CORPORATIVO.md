# ALT-07 — liberação experimental corporativa: primeira prova de fonte

07/12/2026. Mandato: priorizar uso experimental em estação corporativa, sem ampliar escopo institucional por pré-aprovação de engenharia. Base main `98c1e407a053bf924719c4fc8c3d232c0d5a87da`, árvore `aa24db7b2cd2acbc9903b81638f91d4bc9d156c5`. ALT-05 e ALT-06 preservadas. REAL-02 NO-GO até provisionamento e verificação do escopo. A referência é a evidência específica da issue #20, não apenas o parecer genérico de viabilidade ALT-06.

## 1. Recuperação da evidência — não repetir

Em 04/12 o operador informou autorização institucional para o ensaio Graph controlado com SDK portátil 2.41.2 e chat fictício. A autorização foi registrada em 76a13d11383662c552c3ffa8c410fb48487c9377; seu alcance não foi verificado independentemente. Depois, informou que o aplicativo Entra ainda não existia e a conta não tinha acesso à área de registros. [Impedimento](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/20#issuecomment-7418610175). Não há evidência de provisionamento posterior. Não equivale a negativa formal de Graph. Não solicitar nova instalação, inventário, NuGet, importação SDK ou regressão M9 para resolver essa dependência.

| Evidência | Situação |
|---|---|
| ZIP TFI-REAL-02-TESTE-PORTATIL-Graph-2.41.2.zip | SHA-256 EC0CD8B0A9038C6D2B85282FDCBE9CE28C85B1F63F7224AEA3C1A1EE85DC4734; 66/66 arquivos extraídos conferidos pelo operador |
| Offline e preflight corporativos | 10/10, manifesto 65 entradas, SDK único 2.41.2 |
| Importação SDK pessoal e corporativa | PASS reportado sem autenticação |
| Tentativa Leitura | Interrompida antes de autenticar por versão vazia, não por falha do SDK |
| Aplicativo Entra | Não provisionado na última evidência |
| Chat fictício exclusivo/conta/IDs | Disponibilidade ainda não demonstrada |
| Demonstração sintética corporativa anterior | 37/37, fila zero, relatório disponível; não coletou mensagens reais |
| Prova real | Não executada |
| ALT-05 | 106 registros, 50 verificações; perímetro sintético pessoal, não nova prova na estação corporativa |

Não reconstruir o ZIP: usar o artefato já validado e guardado privadamente se intacto, no ambiente aprovado. Hash e resultados históricos são relato humano; os bytes do ZIP não foram recebidos pelo agente.

## 2. Rota A — destravar o Graph com uma única intervenção da TI

Solicitar ao administrador autorizado provisionamento do aplicativo de teste single-tenant para cliente desktop delegado, compatível com o SDK 2.41.2 existente, com consentimento prévio apenas de Chat.Read e escopos de identidade necessários. A TI deve confirmar a configuração de autenticação/redirect apropriada ao SDK e política de acesso condicional/MFA, sem desabilitar broker, controles ou ampliar permissões do operador. A documentação oficial do SDK indica URI de loopback http://localhost no registro de cliente público personalizado; aplicar apenas se adequado ao ambiente e fluxo aprovado. O comando existente usa Environment Global; se o tenant não pertencer a esse ambiente, interromper e requalificar. Não criar segredo, certificado ou permissão de aplicativo para esse ensaio delegado. Não reutilizar aplicativo de terceiros nem usar cliente genérico para contornar provisionamento.

Chat.Read delegado não é consentimento restrito tecnicamente a um único chat: a restrição do script é a URL do recurso e o isolamento da conta. Exigir conta de teste sem acesso a conversas reais, participante do chat fictício autorizado. A TI disponibiliza Client ID, Tenant ID e ID do chat somente ao operador por canal institucional; não devolver valores ao ChatGPT ou Git. Não enumerar chats de produção para descobrir um ID. Não solicitar privilégios de registro para o operador. Confirmar que a autorização de 04/12 continua vigente e abrange os mesmos bytes, estação, conta, recurso, autenticação, rede, tratamento e janela. Se faltar qualquer requisito, não executar.

Referências verificadas em 07/12: [autenticação SDK Graph](https://learn.microsoft.com/en-us/powershell/microsoftgraph/authentication-commands?view=graph-powershell-1.0), [registro desktop](https://learn.microsoft.com/en-us/entra/identity-platform/scenario-desktop-app-registration), [permissões para listar mensagens de chat](https://learn.microsoft.com/en-us/graph/api/chat-list-messages?view=graph-rest-1.0). A API v1.0 usa GET e permite até 50 por página; o candidato rejeita paginação, não prova cobertura além da página.

### Ensaio focal com pacote existente (condicional)

Somente após todos os requisitos acima, na pasta previamente validada do pacote, Windows PowerShell Desktop 5.1 x64 não elevado, sessão dedicada limpa:

```powershell
.\Executar-TFI.ps1 -Modo Leitura -Fonte Chat -Ciclos 12 -Intervalo 30 -Autorizado -RecursoExclusivoTeste
```

Informar 2.41.2 somente se a versão estiver aprovada; IDs localmente. A sessão não deve ter transcrição/log externo não autorizado. O wrapper valida manifesto/SDK e executa dez autotestes inerentes ao modo Leitura; não são nova solicitação de regressão. Não usar ExecutionPolicy Bypass ou Unblock-File, nem substituir SDK. A própria autenticação poderá ter efeitos do SDK/OS; verificar com TI. Se consentimento inesperado, conta incorreta, escopo adicional, paginação, negativa ou efeito indesejado, interromper, fechar sessão dedicada e registrar somente o estado sanitizado. Não tentar outra rota automaticamente.

O candidato imprime TFI_REAL02_PRONTO quando há baseline. Somente a partir desse marcador, realizar operações manuais no chat exclusivo com conta de teste, nunca via TFI. Manter total abaixo de 50. Reservar ciclos suficientes entre operações e conferir o retorno antes da seguinte; se a janela terminar antes, registrar INCONCLUSIVO, sem modificar tempo/eventos para fabricar PASS.

| Etapa | Referência manual | Evidência candidata |
|---|---|---|
| A1 | Baseline fictícia existente | PRONTO e contagem coerente; não tratar estoque como chegada |
| A2 | Criar uma mensagem fictícia | Novas=1, NovasComCorpo=1, latência válida |
| A3 | Manter sem alteração | Repetidas; Novas=0, sem edição/exclusão indevida |
| A4 | Editar a mesma mensagem | EdicoesObservadas=1, sem nova identidade |
| A5 | Criar mensagem fictícia com menção autorizada | Novas=1 e NovasComMencao=1; não expor identidade |
| A6 | Excluir somente a primeira mensagem fictícia | ExclusoesObservadas=1 se o sinal explícito for observado; Ausentes não é exclusão e interrompe a prova |
| A7 | Encerrar | EXECUCAO_CONCLUIDA sem ENCERRAMENTO_INCONCLUSIVO; verificar ausência de interferência TFI |

Acompanhar a operação em referência independente privada: ação, hora, ciclo e contagem esperada. A saída POLL tem contagens, não prova por si identidade individual; executar uma ação por vez e reconciliar referência. Se edição/exclusão não forem comprovadas, registrar a capacidade como parcial ou inconclusiva. Não tratar desaparecimento da página como cancelamento/exclusão global. A prova usa instantâneos e não retém corpo, não prova todos os eventos intermediários ou entrega durável. LatênciaMaxMs é idade desde criação no instante de observação, não latência de processamento analítico. O script não integra os motores, não grava SQLite, não produz relatório ocupacional. O marcador final não é homologação nem código de saída suficiente para aceite. Resultado operacional continua condicionado a revisão de evidências.

## 3. Rota B — alternativa institucional se TI não provisionar A

Somente mediante autorização distinta, em ambiente Power Platform e recursos exclusivamente fictícios aprovados: usar conectores gerenciados Microsoft sem exigir app Entra próprio do TFI. Não criar fluxo no tenant produtivo com conta de trabalho real; não considerar permissão da UI como autorização. Não criar endpoint, gateway, armazenamento compartilhado ou transporte externo nesta prova.

Escolher **uma** superfície primeiro. Para Teams, selecionar gatilho de novo item em chat especificado. Para Outlook e-mail, selecionar chegada em pasta exclusiva fictícia. Para agenda, selecionar calendário exclusivo fictício com gatilho de adição/atualização/exclusão e janela explícita. Construir fluxo mínimo com apenas gatilho e ação Compose de constante não sensível (não encaminhar conteúdo, não enviar notificações, não escrever nos clientes). TI precisa aprovar até mesmo o histórico de execução, payload do gatilho, retenção, identidade da conexão, DLP, licença e acesso aos logs; habilitar controles de proteção de inputs/outputs conforme política. Ação Compose constante não impede retenção do corpo pelo gatilho. Se o ambiente não puder restringir dados a recursos fictícios, não criar o fluxo. Confirmar eventual limitação de configuração dos gatilhos antes de selecionar conta.

| Caso | Prova manual autorizada |
|---|---|
| B1 Teams chat | Nova mensagem, edição, exclusão, repetição; medir só capacidades observáveis; edição pode não disparar |
| B2 Teams canal (se aprovado) | Raiz e resposta separadas; gatilho de raiz não cobre replies |
| B3 Outlook e-mail | Chegada em pasta, movimento, duplicata, edição/exclusão; não alegar suporte ausente |
| B4 Agenda | Criação, revisão de duração, exclusão, recorrência, saída da janela; Deleted pode representar saída de janela |
| B5 Cobertura e segurança | Contagem esperada vs histórico autorizado, latência, ausência de envio/escrita; parar/desativar fluxo pelo operador ao fim conforme política |

O histórico serve apenas como referência de disparo no laboratório, não fonte de transporte autorizada para o TFI. Uma janela curta sem disparo não prova ausência definitiva; o conector Outlook documenta atrasos raros até uma hora. A decisão de integração posterior depende de um canal institucional aprovado, identidade estável, replay/reconciliação, escopo e capacidade real; não prometer aquisição local/offline. [Teams connector](https://learn.microsoft.com/en-us/connectors/teams/), [Office 365 Outlook connector](https://learn.microsoft.com/en-us/connectors/office365/), [cloud flows](https://learn.microsoft.com/en-us/power-automate/get-started-logic-flow), [proteção de dados nos fluxos](https://learn.microsoft.com/en-us/power-automate/guidance/coding-guidelines/use-secure-inputs-outputs-triggers).

## 4. Retorno único sanitizado

Não enviar IDs, caminhos, e-mail, conteúdo, capturas, logs brutos, tokens ou configurações. Somente se permitido pela TI:

- Rota: A / B; provisionamento: PRONTO / NÃO / DESCONHECIDO.
- Escopo e artefato aprovados: SIM / NÃO / DESCONHECIDO.
- Prova: NÃO EXECUTADA / PARCIAL / CONCLUÍDA / INTERROMPIDA.
- Casos A1–A7 ou B1–B5: PASS / FAIL / INCONCLUSIVO / NÃO APLICÁVEL, com contagens agregadas e latência observada.
- Não interferência: PASS / FAIL / INCONCLUSIVO; encerramento: PASS / FAIL / INCONCLUSIVO.
- Para A, marcadores sanitizados PRONTO/POLL/INTERROMPIDO/EXECUCAO_CONCLUIDA, após conferência local de que não contêm identificadores; ausência de marcador não é PASS.

## 5. Passagem para piloto integrado

Primeira prova de fonte positiva autoriza apenas avaliação de viabilidade no perímetro demonstrado, não ativação operacional automática. Próxima implementação de alto valor: adaptar identidade/revisão/cursor do provedor qualificado, contratos reais separados de Synthetic, supervisor existente, escritor único, checkpoint confirmado pós-commit, recuperação e indicadores de cobertura. Escopo de dados reais e piloto de jornada exigem autorização institucional própria. Entregar ZIP mínimo com dependências transitivas, manifesto e SHA-256 somente após gate nativo seletivo pessoal do delta. Não repetir ALT-04/05 ou suites já homologadas. Piloto inicial de uma superfície, sem IA externa, sem migração de base existente, sem escrita em clientes. Expandir aos demais canais somente por fonte qualificada; preservar Auto=New e alternativa Classic.

## 6. Disposição

ALT-07 prepara decisão e ensaio executável com artefato existente; não gera novo código coletor, não habilita Graph, não cria fluxo e não acessa máquina corporativa. O principal bloqueio concreto é provisionamento Entra da rota A; a B exige aprovação própria e ainda não possui prova de interface/transporte. Não confundir pré-aprovação de engenharia com autorização administrativa. Se ambas inviáveis, registrar impedimento material à aquisição contínua. Nenhuma issue fechada e nenhuma nova regressão executada.
