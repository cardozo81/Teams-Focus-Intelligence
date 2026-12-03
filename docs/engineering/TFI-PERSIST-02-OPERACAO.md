# TFI-PERSIST-02 · Operação e validação sintéticas

## Encerramento técnico e homologação — 03/12/2026

Publicação confirmada no SHA `de00b8e05acd380f387a5fb2c60b4c35b5a5fe75`, árvore `b93824e744df7e681168bf817b395fc856e61168`; responsável homologou no perímetro sintético com as ressalvas deste guia e do [parecer #14](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/14#issuecomment-7388447868). Evidências históricas preservadas, sem reexecução. C1 autorizado para consumir a porta de consultas; não é autorização corporativa nem comprovação de jornada prolongada. [Próximo mandato](TFI-PILOT-001-C1.md).

O fluxo usa a fonte sintética Teams, os motores ENG-01 a ENG-09 e uma base SQLite por laboratório. O mandato e o perímetro da revisão estão na [issue #14](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/14) e no [mandato versionado](TFI-PERSIST-02.md).

## Executar e retomar

Em Windows PowerShell Desktop 5.1 x64, na raiz do repositório revisado, use um nome de laboratório inédito. O parâmetro de confirmação de lacunas é destinado exclusivamente às indisponibilidades programadas do corpus sintético.

```powershell
powershell.exe -NoProfile -File .\src\Invoke-TfiPersistentSynthetic.ps1 -Name revisao-02 -Create -Batches 2
powershell.exe -NoProfile -File .\src\Invoke-TfiPersistentSynthetic.ps1 -Name revisao-02 -Batches 20 -AcknowledgeSyntheticGap
```

A primeira invocação captura e projeta duas pequenas remessas. A segunda abre outro processo, usa o cursor confirmado, drena projeções pendentes e continua a captura. A saída JSON contém estoque vigente, entregas, exclusões, saudações, demandas e os denominadores aplicáveis. O relógio da fonte é fixo e a apuração usa janelas civis diárias no fuso do perfil, com limites UTC semiabertos.

O estado `Unavailable` conserva o cursor. O reconhecimento explícito de um passo de indisponibilidade do corpus cria uma transição `GapAcknowledged` com cobertura indisponível e sem contribuição. Um término vazio com cursor inalterado conserva as fronteiras. Para começar em uma fronteira específica, a composição aceita `InitialCursor` opaco e `InitialUtc` pela observação. O primeiro registro da instância determina esses valores e a reabertura preserva a fronteira em uso.

A base, o WAL, o SHM, o arquivo de bloqueio entre processos e os backups ficam em diretórios exclusivos por nome sob `LocalApplicationData\TFI-PERSIST-02`. A conta atual tem controle integral em uma ACL protegida. Caminhos operacionais são fixos e locais. Junctions, links simbólicos e vínculos físicos múltiplos de arquivos de banco são recusados. O laboratório é destinado à máquina de desenvolvimento autorizada.

## Porta, transações e modelo

| Família | Registro persistido |
|---|---|
| Identidade e configuração | `channel_instance`, `database_identity`, `config_version`. Adaptador, canal, instância, cursores, versões, digests, vigência, catálogo e fuso. O snapshot completo fica em memória. |
| Observação e integridade | `logical_event`, `observation`, `delivery`, `revision`, `cursor_transition`. Identidade lógica, sequência interna, observações repetidas, entregas distintas e revisões com fingerprint sintético. A cabeça pode referenciar um tombstone ou uma revisão inconclusiva. |
| Decisões | `derived`, `simulated_alert`. Estados e sinais escalares selecionados do ENG-05, categoria, prioridade, método/versão, atenção validada e intenção simulada. Texto, payload da fonte e nomes de pessoas ficam fora do modelo. |
| Projeção | `projection_work`, `contribution`, `accumulator`. Fila por sequência, chave determinística de contribuição, retração por revisão anterior e saldos persistidos. O estoque e o fluxo têm escopos do catálogo distintos. |
| Governança local | `telemetry` e estrutura de `human_feedback`. A demonstração grava transições de indisponibilidade. A tabela de feedback fica reservada à integração futura. IA fica em `Disabled` com qualidade `NotEvaluated`. |

A composição injeta a porta da fonte em ENG-01 e a porta de estado e escrita no pipeline. ENG-04 resolve as configurações, ENG-02 normaliza e ENG-03 valida somente o histórico das identidades tocadas e dos possíveis donos das entregas. ENG-05 a ENG-08 produzem as decisões e contribuições. ENG-09 reutiliza a validação do envelope em contexto descartável e prepara os campos que entram na fila. O SQLite implementa a materialização incremental dos acumuladores e as retrações. A rota JSON v1 funciona como oráculo de somente leitura no laboratório.

A primeira transação verifica geração e cursor anteriores e confirma as decisões, a fila e o cursor juntos. Conflito e exceção anteriores ao commit preservam a fronteira. A segunda transação aplica contribuições, retrações, consumo da fila e checkpoint analítico juntos. O recorte indexado recarrega o mínimo por identidade, com limite de 2.000 entregas por preparação. O simulador pula ciclos e cenários completos de acordo com seu próprio cursor. Uma falta de base anterior continua inconclusiva, mesmo se o caso corresponder a uma edição ou exclusão válida.

A migração `001` instala o diário e o registro de migrações. A `002` instala identidade de banco, contribuições, acumuladores e governança. A versão é verificada com `application_id`, `user_version` e SHA-256 de cada DDL. Um banco operacional v1 recebe backup consistente verificado antes da migração, e DDL mais registro mudam na mesma transação. A prova histórica v1 e o ledger JSON mantêm seus próprios formatos e são referências de engenharia. Se uma primeira inicialização for interrompida e deixar um arquivo sem a identidade esperada, o laboratório fica preservado para diagnóstico e a nova tentativa usa outro nome.

## Consultar e administrar

```powershell
Import-Module .\src\modules\TFI.Persistence\TFI.Persistence.psd1
$db = Open-TfiPersistence -Name revisao-02
try {
    Get-TfiPersistenceIndicators $db demo-01 -Metric CURRENT_MESSAGE_COUNT -PageSize 10
    Get-TfiPersistenceIndicators $db demo-01 -Category Inconclusive -Method Inconclusive
    Get-TfiPersistenceDiagnostics $db -Checkpoint
    Backup-TfiPersistence $db revisao-02-copia
} finally {
    Close-TfiPersistence $db
}
Restore-TfiPersistence revisao-02-copia revisao-02-restaurada
```

Os filtros de categoria, prioridade, grupo e método retornam recortes que conservam essas dimensões. A categoria e a prioridade ficam nulas quando a contribuição carece de classificação, e o grupo só é gravado se conhecido. O catálogo resumido reproduz a agregação v1. Cada página usa uma transação de leitura, com chave de continuação vinculada à identidade do banco, aos filtros, à geração crítica e à projeção. Se o estado mudar entre páginas, reinicie a consulta. O período seleciona as janelas civis sobrepostas. `Observed` com valor zero, `Unknown`, `Unavailable` e `NotApplicable` são distintos. A cobertura geral continua desconhecida e o resultado informa a disponibilidade atual, o atraso da projeção, as lacunas reconhecidas, a autoria técnica da captura e as fronteiras distintas.

WindowsNative é o padrão e exige o DLL Microsoft de System32, AMD64, assinatura válida e versão efetiva compatível. Embedded exige a opção explícita, SQLite 3.54.1, hash congelado e o pacote já aprovado na raiz protegida. Ambos verificam identidade carregada e PRAGMAs. O provedor fica fixo no processo. Após fechar todas as conexões, a troca usa um novo processo e `-Provider Embedded -VerifiedBackup revisao-02-copia`. A porta verifica a identidade, a integridade e as fronteiras do snapshot antes da troca. Se a política bloquear `Add-Type`, a inicialização falha. Uma ponte própria assinada é a alternativa futura, sujeita a autorização.

O padrão é WAL, FULL, FK e espera de 250 ms. DELETE é opção explícita. O limite padrão por lote é 7, o backlog é limitado e o banco reserva folga para WAL e para a próxima transação. O checkpoint PASSIVE informa frames ainda retidos e permite repetir depois de liberar o leitor. O backup integral usa `VACUUM INTO` e valida integridade e referências. A restauração grava outra raiz e mantém a origem. A retenção disponível expurga somente telemetria anterior à data fornecida, em lotes de até 1.000 linhas. Revisões, contribuições, tombstones e identificadores de deduplicação permanecem sob a política de retenção conservadora, pois o horizonte seguro de replay depende da fonte.

### Capacidade e retomada

`MaxDiskMiB` aceita 32 a 1.024 MiB e tem padrão de 512 MiB, tanto na porta quanto no comando sintético. O SQLite recebe um teto de páginas de um terço do orçamento, arredondado para baixo. A admissão usa um quarto do orçamento para o tamanho lógico do banco e para a soma observada de banco, WAL, SHM e journal. No padrão, são 128 MiB para admissão e 178.954.240 bytes de teto SQLite com páginas de 4 KiB. O padrão comportou o tamanho de 73.150.464 bytes observado no ensaio anterior.

A admissão verifica também a fila de todas as instâncias do banco. A estimativa é de 256 KiB por observação pendente, incluindo o lote candidato, e 16 MiB adicionais livres no volume. A margem é uma estimativa conservadora de trabalho, sem pré-alocar espaço. A verificação ocorre dentro da transação crítica e é repetida antes do commit. Uma recusa conserva cursor, geração e fila.

Projeção, criação de instância e expurgo de telemetria usam a margem de recuperação, sujeita ao teto físico. O orçamento deixa espaço para crescimento do arquivo principal, journal e SHM. A conexão desativa a escrita antecipada de páginas sujas para limitar a geração de journal dentro da transação. Esta decisão admite maior uso transitório de memória, dentro do limite de páginas. A durabilidade continua em FULL. O orçamento se aplica ao conjunto de arquivos da base aberta. Backups ocupam raízes separadas e requerem espaço próprio.

`Get-TfiPersistenceDiagnostics` e o JSON do comando mostram `Capacity` com orçamento, limites, uso lógico e físico, espaço livre, fila, margem estimada e os estados `AdmissionBlocked` e `RecoveryBlocked`. `TFI_DB_DISK_PRESSURE` indica recusa de admissão. `TFI_DB_DISK_RECOVERY_BLOCKED` indica margem insuficiente para uma escrita de recuperação. `TFI_SQLITE_13` indica que o próprio SQLite atingiu um limite de alocação durante a operação. A fila previamente confirmada permanece disponível para nova tentativa.

Em caso de pressão, libere leitores autorizados, avalie o checkpoint e confirme o espaço livre. Fechar as conexões do laboratório permite ao SQLite encerrar o WAL. Preserve juntos os arquivos da base e use a raiz autorizada. Com capacidade suficiente, execute a drenagem sem ler novas chegadas. Informe um orçamento maior somente quando autorizado e compatível com o volume.

```powershell
powershell.exe -NoProfile -File .\src\Invoke-TfiPersistentSynthetic.ps1 -Name revisao-02 -DrainOnly -MaxDiskMiB 512
```

Confirme a fila vazia e a igualdade das fronteiras no JSON antes de reiniciar a admissão. Se o SQLite ou a margem continuarem bloqueando a escrita, mantenha o laboratório fechado até adequar a capacidade.

## Reprodução seletiva

```powershell
$sha = git rev-parse HEAD
$tree = git rev-parse 'HEAD^{tree}'
.\tests\engineering\Invoke-TfiPersistence02.ps1 -ExpectedCommit $sha -ExpectedTree $tree -Stages Capacity,Schema,Recovery,Interop,Complement
```

Para retestar uma parte, use os nomes de `-Stages` correspondentes. O orquestrador verifica a identidade física, UTF-8, parser e ambiente, executa as etapas em processos novos e para na primeira falha. `-IndexCandidate` foi reservado à validação antes do commit com árvore do índice e HEAD em uma das bases autorizadas. Os bancos e backups de teste são mantidos fora do Git para inspeção. Os testes de falha simulam interrupções nos limites do commit e reabertura. Queda de energia e execução corporativa exigem evidências próprias.

A reversão operacional usa um snapshot verificado em outra raiz. Uma eventual reversão do código publicado segue o fluxo de revert revisado. A regressão M9 permanece no marco previsto. A revisão humana e a decisão de publicação precedem qualquer avanço do projeto.

## Evidências em Windows · 03/12/2026

Ambiente de desenvolvimento com Windows 10.0.26300.0, Windows PowerShell Desktop 5.1.26100.9818 x64, .NET Framework Release 534296, FullLanguage e RemoteSigned, sob conta sem elevação e disco fixo. A sincronização foi exclusivamente fast-forward até a base `a59e5ec1fbd098507775f11b0970a1204dcb39fb`, árvore `64825ff11087e6afa35b734dab37d4aaa98b27f5`. O orquestrador confirmou identidade física e codificação de 61 dependências e sintaxe no parser de destino. Os testes listados saíram com código 0 e preservaram o workspace.

| Etapa | Resultado |
|---|---|
| Schema | 16 verificações de migração v1→v2, versão futura, checksum, tipos, integridade e WAL/FULL/FK. Inclui uma chegada e projeção com DELETE explícito. |
| Recovery | 24 verificações, com injeção antes/depois dos commits crítico e analítico, reabertura, conflito de entrega, drenagem idempotente, contrapressão, retenção, leitor longo, contenção e páginas obsoletas. |
| Interop | 17 verificações em três processos. WindowsNative 3.53.4 → Embedded 3.54.1 → WindowsNative 3.53.4, com confirmação de novas chegadas, backup verificado a cada troca, restaurações isoladas, filtros e recusa de token de outro banco. |
| Vertical | 487 verificações no corpus congelado. Compara as dimensões v1, versões, valores, numeradores, denominadores, qualidade, métodos, revisões e identidades das contribuições nos lotes de 1, 3 e 7. |
| Complement | 10 verificações. Fronteira temporal, indisponibilidade com cursor preservado, lacuna sintética explícita e retomada. Demanda P2 projetada e intenção de alerta em estado `Simulated`. |
| Benchmark | 160 verificações. Patamares cumulativos de 100, 500 e 1.000, com reconciliação do indicador a cada lote e aferição da composição real em amostras separadas. |
| Affected | Simulador 50, consolidação v1 48 e consolidação incremental 28. Executados por impacto do salto na fonte e dos exports usados na integração. |

Schema, Recovery, Interop, Vertical e Benchmark foram executados com HEAD na base autorizada e árvore do índice `a3e872d03cd0ee3d7eda1087095c53e28cc75997`. Complement foi executado na árvore `0aa229043367b78622b738babb7544ed2d23a12d`. Entre as duas árvores foram acrescentados o caso complementar, sua seleção no orquestrador e o comando de reprodução. Affected foi executado na árvore `1eb961da8a1dd3e903c82ac3725629a3dff89bed`. Seus motores, casos e fixtures mantiveram a identidade na entrega. Os deltas posteriores dessa validação incidiram nos componentes operacionais de persistência, no orquestrador de PERSIST-02 e na documentação.

Em dois processos com o comando de demonstração, a primeira abertura confirmou e projetou 3 entregas. A reabertura confirmou a quarta entrega, com fronteiras 4/4 e fila vazia. O corpus congelado devolveu 37 observações, 36 entregas distintas, 34 identidades, 36 revisões, 2 correções, 1 exclusão com tombstone, 33 mensagens vigentes e 2 lacunas sintéticas reconhecidas. Nos três tamanhos de lote, a consulta retornou 1 saudação exclusiva em 33 classificações vigentes e 0 demandas observadas. O complemento demonstrou separadamente uma demanda P2 e sua intenção de alerta no mesmo percurso.

### Benchmark focal WindowsNative WAL

A carga de persistência deriva de um envelope real do ENG-08, com identidades sintéticas independentes e lotes de até sete. Os estratos cobrem os lotes que conduzem até cada patamar. A composição real foi medida com três novas chegadas de lote unitário por patamar, na mesma base, em partição separada. A mora registrada é a idade do trabalho lido durante o dreno, a partir do carimbo da transação crítica. A interpretação é focal e restrita à estação e ao corpus.

| Acumulado | Crítica P95 / máximo (ms) | Analítica P95 / máximo (ms) | Consulta P95 / máximo (ms) | Ponta a ponta P95 / máximo (ms) | Atraso máximo (ms) | Backlog máximo |
|---:|---:|---:|---:|---:|---:|---:|
| 100 | 82,02 / 82,02 | 150,80 / 150,80 | 43,37 / 43,37 | 1.632,66 / 1.632,66 | 210,52 | 7 |
| 500 | 71,11 / 90,42 | 165,94 / 238,71 | 4,40 / 4,83 | 1.673,94 / 1.673,94 | 266,73 | 7 |
| 1.000 | 71,46 / 83,67 | 154,92 / 178,41 | 4,08 / 4,87 | 1.665,83 / 1.665,83 | 217,57 | 7 |

| Acumulado | Banco (bytes) | WAL (bytes) | CPU acumulada (ms) | RAM residente / pico (bytes) |
|---:|---:|---:|---:|---:|
| 100 | 8.413.184 | 2.999.392 | 14.250,00 | 178.413.568 / 231.399.424 |
| 500 | 37.101.568 | 3.592.672 | 31.859,38 | 174.297.088 / 231.399.424 |
| 1.000 | 73.150.464 | 3.592.672 | 52.765,62 | 183.185.408 / 231.399.424 |

### Evidência anterior e limites

A referência humana de PERSIST-01 é o SHA `a24eb2e73aa6435331a9e6cc7b638280cc6aad24`, árvore `500df459724889cf6ec002fbbe0aa39939b94d2f`, com parecer em `8fd3d828dc82e44743629bc9f57fef6360689352`. Os executores, SQL, pontes, fixtures e artefatos versionados da prova preservam seus blobs. O núcleo da ponte foi copiado como ponto de partida do runtime para manter a prova reproduzível. A edição operacional acrescenta binding para o PowerShell, paginação, leitura explícita e sanitização. Mudanças futuras da ponte entram no runtime e a prova histórica continua congelada.

ENG-01 a ENG-08, contratos, configuração e fixtures mantêm os blobs da base. O adaptador sintético e ENG-09 têm delta explícito e testes focalizados neste lote. As evidências de PERSIST-01, SEM e PERF permanecem associadas às respectivas referências e condições históricas. A equivalência operacional deste lote cobre o delta de integração e o catálogo v1 nos recortes demonstrados. Os testes de regressão integral continuam previstos no M9.

As interrupções de negócio usam exceções controladas antes ou depois dos commits. Durabilidade sob queda de energia, mudanças externas ao perímetro do laboratório e homologação corporativa exigem atividades próprias. O expurgo de histórico de negócio depende de horizonte seguro de replay. A próxima atividade é a revisão humana da árvore candidata e das evidências antes da decisão de publicação.

### Arquivos do lote

- `.gitattributes`
- `CHANGELOG.md`
- `docs/architecture/ADR-089-PERSISTENCIA-LOCAL.md`
- `docs/engineering/TEST-PLAN.md`
- `docs/engineering/TFI-PERSIST-02-OPERACAO.md`
- `docs/governance/EXECUTION-ENVIRONMENTS.md`
- `docs/project/PROJECT-STATUS.md`
- `docs/project/ROADMAP.md`
- `docs/requirements/REQUIREMENTS.md`
- `src/Invoke-TfiPersistentSynthetic.ps1`
- `src/PersistentSynthetic.ps1`
- `src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1`
- `src/modules/TFI.Consolidation/TFI.Consolidation.psd1`
- `src/modules/TFI.Consolidation/TFI.Consolidation.psm1`
- `src/modules/TFI.Persistence/EmbeddedLoader.cs`
- `src/modules/TFI.Persistence/Journal.ps1`
- `src/modules/TFI.Persistence/Lifecycle.ps1`
- `src/modules/TFI.Persistence/Projection.ps1`
- `src/modules/TFI.Persistence/SqliteBridge.cs`
- `src/modules/TFI.Persistence/Storage.ps1`
- `src/modules/TFI.Persistence/TFI.Persistence.psd1`
- `src/modules/TFI.Persistence/TFI.Persistence.psm1`
- `src/modules/TFI.Persistence/migrations/001.sql`
- `src/modules/TFI.Persistence/migrations/002.sql`
- `src/modules/TFI.PersistentPipeline/TFI.PersistentPipeline.psd1`
- `src/modules/TFI.PersistentPipeline/TFI.PersistentPipeline.psm1`
- `tests/engineering/Invoke-TfiPersistence02.ps1`
- `tests/engineering/Persist02.Benchmark.ps1`
- `tests/engineering/Test-TfiPersistence02.ps1`
- `tests/unit/Test-TfiConsolidation.ps1`

## Correção focal de capacidade · 03/12/2026

A revisão independente tomou como base o commit `91deae29eacc6a52bf9cb4525f97c6a555c39a6d`, árvore `dfa0608e7859e9526398bfc946757aa2dcf5f1c7`, descendente da main remota `a59e5ec1fbd098507775f11b0970a1204dcb39fb`. A execução seletiva usou a árvore `36a3b9d80ddc0a0ab5dc874f151629756de50d59` com HEAD na base da revisão. O gate verificou bytes físicos e codificação de 61 arquivos, parser dos scripts e ambiente. A árvore entregue acrescenta apenas documentação à árvore testada.

| Etapa | Resultado no Windows PowerShell Desktop 5.1 x64 |
|---|---|
| Capacity | 17 verificações. Em 32 MiB, a admissão foi recusada com o cursor e a fila preservados, e uma projeção pendente drenou na margem. Um teste de alocação retornou `SQLITE_FULL` com sete itens ainda pendentes e zero contribuições. A reabertura com 96 MiB drenou sete itens, manteve o cursor e passou na checagem referencial e no dreno idempotente. |
| Schema | 16 verificações, incluindo WAL, DELETE, FULL e integridade. |
| Recovery | 24 verificações de atomicidade, retomada, contenção, checkpoint e retenção. |
| Interop | 17 verificações entre WindowsNative 3.53.4 e Embedded 3.54.1 com backup e restauração. |
| Complement | 10 verificações da integração sintética, lacuna, retomada e intenção simulada. |

Todas as etapas saíram com código 0 e workspace preservado no Windows 10.0.26300.0, PowerShell 5.1.26100.9818, .NET Release 534296, RemoteSigned e FullLanguage, sem elevação. O teste do padrão criou uma base sintética acima dos 73.150.464 bytes do benchmark anterior e confirmou e projetou uma nova chegada após a reabertura. O ensaio de insuficiência atingiu de fato o limite de páginas do SQLite, em vez de preencher o volume da máquina.

Das 714 verificações anteriores, 67 foram reexecutadas por impacto. As 487 verificações diferenciais e as 160 do benchmark mantêm suas referências anteriores. As consultas, regras e materialização preservam sua lógica. A alteração atinge a admissão, o dreno e a medição de latência, razão pela qual as medidas históricas de desempenho seguem vinculadas à sua árvore de execução. A nova prova de capacidade cobre o tamanho observado sem repetir o benchmark completo. As 126 verificações de componentes afetados permanecem reutilizáveis: fonte, ENG-09, suítes dependentes, contratos, configuração e fixtures correspondem fisicamente à árvore registrada de Affected. PERSIST-01, PERF, SEM e a regressão prevista de M9 permanecem nas suas próprias referências e condições.

O delta de execução abrange `src/Invoke-TfiPersistentSynthetic.ps1`, `src/modules/TFI.Persistence/Journal.ps1`, `Lifecycle.ps1`, `Projection.ps1`, `tests/engineering/Invoke-TfiPersistence02.ps1` e `tests/engineering/Test-TfiPersistence02.ps1`. A documentação abrange este guia, `CHANGELOG.md` e `docs/project/PROJECT-STATUS.md`.

A retomada preferencial usa o banco preservado com capacidade adequada. Se a revisão requerer reversão do código, use um revert revisado da correção e abasteça a porta anterior com capacidade compatível com o tamanho da base. A correção preserva o schema. A próxima atividade é a revisão humana do candidato e a decisão de publicação.
