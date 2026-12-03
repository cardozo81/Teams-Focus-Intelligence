# TFI-PILOT-001-C1 · Insights e Reporting operacional sintético

## Encerramento em 03/12/2026

C1 publicado e homologado pelo responsável com ressalvas no SHA `aec2e571d1e5c51460c85565141029f96e28076b`, árvore `1757e8b67214095809f8dcaa42917298984518a8`. 73 verificações acumuladas, não regressão única; sem reexecução. [Parecer](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/15#issuecomment-7390245937). Aceite visual humano, comparação pareada integral e WCAG AA pendentes; eixo ordinal documentado. Próximo mandato [C2/M8](TFI-PILOT-001-C2.md).

Candidato local de M6, M7A e M7B. A base documental é `cb5f9e6897c6023c631ba8606098daa77a185348`, árvore `242988ef7ebc2754071c467bfccb8b972906aa8b`. A referência funcional homologada é `de00b8e05acd380f387a5fb2c60b4c35b5a5fe75`, árvore `b93824e744df7e681168bf817b395fc856e61168`. [Mandato](TFI-PILOT-001-C1.md) · [Rastreabilidade visual](../design/baselines/TFI-UX-BASELINE-001/TRACEABILITY-MATRIX.md).

## Gerar e abrir

Execute no Windows PowerShell Desktop 5.1 x64 a partir da raiz do repositório. Para um laboratório sintético já processado, informe o nome e, se aplicável, a instância. A geração só consulta a base e materializa o HTML local.

```powershell
$report = .\src\New-TfiSyntheticReport.ps1 -Name revisao-c1 -Instance demo-01
Invoke-Item -LiteralPath $report.Path
```

Para preparar um laboratório novo com a composição sintética padrão:

```powershell
.\src\Invoke-TfiPersistentSynthetic.ps1 -Name revisao-c1 -Create -Batches 20 -AcknowledgeSyntheticGap
$report = .\src\New-TfiSyntheticReport.ps1 -Name revisao-c1
Invoke-Item -LiteralPath $report.Path
```

O resultado fica em `%LOCALAPPDATA%\TFI-PERSIST-02\<laboratório>\reports\report.html`. Use o mesmo comando de geração após uma nova execução da fonte sintética e recarregue o navegador. O nome é fixo na subpasta protegida e a substituição é atômica. WindowsNative é o provedor padrão. Se o laboratório foi criado com Embedded, especifique o mesmo provedor autorizado no comando. O perfil padrão do simulador pode apresentar uma composição diferente do corpus do gate que acrescenta os termos congelados de atenção.

## Arquitetura e interpretação

`TFI.Insights` recebe portas de consulta, diagnóstico e catálogo por composição. A leitura de todas as páginas, do detalhe e do diagnóstico é cercada pela mesma identidade do banco, instância, geração crítica e fronteiras. Uma mudança reinicia a leitura até três tentativas, depois gera estado indisponível. O modelo versionado conserva escopo, método, unidade, população, janela UTC semiaberta, versão, numerador, denominador e cobertura. Os totais de reconciliação são contados diretamente na fronteira analítica.

A extensão aditiva da persistência retorna identidade e geração na página terminal, onde não há token, e oferece um resumo opcional na mesma transação de leitura. A abertura em leitura exige schema e provedor já compatíveis, usa a conexão SQLite somente leitura e mantém o modo de journal existente. O relatório trabalha com esse modo. A matriz detalha quais consultas alimentam cada visão.

`TFI.Reporting` projeta o modelo por lista de campos escalares, serializa JSON inerte, escapa fechamento de elementos e Unicode especial e embute CSS e JavaScript com hashes na CSP. Interações geram somente nós ou atributos validados. A base de origem e o HTML gerado têm armazenamento separado. Regras de análise, classificação, atenção e integridade continuam nos motores.

Histórico e estoque vigente são séries distintas. A data do estoque corresponde à observação da revisão vigente. Razões somam numeradores e denominadores compatíveis. Recortes vazios, valores desconhecidos, indisponibilidade, zero observado e denominador vazio têm estados distintos. A cobertura independente permanece desconhecida, com lacunas e atraso declarados. O relatório usa regras civis de São Paulo, informa a hora do snapshot e distingue ocorrência conhecida, observação e processamento. A camada de IA permanece desabilitada.

## Reprodução seletiva

```powershell
$sha = git rev-parse HEAD
$tree = git rev-parse 'HEAD^{tree}'
.\tests\engineering\Invoke-TfiC1.ps1 -ExpectedCommit $sha -ExpectedTree $tree -Stages M6,M7A,M7B
```

M6 cria um laboratório novo, identificado no marcador do executor. Para reproduzir M7B com esse laboratório, use `-Run` com os 16 caracteres mostrados antes do sufixo `-c1`. M7A pode ser executado sozinho. Os gates de navegador usam Node e Chrome ou Edge já presentes na estação, no perfil de teste em raiz própria e sob rede desabilitada para a página. As capturas, o resultado sintético e o perfil isolado ficam em `reports\evidence-*` no laboratório. A validação funcional de produção usa somente PowerShell e o navegador para abrir o arquivo.

## Operação, revisão e reversão

O relatório usa as dez visões da baseline e conserva sua shell, hierarquia e tokens. As lacunas do catálogo permanecem visíveis nas posições correspondentes. Em especial, cruzamentos de categoria com direção e subtipo, recomendações de grupo, preferência declarada, cobertura comprovada e comparação de períodos exigem dados que a porta sintética atual não fornece.

A abertura técnica em tamanhos desktop e o reflow a 390 px são evidências de engenharia. A homologação visual e uma auditoria completa de WCAG 2.2 AA permanecem sob revisão humana. O HTML é um snapshot local atualizado manualmente. A próxima decisão é revisar o candidato e seus artefatos antes de publicação. Uma eventual reversão do código segue o fluxo de revert revisado. O SQLite mantém o schema anterior e a substituição do relatório afeta apenas a sua subpasta.

## Evidências seletivas · 03/12/2026

Ambiente Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64, .NET Framework Release 534296, FullLanguage, RemoteSigned, disco fixo e conta sem elevação. A main local foi sincronizada por fast-forward. O delta desde a referência homologada consistia nos 13 arquivos documentais autorizados. Artefatos executáveis e HTML original foram conferidos fisicamente. Diretrizes TXT preservam o conteúdo do blob, com CRLF no checkout Windows.

| Gate | Observado |
|---|---|
| M6 · Insights | 16 verificações, exit 0, 54.864 ms. Corpus sintético em SQLite laboral novo, paginação de sete linhas, nova leitura após mudança de geração, término indisponível quando instável, vazio e fila parcialmente projetada, denominador zero, recusa de configuração incompatível, idempotência e complemento P2. |
| M7A · Rastreabilidade | 5 verificações no navegador, exit 0, 6.158 ms. Baseline executada offline, com as dez visões, seis presets e sidebar retraída. Quatro capturas, Executiva e Grupos em 1366×768 e 1920×1080. A matriz relaciona recursos, portas, lacunas e os testes. |
| M7B · Reporting | 37 verificações no navegador, exit 0, 13.820 ms. Cards e série reconciliados, filtros isolados e combinados, reset, preset, intervalo inválido, navegação, foco, ordenação, drill-down, alternância histórico/estoque, reflow a 390 px, estados vazio/parcial/indisponível e escape. A demanda P2 persistida gerou o Pareto de grupo no laboratório complementar. A atualização real em outro laboratório foi de vazio a parcial e, após nova abertura, de 1 a 2 observações projetadas. O SHA-256 do banco fechado do corpus permaneceu idêntico após a geração. |

M7A foi validado na árvore do índice ad3990bd7f6a4ae635a2233b92e85d2a01e4acf5, com a baseline imutável. M6 e M7B foram executados na árvore f07fdabedfa963a6d4f9396e4cf01f06f05eea65 com base cb5f9e6897c6023c631ba8606098daa77a185348. O orquestrador conferiu identidade, codificação e parser dos arquivos executáveis pertinentes. Os processos verificaram o workspace preservado. O delta posterior às execuções agrega somente documentação C1.

No corpus congelado o relatório reconcilia 37 observações, 36 entregas distintas, 34 identidades lógicas, 36 revisões, 35 classificações históricas, 33 revisões vigentes, uma edição, uma exclusão e duas lacunas. O card de saudação histórica mostra um caso em 35 classificações, e a taxa do estoque é 1/33. Demanda zero é observada nesse corpus. A intenção de alerta do complemento P2 existe como registro simulado. Os filtros continuam distinguindo o zero observado de combinações indisponíveis.

Na comparação visual, a sidebar, a barra de canais, o painel de filtros, a ordem dos cinco cards e os grids principais mantiveram as posições e a paleta da baseline. A série operacional tem um ponto por indicador no dia observado, onde o original continha uma semana fictícia. Na visão Grupos, a matriz mostra o grupo conhecido e o Pareto explicita denominador zero no corpus principal. A validação usou capturas equivalentes nos dois tamanhos e análise visual de amostras pareadas. Os arquivos são mantidos exclusivamente na raiz de laboratório.

Preservação seletiva: src dos motores ENG-01 a ENG-09, contratos, configuração, catálogos, fixture e infraestrutura dos ensaios permanecem da referência funcional. Somente o módulo de persistência recebeu extensões aditivas de leitura e snapshot. M6 e M7B exercitaram a conexão SQLite, publicação da fila pelo fluxo existente, reabertura e consulta, sem repetir a prova completa. Permanecem nas suas referências e condições PERSIST-01, os 857 registros históricos acumulados de PERSIST-02, as 126 verificações de componentes afetados, PERF, SEM, contratos e gates anteriores. A regressão integral continua em M9.

### Artefatos de revisão

- Baseline capturada em reports/evidence-9ef429b901da4eb6a347de18dcbc4d64 do laboratório de4b1db06e3c4572-c1.
- Capturas operacionais, resultado do navegador, diff e manifesto de blobs em reports/evidence-1ace16726f074ce8b28befb3c284115e do laboratório 4153d9ec28654b2c-c1.
- HTML final de demonstração em reports/report.html do laboratório 4153d9ec28654b2c-c1.

### Arquivos do lote

- `CHANGELOG.md`
- `docs/architecture/REPORTING.md`
- `docs/design/baselines/TFI-UX-BASELINE-001/TRACEABILITY-MATRIX.md`
- `docs/engineering/TEST-PLAN.md`
- `docs/engineering/TFI-PILOT-001-C1-OPERACAO.md`
- `docs/project/PROJECT-STATUS.md`
- `docs/project/ROADMAP.md`
- `src/New-TfiSyntheticReport.ps1`
- `src/ReportingSynthetic.ps1`
- `src/modules/TFI.Insights/TFI.Insights.psd1`
- `src/modules/TFI.Insights/TFI.Insights.psm1`
- `src/modules/TFI.Persistence/Lifecycle.ps1`
- `src/modules/TFI.Persistence/Projection.ps1`
- `src/modules/TFI.Reporting/TFI.Reporting.psd1`
- `src/modules/TFI.Reporting/TFI.Reporting.psm1`
- `src/modules/TFI.Reporting/assets/components.js`
- `src/modules/TFI.Reporting/assets/navigation.js`
- `src/modules/TFI.Reporting/assets/report.css`
- `src/modules/TFI.Reporting/assets/shell.html`
- `src/modules/TFI.Reporting/assets/views.js`
- `tests/engineering/Invoke-TfiC1.ps1`
- `tests/engineering/Test-TfiC1Browser.js`
- `tests/engineering/Test-TfiC1Insights.ps1`
- `tests/engineering/Test-TfiC1Reporting.ps1`

## Correções focais após revisão independente

Base local `a09dacaf69eaf359df6f85e828b841c10d6f1de3`, árvore `7b2d3624e317f0755ae64d96fe0507e0c6cd1195`. A main remota permaneceu em `cb5f9e6897c6023c631ba8606098daa77a185348`. [Revisão independente](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/15#issuecomment-7389866360).

- C1-FIX-01. A contagem usa somente grupos conhecidos com linhas no recorte. Uma lista vazia deixou de ser convertida implicitamente em zero. Atividade com cobertura parcial mostra a parcela observada como limite inferior quando disponível. O universo cadastrado continua separado.
- C1-FIX-02. A fila pendente tem precedência sobre a fronteira analítica vazia. O snapshot ainda termina como indisponível quando esgota as tentativas de leitura consistente.
- Série diária. Dias não consecutivos ficam sem ligação e sem pontos imputados. O eixo usa posições ordinais dos dias materializados. A distância visual entre pontos não mede a duração do hiato. O gráfico foi preservado.

O executor focal conferiu parser, bytes e codificação de 70 arquivos na árvore de teste `84ba53bf6ec230ede11e99ea35ffa534cfaa9653`. Windows PowerShell Desktop 5.1.26100.9818 x64, .NET Release 534296, Chrome local offline e corpus reutilizado em SQLite somente leitura com 37 observações. Exit 0 em 5.701 ms. Seis verificações em PowerShell cobriram o corpus, as quatro combinações de fronteira e a instabilidade. Nove verificações no navegador cobriram os estados de grupos, o hiato temporal, ausência de rede e erros da página. Nenhum delta executável foi introduzido depois do teste.

Reprodução a partir da raiz Git com o laboratório sintético C1 indicado:

```powershell
.\tests\engineering\Invoke-TfiC1.ps1 -ExpectedCommit (git rev-parse HEAD) -ExpectedTree (git rev-parse 'HEAD^{tree}') -Stages Fix -Run 4153d9ec28654b2c
```

As 58 verificações da entrega original permanecem associadas às suas árvores. O delta altera somente a precedência de estado no Insights, a semântica de atividade de grupos e os caminhos focais dos executores. Baseline, contratos, persistência, dados sintéticos, série diária e componentes restantes preservam seus blobs. Permanecem nas suas referências anteriores M7A, PERSIST-01, PERSIST-02, PERF, SEM e os motores homologados. Os relatórios e capturas anteriores continuam em seus locais. A evidência nova está em `reports/evidence-be9b6f3f9359479db9699b36c0ed4666` do laboratório indicado, com HTML focal, resultado do navegador, diff e manifesto consolidado.

Arquivos executáveis alterados: `src/modules/TFI.Insights/TFI.Insights.psm1`, `src/modules/TFI.Reporting/assets/views.js`, `tests/engineering/Invoke-TfiC1.ps1`, `tests/engineering/Test-TfiC1Reporting.ps1` e `tests/engineering/Test-TfiC1Browser.js`. Documentação: este guia, `CHANGELOG.md` e `docs/project/PROJECT-STATUS.md`. A reversão do código segue o procedimento de revert revisado. A próxima atividade é a revisão independente do delta.
