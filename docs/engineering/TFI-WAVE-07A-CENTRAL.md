# Onda 7A — Central de Configurações: expansão funcional integrada

## Perfil de demandas na Onda 7D

O painel offline **Perfil de demandas** importa, edita e exporta `TFI.Demand.Profile/1.0`. A validação final ocorre no comando nativo `InspectDemandProfile`. O SHA-256 efetivo vincula o perfil a `Run` ou `Resume` quando informado explicitamente. Os bundles registrados 1.0/1.1 conservam seus formatos e bytes. A prova 7D verificou o download físico do perfil e a igualdade do hash com a validação nativa. [Procedimento e evidências da 7D](TFI-WAVE-07D.md).

## Aceite visual 7A/7B/7C e autorização 7D — 07/12/2026

O responsável aprovou expressamente o aceite visual e autorizou nova grande onda em 07/12/2026. A disposição refere-se à Central 7A e aos relatórios 7B/7C indicados no parecer imediatamente anterior. Não é nova execução de testes nem comprovação de download físico, clipboard real ou acessibilidade assistiva integral. Preservar evidências e SHAs técnicos anteriores; não repetir gates. #21 permanece aberta para os residuais próprios e integração governada do perfil de demandas. REAL-02 NO-GO. O Codex local será escritor exclusivo após este encerramento documental.

[Mandato 7D](TFI-WAVE-07D.md). As referências anteriores de pendência são históricas.

## Onda 7A — encerramento do gate técnico humano (06/12/2026)

Gate residual aprovado pelo responsável em Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64, SHA `cf536b317a74e403d9b8e5cf18844ffa3a560a88`, árvore `5ce72782fbdac1d6b95d5fc830cfe6aef2fddbe3`. Build e 85 contrastes Node (175 instâncias estruturadas) preservados da base `4221efc22503f3e20e0e2e79adc60137378a9609`; hashes dos dois bundles conferidos. Chrome: 77 verificações, CSP ok, zero erros JS, zero HTTP, Enter abriu e Space fechou, processo exit 0 e perfil removido. Inspect: quatro pacotes aprovados, versões 1.0/1.1. `TFI_7A_GATE_OK`, exit residual 0. Total de contrastes reportados nas três etapas: 166 (85+77+4), não são casos de negócio distintos. Não repetir gates inalterados. Aceite técnico no perímetro sintético; aceite visual humano, download físico e clipboard real não comprovados. #21 permanece aberta para disposição de aceite; tarefas prospectivas e fontes reais não autorizadas. REAL-02 NO-GO.

| Pacote | SHA-256 conferido pelo Inspect |
|---|---|
| `bundle10.json` | `0d9b62b45b7c99564248c196720b7470467e60ba96d6a4b9b71a7370ceb8e196` |
| `bundle11.json` | `39745f289a54da4dc1e3b66e746377edbe0f19ec3d367b604feb0eb4fa963764` |
| `chrome-bundle10.json` | `3de0f189c236eced89f59ba4ef013aac596e61a0312e68e3bda7066077dd54cb` |
| `chrome-bundle11.json` | `b38cb1b9bff17318b4ce401ba8c4bf3ca06175dd2080033a42a1f088ff67be53` |

Diretório de evidência reportado: `%TEMP%/tfi-wave07a-d5b9a663227b45a9b3dc4d05720dd1cc`. Sete capturas previstas no executor: `01-visao-geral.png`, `02-classificacao.png`, `03-jornada.png`, `04-rotas-ia.png`, `05-perfis-ia.png`, `06-governanca.png`, `07-mobile-ia.png`. Não inspecionadas por este agente; o gate concluído implica que as gravações previstas não lançaram exceção, não aprovação estética. Preservar artefatos locais, inclusive quatro planos, sem publicar conteúdo privado. Parser PS aprovado em `5c428ca31296657049652f18fb3384b86102ab94`; executor PS inalterado no SHA final; `node --check` aprovado na execução final. Tempo CDP até remoção do perfil: 11162 ms; não é benchmark representativo. Os códigos WebSocket 1006 ocorreram durante encerramento cooperativo, confirmado pelo exit 0 e remoção do perfil.

Próximo passo recomendado: revisar as capturas já geradas e abrir o editor offline para aceite de usabilidade, consistência visual, exportação física de pacote sintético e cópia manual de comandos sem executá-los. Não repetir o gate. Após disposição humana dos achados, encerrar #21 no escopo autorizado; manter tarefas prospectivas, acessibilidade assistiva integral, avaliação semântica independente, escala/queda abrupta e critérios de REAL-02 em trilhas próprias.

## Residual de teclado — diagnóstico e correção

Execução humana no SHA `5c428ca31296657049652f18fb3384b86102ab94`, árvore `ffbb625ceee75e5e3fe9e66350dc33124aec93e6`: parser nativo OK; dois bundles conferidos por SHA-256; build e 85 contrastes Node preservados. Chrome abriu o editor e chegou à última asserção de teclado, após percorrer navegação, alterações, validações, importações/exportações, sete capturas e layout móvel. A asserção de abertura do helper por Enter falhou. Encerramento cooperativo confirmado (processo exit 0 e perfil removido). Os asserts globais de erros JavaScript/HTTP, posteriores ao ponto de falha, não foram atingidos; quatro Inspect não executados. Reproduzido o mecanismo em Chromium real/Linux com fixture HTML mínima de details/summary e input desabilitado: keyDown/Up sem text deixou details fechado; keyDown com text/unmodifiedText CR emitiu keypress/click confiáveis e abriu; Space fechou/abriu conforme estado. Corrigido exclusivamente o executor: verifica estado inicial e foco, envia Enter com texto CR, aguarda abertura real e testa fechamento por Space, sem alterar o HTML, sem simular click ou definir open. Sintaxe JS e delta literal focal verificados. O fixture não é a central integral nem o Chrome/Windows de homologação. Preservar evidência anterior e reexecutar somente suite Chrome 7A e quatro Inspect, pois a sessão anterior não chegou aos asserts globais e o cenário é stateful; não repetir Node/build ou ondas anteriores. Aceite visual e gate pendentes; REAL-02 NO-GO.

## Correção de montagem do gate residual

A execução humana de `b49dfc226fc009d465452cfaa6da4dbe621532d4` confirmou sincronização e identidade, mas terminou em ParserError antes de executar qualquer etapa do gate residual. Causa: substituição textual JavaScript interpretou a sequência `$'` da regex de nome do diretório como expansão do sufixo do arquivo; houve duplicação do bloco Chrome/Inspect e perda do fechamento literal. Erro de montagem do hotfix, não do PowerShell nem do produto. Corrigido por concatenação literal de fatias, restaurando a regex ancorada e o sufixo original byte a byte no texto UTF-8. Verificações focais: identificação da duplicação, regex exata, igualdade do sufixo, unicidade dos marcadores, BOM e balanceamento lexical. Sem parser PowerShell nativo neste ambiente; exigir ParseFile sem erros na máquina pessoal antes de executar. Build e 85 contrastes Node da base `4221efc22503f3e20e0e2e79adc60137378a9609` preservados. Nenhuma etapa Chrome ou Inspect executada na tentativa. Usar o mesmo diretório de evidência original, sem repetição de Node/build. REAL-02 NO-GO.

## Retomada residual — execução humana e hotfix

Execução humana no SHA `4221efc22503f3e20e0e2e79adc60137378a9609`, árvore `04906c2b1434273285b34dcc6ec1de43d461a22e`, Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64: `TFI_6E_BUILD_OK`; `TFI_7A_JS_OK checks=85 helpersInstancias=175`; exit geral 1. O Chrome não foi iniciado: `ownedProfile` aceita apenas prefixo `tfi-agenda-`, mas o executor 7A criava `tfi-editor-7a-`. Falha do gate, não divergência funcional demonstrada. Corrigido exclusivamente o prefixo para `tfi-agenda-7a-`, sem alterar o helper compartilhado, sua política de raiz/identidade/remoção ou ativos do produto. Nenhum Inspect executado nessa tentativa. O diretório temporário vazio criado antes da falha não será removido automaticamente (identidade não registrada pelo helper).

Preservar build e 85 contrastes Node aprovados. O parâmetro `-ResidualFrom` aceita o diretório temporário de evidência da execução original; confere a árvore-base, delta restrito aos gates/documentos e SHA-256 de cada um dos dois bundles (calculados em engenharia pela reprodução determinística do runner). Copia bytes conferidos em diretório novo, sem alterar o anterior, e executa apenas Chrome e os quatro Inspect pendentes. Se o pin divergir ou os arquivos faltarem, interromper; não inferir aprovação nem regenerar silenciosamente. Marcadores: `TFI_7A_RESIDUAL_ARTIFACT_OK` (dois), `TFI_7A_RESIDUAL_PRESERVED`, `TFI_7A_BROWSER_OK`, `TFI_7A_TEARDOWN_OK`, `TFI_7A_NATIVE_OK`, `TFI_7A_GATE_OK`. Sem parâmetro, o gate integral continua disponível para novas execuções. Seis contrastes focais de engenharia sobre o helper original com filesystem simulado (erro anterior, prefixo aceito, troca de identidade, redirecionamento, escopo da remoção e remoção autorizada) aprovados; sintaxe JS verificada. Não executado Chrome/Windows neste ambiente. Aceite visual e homologação permanecem pendentes.

Base da expansão `20cbe758ff2250839d55d2b5dcf2eeb6addfbf93`, árvore `d799f49285b2bd86f9f7384347d2263364e3e890`. Escritor exclusivo ChatGPT/GitHub, sem Codex e sem acesso ao workspace pessoal. Issue #21 canônica para UX operacional; #1, #9, #12, #18, #19 e #20 conservam critérios próprios. REAL-02 NO-GO.

## Entrega e decisões

Central offline em 13 áreas. Mantém rascunho único, contratos 1.0/1.1, edição JSON integral e validadores nativos como autoridade. O catálogo estruturado acrescenta 20 blocos com 68 tipos de controles aos 30 anteriores (98 definições de campos configuráveis). O modelo inicial 1.0 materializa 175 instâncias estruturadas, além dos controles estáticos; o opt-in de preferências e o tamanho das coleções modificam a quantidade efetivamente exibida. Não confundir tipos de campos, instâncias, campos visíveis ou controles fixos de navegação.

| Área | Controles entregues | Contrato / limite |
|---|---|---|
| Canais e desempenho | Identidades das fontes, atrasos sintéticos, falhas simuladas Outlook e agenda, seleção física e domínio | Não é estado observado. Fonte compartilhada continua reconciliada; mudanças no plano não afetam um banco existente. |
| Monitoramento | Fronteiras, ciclos, seed e sequência ordenada do corpus Teams | 25 IDs do catálogo fechado; preserva ordem e repetição. Sem leitura de fontes reais. |
| Classificação | Seleção de perfil Teams já existente, perfil Outlook candidato opcional com aliases/domínios .invalid, termos de demanda/urgência, categorias e termos literais da agenda | Não há classificação no HTML. Dicionários Teams não são recriados no bundle. |
| Grupos e acompanhamento | Identidade sintética, Follow/DoNotFollow, vigência inclusiva/exclusiva e recusa de sobreposição | Somente Preferences 1.1, simulação de atenção sem emissão. |
| Agenda | Jornada, dias úteis, até quatro intervalos ordenados e feriados; janela analítica e provisórios | Dias civis de São Paulo; não equivale a presença/produtividade. |
| IA | Catálogos de provedores/adaptadores locais, modelos/capacidades, perfis, esforço, temperatura, timeouts, limites, cenários e credenciais simuladas; prompts versionados, idiomas, quatro rotas, sobrescrita de perfil, onze limites de orçamento/cotas/circuito | Compatibilidades verificadas preliminarmente; tarefas executáveis fechadas por tipo de canal, seis tarefas no catálogo, apenas duas semânticas executáveis. Guard, contratos de saída e segurança não são expostos como controles livres ordinários. A IA segue desligada no modelo inicial, exclusivamente simulada. |
| Governança | Seleção e cópia de comandos (com seleção manual alternativa), SHA-256 de bytes de pacote importado ou solicitado para exportação, associação de evidências de Inspect/Register, History e Status | Nenhuma execução por HTML. Plano de Inspect/Register não distingue registro de validação; History declara registro; Status declara vínculo. Correspondência de hash/esquema/revisão não autentica origem. Não abrir banco nem fazer hot reload. |

Cada instância de campo configurável usa metadados com ajuda resumida, details/summary, caminho, componente/contrato de referência, limites quando comprovados, aplicação prática e referência do modelo sintético (primeiro registro nas coleções, quando existir). Não são recomendações universais de defaults. O editor conserva referências incompatíveis para correção explícita em vez de substituí-las silenciosamente. Campos inválidos de uma coleção bloqueiam exportação e aplicação concorrente de JSON; podem ser corrigidos em conjunto com outras áreas. Duplicar prompt exige nova versão. Renomear identificadores exige ajuste explícito das referências.

Datas de captura e vigência: dd/MM/yyyy HH:mm:ss em America/Sao_Paulo, UTC internamente. Datas civis de janela e feriados: dd/MM/yyyy, representação ISO interna. Horas de jornada/silêncio em HH:mm. Horário inexistente ou ambíguo novo é recusado; preserva UTC original quando uma representação importada permanece inalterada. Multiseleções preservam a ordem importada; lista de cenários pode repetir IDs. Arquivo do pacote: UTF-8 estrito, sem BOM, até 256 KiB. O editor associa o hash aos bytes exatos importados ou solicitados para download, nunca afirma que o download foi gravado. Não usa armazenamento no navegador, serviços externos, credenciais reais, novas migrações ou outro motor semântico.

## Uso operacional

Abra `src/operational/editor.html` localmente na máquina pessoal. Configure as áreas, revise o JSON e exporte. Para aplicar outra configuração, use um laboratório novo; para retomar, preserve o pacote exato e a identidade do banco. Os comandos disponíveis no painel Histórico são modelos com marcadores, nunca execução automática.

Exemplo de exportação de evidência local, partindo da raiz do repositório, em PowerShell Desktop 5.1 x64, sem elevação (apenas ambiente sintético):

```powershell
$op = '.\src\Invoke-TfiOperationalConfiguration.ps1'
$package = 'C:\caminho\TFI-synthetic-001.json'
$plan = & $op -Action Inspect -Path $package
$plan | ConvertTo-Json -Depth 20 | Out-File 'C:\caminho\inspect.json' -Encoding utf8
ConvertTo-Json -InputObject @(& $op -Action History) -Depth 20 | Out-File 'C:\caminho\history.json' -Encoding utf8
# Status somente com nome e identidade já verificados:
# & $op -Action Status -Lab $lab -ExpectedDatabaseId $databaseId | ConvertTo-Json -Depth 20 | Out-File 'C:\caminho\status.json' -Encoding utf8
```

Importe o pacote e, separadamente, as evidências correspondentes no HTML. A interface indica declarações compatíveis, não certificados. Para registro efetivo e retomada, siga os comandos nativos da Onda 6F; não transportar evidências privadas ou configurações efetivas ao Git.

## Evidência de engenharia

- 82 contrastes passaram no V8 com DOM simulado sobre os ativos efetivamente candidatos. O teste reproduzível `tests/engineering/Test-TfiWave07AEditor.js` cobre bundles, rejeições de compatibilidade e segurança, 175 instâncias estruturadas, dependências, preservação de rascunho inválido, datas inclusive transições históricas, rotas e versões, orçamento, regras, grupos, jornada, exportação por Blob simulado, associação e invalidação de evidência, importação e navegação.
- Parser JavaScript dos assets e gates, reprodução exata do HTML candidato, correspondência dos hashes CSP em inspeção estática, vetores SHA-256 conhecidos, build anterior reproduzido antes da integração.
- O runner Node acrescenta verificação SHA-256 independente pela implementação nativa de crypto, inclusive bytes Unicode e HTML. Essa parte do runner não foi executada em Node neste ambiente.
- Não houve execução de Chrome real, Windows Desktop 5.1 ou renderização humana. Não atribuir prova de CSP aplicada, acessibilidade, download em disco, desempenho representativo ou homologação nativa a testes simulados.

## Gate consolidado focal — primeira intervenção humana recomendada

Sincronizar a main na máquina pessoal, verificando a identidade publicada e checkout limpo. Executar somente o novo gate:

```powershell
& .\tests\engineering\Test-TfiWave07A.ps1
```

Requer Windows PowerShell Desktop 5.1 x64, Node com WebSocket nativo e Chrome local. O gate cria diretório exclusivo de evidências na raiz temporária do usuário, verifica build, executa contrastes JS/Node e Chrome real offline com encerramento cooperativo. Captura sete screenshots e os bytes do Blob exportado em Chrome sem iniciar download para a pasta pessoal. Os cliques e alterações são programáticos em navegador real; teste de teclado focal para helper. Inspect valida quatro pacotes (1.0/1.1 de DOM simulado e de Chrome), hash, esquema, política e projeções. Não cria laboratório, não registra revisão, não abre banco, não ativa fonte real, não chama IA externa. Preserva artefatos para revisão e confere checkout ao fim.

Marcadores esperados: `TFI_7A_ENV`, `TFI_7A_EVIDENCE`, `TFI_7A_JS_OK`, `TFI_7A_BROWSER_OK`, `TFI_7A_TEARDOWN_OK`, `TFI_7A_NATIVE_OK`, `TFI_7A_GATE_OK`. Não repetir gates 6C/6D/6E/6F inalterados.

## Limitações e aceite

Gate preparado, não executado; aceite visual humano separado. Captura do Blob não prova download físico do navegador; validar manualmente ao revisar a interface. Cópia automática depende da permissão local do navegador, com fallback manual. Não há autenticação criptográfica das evidências nativas, apenas associação de conteúdo; importação de arquivos não autoriza operação. Os parâmetros avançados de guarda do prompt e contratos fechados continuam preservados no JSON e sujeitos ao validador nativo. O editor não implementa as tarefas prospectivas, não edita conteúdo dos dicionários Teams externos ao bundle, não consulta histórico ou estado nativo automaticamente. Não há prova de acessibilidade assistiva integral ou de desempenho em escala representativa.

Issue #21 permanece aberta até o gate seletivo, disposição de achados e aceite visual. As evidências 6F continuam a última referência técnica homologada no perímetro sintético. Residuais anteriores: queda abrupta, escala representativa, avaliação semântica independente, fontes reais e aceite visual específico, sem reabrir gates preservados. REAL-02 NO-GO.
