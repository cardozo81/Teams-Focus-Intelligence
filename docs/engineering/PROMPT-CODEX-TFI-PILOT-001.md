# TFI-PILOT-001 · Instrução histórica para o Codex local

> **ARQUIVO HISTÓRICO — NÃO EXECUTAR.** Em 02/12/2026, o responsável determinou a retomada remota por ChatGPT/GitHub e o uso exclusivo de main. Os comandos de criação de branch e de sessão Codex abaixo foram superados. Usar [mandato vigente](TFI-PILOT-001-REMOTE.md). O conteúdo original subsequente é preservado para rastreabilidade.

O responsável pode preparar o checkout e a sessão com as duas seções a seguir. Depois, basta enviar ao Codex **“Execute a seção ‘Prompt para o Codex local’ deste arquivo até a entrega de M1.”** Essa instrução designa o executor local para a atividade de ENG-05 já autorizada. Equipe de engenharia prepara o ambiente. A experiência prevista para o usuário final está no [plano e roteiro humano](../project/TFI-PILOT-001.md).

## Preparar a cópia de desenvolvimento

No PowerShell de desenvolvimento, sem elevação, entre no workspace TFI explicitamente escolhido pelo responsável. O trecho abaixo sincroniza somente a primeira entrega documental da branch. Obtenha o SHA completo do handoff na revisão do GitHub. A validação do conteúdo executável ocorre depois, em M0. Não use este procedimento de primeira sincronização para substituir trabalho em andamento.

**Antes do bloco**, verifique a instalação confiável de Git, o caminho físico da raiz, dos seus ancestrais e da pasta `.git`. Inspecione redirecionamentos de diretório de trabalho, índice e objetos, hooks efetivos, atributos/filtros e submódulos que possam executar código ou acessar outros destinos. Se houver link/junção, hook ou filtro não revisado, redirecionamento externo, operação Git em andamento ou mudança concorrente, pare antes da sincronização. Use somente a origem oficial e o destino local previsto. A sincronização de Git é uma ação explícita do responsável, separada dos testes offline.

```powershell
$ErrorActionPreference = 'Stop'
function Invoke-TfiPrepGit([string[]]$ArgumentosGit) {
    $saidaGit = & git --no-optional-locks @ArgumentosGit
    if ($LASTEXITCODE -ne 0) { throw 'O Git bloqueou a preparação. Preserve o checkout e revise a divergência.' }
    $saidaGit
}

$origem = 'https://github.com/cardozo81/Teams-Focus-Intelligence.git'
$ramo = 'feature/tfi-pilot-001'
$base = '21f19e44440005b6e41ee55538714653416d1227'
$entrega = (Read-Host 'SHA completo da entrega documental conferido no GitHub').Trim()
if ($entrega -cnotmatch '^[0-9a-f]{40}$') { throw 'SHA de entrega inválido.' }
$raizTfi = (Get-Item -LiteralPath '.').FullName
$raizGit = [IO.Path]::GetFullPath([string](Invoke-TfiPrepGit @('rev-parse','--show-toplevel')))
if ($raizTfi -ine $raizGit -or (Split-Path -Leaf $raizTfi) -ine 'Teams-Focus-Intelligence') {
    throw 'Entre na raiz física do workspace TFI previamente validado.'
}
$urls = @(Invoke-TfiPrepGit @('remote','get-url','--all','origin'))
if ($urls.Count -ne 1 -or $urls[0] -cne $origem) { throw 'Origem inesperada.' }
if (@(Invoke-TfiPrepGit @('status','--porcelain=v1','--untracked-files=all')).Count) {
    throw 'Checkout com alterações. Preserve o trabalho existente.'
}
$atual = [string](Invoke-TfiPrepGit @('symbolic-ref','--short','HEAD'))
if ($atual -cnotin @('main',$ramo)) { throw 'Branch local fora da atividade.' }
$refs = @(Invoke-TfiPrepGit @('ls-remote','--heads','origin','refs/heads/main',"refs/heads/$ramo"))
if ($refs -cnotcontains ($base + [char]9 + 'refs/heads/main') -or
    $refs -cnotcontains ($entrega + [char]9 + "refs/heads/$ramo")) {
    throw 'A referência oficial mudou. Revise os novos commits antes de prosseguir.'
}
Invoke-TfiPrepGit @('fetch','--no-tags','--no-recurse-submodules','origin',"refs/heads/$ramo")
if ([string](Invoke-TfiPrepGit @('rev-parse','FETCH_HEAD')) -cne $entrega) { throw 'O SHA recebido divergiu.' }
Invoke-TfiPrepGit @('merge-base','--is-ancestor',$base,$entrega)
if ($atual -ceq 'main') { Invoke-TfiPrepGit @('merge-base','--is-ancestor','HEAD',$base) }
$diff = @(Invoke-TfiPrepGit @('diff','--no-ext-diff','--name-only',$base,$entrega,'--'))
if ($diff.Count -eq 0 -or @($diff | Where-Object { $_ -cnotlike '*.md' }).Count) {
    throw 'O primeiro handoff esperado é exclusivamente documental.'
}
$existente = @(Invoke-TfiPrepGit @('branch','--list','--format=%(objectname)',$ramo))
if ($existente.Count) {
    Invoke-TfiPrepGit @('merge-base','--is-ancestor',$existente[0],$entrega)
    if ($atual -cne $ramo) { Invoke-TfiPrepGit @('switch','--no-guess',$ramo) }
    Invoke-TfiPrepGit @('merge','--ff-only',$entrega)
} else {
    Invoke-TfiPrepGit @('switch','--no-track','--create',$ramo,$entrega)
}
if ([string](Invoke-TfiPrepGit @('rev-parse','HEAD')) -cne $entrega -or
    [string](Invoke-TfiPrepGit @('symbolic-ref','--short','HEAD')) -cne $ramo -or
    @(Invoke-TfiPrepGit @('status','--porcelain=v1','--untracked-files=all')).Count) {
    throw 'O estado final do checkout requer revisão.'
}
Write-Output "Checkout da entrega documental conferido em $entrega."
```

## Iniciar a sessão restrita

Usar uma sessão **nova** do Codex CLI no Windows de desenvolvimento e sem privilégios administrativos. No desktop, selecionar apenas o projeto TFI e conferir os controles efetivos da nova sessão. Se a interface não expuser o isolamento necessário, usar o CLI já instalado e permitido. A conta pessoal do Teams e outros repositórios ficam fora do alcance do executor.

Para um cliente com perfis nomeados, o exemplo de configuração a seguir restringe leituras ao runtime mínimo e ao workspace, escritas à área autorizada e desliga a rede dos comandos. O responsável pode selecionar um perfil equivalente já disponível. O exemplo é para configurar ou conferir o cliente, e configurações efetivas ficam fora do Git. Os caminhos Git protegidos herdados podem exigir que o mantenedor faça o commit pela via Git já autorizada.

```toml
default_permissions = "tfi"
approval_policy = "on-request"
approvals_reviewer = "user"
web_search = "disabled"

[permissions.tfi]
extends = ":workspace"

[permissions.tfi.filesystem]
":root" = "deny"
":minimal" = "read"
":tmpdir" = "deny"
":slash_tmp" = "deny"

[permissions.tfi.network]
enabled = false
```

Com esse perfil disponível, na raiz conferida, iniciar o cliente e usar `/status` e `/debug-config` para conferir projeto único, perfil efetivo, rede dos comandos e aprovação humana. Verificar a aplicação das restrições no Windows sem sondar arquivos pessoais ou de outros aplicativos. Em versões compatíveis:

```powershell
codex --cd (Get-Location).Path --strict-config --ask-for-approval on-request -c default_permissions=tfi -c approvals_reviewer=user
```

O modo tradicional usa `sandbox_mode = "workspace-write"`, `approval_policy = "on-request"` e `approvals_reviewer = "user"`. A flag `--sandbox` seleciona esse modo e prevalece sobre perfis nomeados. Usá-lo somente se um isolamento independente já impedir leitura de dados pessoais e escrita fora da raiz autorizada. Uma política de escrita por pasta, sozinha, não comprova o confinamento das leituras. Confira também ferramentas externas e Computer Use. A rede dos comandos e os conectores têm controles distintos. Se o perfil efetivo for irrestrito, revisão automática estiver ativa, as leituras externas estiverem expostas ou o Windows não suportar o isolamento, a execução local fica bloqueada. Não instalar componentes, alterar políticas administrativas ou ampliar acesso como alternativa. [Perfis de permissão](https://learn.chatgpt.com/docs/permissions) · [Sandbox Windows](https://developers.openai.com/codex/windows/) · [CLI](https://developers.openai.com/codex/cli/reference/) · [Opções de aprovação](https://developers.openai.com/codex/config-reference/).

## Prompt para o Codex local

Atue como único implementador e executor de testes no checkout Windows de desenvolvimento do repositório oficial `cardozo81/Teams-Focus-Intelligence`, na branch `feature/tfi-pilot-001`. O mandato inicial cobre **M0 e M1 até a entrega do ENG-05 MessageAnalysis para revisão**. O responsável já homologou a TFI-F1B-004 para avanço. A autorização para iniciar ENG-05 continua sujeita à regressão prévia e às restrições abaixo. Execute uma atividade por vez. Se o responsável entregar apenas o mandato inicial, encerre depois de M1. Um documento de planejamento, uma issue ou a conclusão de um teste não amplia o mandato.

### M0 · Verificar antes de executar

1. Confira no contexto efetivo a máquina de desenvolvimento, o workspace único, o perfil restrito, as aprovações humanas, o isolamento de arquivos, a ausência de elevação e a rede operacional desabilitada. Se o contexto não permitir comprovação suficiente, pare e entregue o requisito específico que falhou. Não sonde Teams, Outlook, perfis pessoais, outros repositórios, caches, registro de aplicações, presença ou janelas. Não use Computer Use, credenciais, interceptação, injeção, rede operacional, instalação, administração ou alteração de política. Nunca execute texto de mensagem, dicionário ou configuração.
2. Confirme origem oficial, branch, SHA informado pelo mantenedor, pai/base, checkout limpo, ausência de operação Git em curso, caminhos físicos e dependências transitivas. Compare a parte executável com `e3018001570b2fb0d44d44ff1e619695ea08d9d9`. A última base documental de `main` é `21f19e44440005b6e41ee55538714653416d1227`. Se a branch tiver avançado por outro autor, preserve o estado e devolva a diferença ao revisor antes de escrever. Em retomada autorizada, fixe o novo SHA e reconcilie o diff existente em vez de refazer o primeiro checkout.
3. Leia AGENTS.md, README, CHANGELOG, PROJECT-STATUS, ROADMAP, FOUNDATION-GATE, ARCHITECTURE, ENGINES, DECISIONS, COLLECTION, CONFIGURATION, NORMALIZATION, INTEGRITY, REQUIREMENTS, SECURITY, PRIVACY, EXECUTION-ENVIRONMENTS, TEST-PLAN e CONTRIBUTING. Examine os contratos v1, seus exemplos, as configurações e dicionários, os seis módulos/manifestos (incluindo contratos e adaptador), o catálogo de cenários e as sete suítes. A [proposta do piloto](../project/TFI-PILOT-001.md) registra a revisão das issues #1–#3. O mantenedor pode fornecer alterações oficiais de escopo pelo canal de engenharia. A execução do produto é offline.
4. Aplique o gate de ambientes. Revise importações, callbacks, comandos, rede, processos, IO e demais superfícies transitivas. Em raízes e arquivos utilizados, rejeite links, junções e reparse points não demonstravelmente seguros. Para scripts, dependências, JSONs e fixtures versionados, confronte `git hash-object --no-filters -- <arquivo>` com o blob do mesmo caminho no SHA revisado. Verifique bytes UTF-8 estritos e LF, BOM obrigatório em PS1/PSM1/PSD1 e ausente nos demais textos próprios. Confira Unicode e sinais de mojibake. Preserve bytes de eventual diagnóstico histórico. Analise **todos** os arquivos PowerShell relevantes com `System.Management.Automation.Language.Parser.ParseFile` em Windows PowerShell 5.1 antes de importar qualquer módulo. Nenhum teste deve depender de clientes instalados.
5. Execute os sete scripts originais, sem alteração, cada um em um processo limpo de Windows PowerShell 5.1. Registre o cabeçalho observado (Windows, edição/build de PowerShell, arquitetura e SHA, sem nome de máquina/usuário), código de saída e marcador de cada suíte. O número de asserções é referência auxiliar. Execute o bloco abaixo somente após as verificações anteriores e a conferência do executável do Windows. Use o stdout em memória para investigar erro de forma sanitizada.

```powershell
if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or
    $PSVersionTable.PSVersion.Minor -ne 1) { throw 'M0 exige Windows PowerShell 5.1 Desktop.' }
$ps51 = Join-Path $PSHOME 'powershell.exe'
$shaM0 = & git --no-optional-locks rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'SHA do M0 indisponível.' }
Write-Output ('Windows {0} | PowerShell {1} {2} | processo {3} bits | SHA {4}' -f
    [Environment]::OSVersion.Version, $PSVersionTable.PSEdition, $PSVersionTable.PSVersion,
    (8 * [IntPtr]::Size), $shaM0)
$suites = [ordered]@{
    'tests/contracts/Test-TfiContracts.ps1'   = 49
    'tests/synthetic/Test-TfiSynthetic.ps1'   = 50
    'tests/integration/Test-TfiFoundation.ps1' = 24
    'tests/unit/Test-TfiCollection.ps1'       = 35
    'tests/unit/Test-TfiConfiguration.ps1'    = 52
    'tests/unit/Test-TfiNormalization.ps1'    = 51
    'tests/unit/Test-TfiIntegrity.ps1'        = 62
}
foreach ($arquivo in $suites.Keys) {
    $console = @(& $ps51 -NoLogo -NoProfile -NonInteractive -File $arquivo)
    $codigo = $LASTEXITCODE
    $marca = '^STATUS: .*\b' + $suites[$arquivo] + ' casos\b'
    if ($codigo -ne 0 -or @($console -match $marca).Count -ne 1) {
        throw "Gate reprovado em $arquivo (saída $codigo)."
    }
    Write-Output ($arquivo + ' aprovado com ' + $suites[$arquivo] + ' casos.')
}
```

6. Confira explicitamente 37 entregas, 36 IDs de entrega distintos, 34 IDs lógicos, 34 `Accepted`, 2 `Correction`, 1 `Duplicate`, 33 vigentes, 1 excluída e 2 interrupções na primeira passagem. O replay completo sobre o ledger final dá 37 `Duplicate`, zero aplicações novas e ledger inalterado. Registre as asserções correspondentes observadas e confirme a preservação do workspace após as suítes. As 323 aprovações anteriores são histórico. **Qualquer falha interrompe M0 antes de escrever código.** Investigue ambiente, diff e origem do defeito sem afrouxar testes. Para corrigir base homologada, apresente causa, impacto, alternativas, versionamento e obtenha autorização específica.

### M1 · Implementar o ENG-05

1. Implemente somente módulo/manifesto `src/modules/TFI.MessageAnalysis/`, suíte focalizada `tests/unit/Test-TfiMessageAnalysis.ps1`, fixtures sintéticas adicionais quando necessárias e documentação pertinente. Use as convenções do repositório, exports explícitos, baseline 5.1 e dependências por contrato. Crie scripts de engenharia apenas quando necessários ao gate e mantenha-os separados do futuro executável de operação. Proíba efeitos operacionais na importação, ciclos, descoberta de módulos e escrita de dados durante a análise.
2. Defina e documente a porta com `CanonicalEvent` v1, decisão de integridade correspondente e `SnapshotJson` confiável do ENG-04. Uma composição de teste também pode filtrar elegibilidade antes da porta, desde que demonstre a correlação por partição, entrega, evento, revisão e versões. Analise criação aceita ou edição aplicada. Exclusão encaminha reconciliação sem análise lexical. Duplicata não gera nova análise. `Rejected` e `Inconclusive` ficam explícitos sem produzir análise válida. Equivalência de índices em dois arrays isoladamente é insuficiente. Proteja identidade de origem, vigência no relógio de processamento, política, versão e integridade do snapshot. Falha de contrato ou versão produz erro sanitizado e nenhuma saída parcial.
3. Percorra `Terms[].Definition` ativos do snapshot resolvido, respeitando `Origin`, precedência, remoção e desativação já calculadas pelo ENG-04. Há definições desabilitadas na representação possível. Não use somente `EffectiveConfiguration.GreetingTerms`. Exercite `Greeting`, `Farewell`, `Thanks`, `Acknowledgment`, `PersonalAlias`, `CollectiveAlias`, `Interest`, `Demand`, `Urgency`, `NeutralComplement` e `Technical`. Cubra solicitações e demandas com termos configurados na família `Demand`. Se o produto exigir diferenciação autônoma de solicitação, registre a lacuna do modelo. Use perfis fictícios de teste para categorias sem termo padrão.
4. `Exact` cobre a mensagem inteira. `Phrase` exige limites Unicode de palavra/frase. `Glob` é ancorado e tem somente `*` nas extremidades conforme o validador existente. Preserve literais e limites, inclusive junto de `@`. Aplique NFC e as opções de caixa, acentos e pontuação somente à cópia transitória, sem unir palavras pela remoção de sinais. Sem fuzzy, regex configurável ou avaliação de código. Teste a lista `bdia;bom dia;bomdia;bom dai; bom dia *;` pela API existente, escapes e deduplicação. A presença de `bom dia *` dá um candidato a saudação. Para exclusividade, prove que o restante é vazio/neutro e que não há direcionamento, demanda, urgência ou assunto relevante. Preserve sinais simultâneos. Trate o alcance de negações, homônimos e colisões como limitações quando a evidência for insuficiente.
5. `FormalMention` mantém exatamente o estado observável. `@` textual e aliases pessoais/coletivos não identificam o alvo de uma menção formal. Separe detecção configurada, ausência observável sob uma metodologia declarada, desconhecido e não suportado. Texto indisponível não permite declarar ausência de demanda, mesmo que a menção formal seja conhecida. Falta de sinal lexical não basta para confirmar uma negativa semântica. Preserve `Unknown`/`Unsupported` onde o contrato os aceita, refletindo o motivo em `LimitationCodes` quando uma projeção só admitir `Unknown`.
6. Gere `MessageAnalysis` v1 válido, com proveniência, revisão, versões e códigos estáveis permitidos para evidências/limitações. Documente o vocabulário e sua projeção para o futuro ENG-06, inclusive para sinais coexistentes. Teste os limites independentes das listas de códigos. Mantenha corpo, trechos, aliases, padrões, IDs livres de usuário, hash de texto e snapshot fora de retornos derivados, mensagens de erro, console, logs e Git. Use somente os campos v1 documentados. Se uma informação necessária não couber sem perda ou ambiguidade, entregue os casos representáveis e descreva a proposta versionada, impacto, migração e teste de compatibilidade. Aguarde autorização antes de alterar contrato ou motor homologado.
7. Use expectativas independentes do algoritmo. Cubra saudação simples/exclusiva e com complemento neutro, saudação com pedido, alias pessoal, referência coletiva, assunto e urgência, despedida, agradecimento, confirmação, solicitação técnica e múltiplas características. Com aliases fictícios configurados, `Ana` não casa dentro de `Banana`, `P. Teste` preserva pontuação, e-mail/substring não provam destinatário e `@todos` não atribui responsabilidade. Teste colisões, caixa, acentos ligados/desligados, marcas combinantes, pontuação, limites, texto vazio conforme contrato, Unicode malformado e texto indisponível. Teste opções inválidas, versão/vigência/linhagem incompatíveis, entrada adversarial tratada literalmente, mudança de dicionário entre lotes e repetição determinística. Comprove que uma saudação com demanda ou destinatário sobrevive à análise e que nenhum derivado vaza um marcador fictício privado. Teste teto de texto/termos, tempo limitado, imutabilidade das entradas e importação isolada. Exercite pelo menos uma composição real dos motores homologados com o simulador e o mesmo snapshot. O ENG-05 não deve chamar esses motores para coletar ou decidir alertas.
8. Revise estaticamente o código novo e a suíte, os caminhos e bytes e o parser 5.1 antes de executar. No runtime obrigatório, execute `& $ps51 -NoLogo -NoProfile -NonInteractive -File .\tests\unit\Test-TfiMessageAnalysis.ps1` usando o binário conferido em M0. Corrija a causa de falhas e repita o gate afetado. Valide contratos e regressão da integração afetada no conteúdo efetivo do candidato. PS7 é complementar se já disponível e autorizado. Documente comandos e resultados efetivamente observados, assistência manual e lacunas. Preserve as sete suítes, o simulador, os motores homologados e os 18 contratos. Uma necessidade de alterar qualquer um exige análise de impacto e decisão do responsável.
9. Atualize README, CHANGELOG, PROJECT-STATUS, ROADMAP, plano de testes, catálogo de motores, documentação do ENG-05 e decisões afetadas. Registre arquivos, SHA da base e candidato, ambiente, testes, esperado/observado, falhas/correções, limites, risco e rollback. Aponte diferenças entre resultado técnico e homologação humana. Revise diff e ausência de dados privados antes de commit no ramo da atividade. Se a sandbox proteger `.git`, entregue o diff e a lista exata ao mantenedor para o commit autorizado, conserve o isolamento e confira o SHA entregue. Não escrever em `main`, abrir PR, publicar release nem mesclar por iniciativa própria.

**Exemplos de aceite de M1.** Fixe um snapshot com os termos sintéticos indicados, menção formal observável e texto conhecido, exceto quando a linha indicar outro estado. Os códigos de evidência têm valores definidos no vocabulário que o motor documentar.

| Entrada de teste | Resultado a conferir |
|---|---|
| `BOM DIA!`, sem menção formal, termo e opções correspondentes | Saudação detectada e `ExclusiveGreeting=Yes` |
| `bom dia, pessoal!`, “pessoal” configurado como complemento neutro | Saudação exclusiva enquanto nenhuma evidência de direcionamento ou demanda impedir a conclusão |
| Saudação seguida de `favor verificar` e `urgente`, ambos ativos | Saudação, demanda e urgência coexistem. `DemandSignal=Yes` e `ExclusiveGreeting=No` |
| Saudação com `@todos`, alias coletivo ativo e `FormalMention=No` | Código de referência coletiva textual, `FormalMention=No` preservado e saudação fora do indicador estrito |
| `Banana`, com alias fictício `Ana` | Nenhuma evidência de alias pessoal por essa palavra |
| Corpo indisponível e `FormalMention=Unsupported` | `DemandSignal=Unknown`, `ExclusiveGreeting=Unknown`, `FormalMention=Unsupported` e motivo sanitizado |

**Fim do mandato inicial.** Entregue o manifesto técnico de A e o roteiro humano curto de cinco casos do plano. M2 e seguintes continuam propostos. Se faltar uma condição necessária, indique o último gate concluído, o caso reproduzível e a decisão mínima para retomada. Não declare teste, implementação, delegação ou homologação sem evidência.

### Retomada para marcos posteriores

Somente nova instrução do responsável, com lista fechada de marcos, branch/base e limites de escrita, ativa a entrega B ou C. Use a tabela M2–M9 do plano como especificação. Execute um marco autorizado por vez. Antes de cada um, valide o SHA e as entradas do marco anterior. Depois de cada um, faça revisão, parser, teste específico e integração afetada, registre a evidência e o commit. Pare diante de falha material, pedido de ampliação de contrato ou permissão, ou último marco expressamente autorizado. Os casos de replay, desconhecidos, conflito, origem, privacidade e versões atravessam o pacote. Antes de M7 materializar qualquer arquivo ou de M8 abrir um destino, confirme a autorização específica de raiz, tipos de arquivos, retenção e limites. Aplique os gates de HTML, atalhos locais, reconciliação e confirmação atômica em memória. M9 exige regressão completa no candidato, manifesto final e teste humano do piloto exclusivamente sintético. ENG-11/12 ficam para uma atividade futura e a IA do produto permanece desligada.
