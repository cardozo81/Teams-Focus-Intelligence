# TFI-PERSIST-01 · Candidato de prova transacional local

## Homologação do responsável — 03/12/2026

A recomendação de homologar TFI-PERSIST-01 no perímetro sintético e autorizar TFI-PERSIST-02 foi expressamente aprovada. Preservar evidências; nenhum novo teste da prova por rotina. [Mandato subsequente](TFI-PERSIST-02.md). C e uso real permanecem bloqueados.

**Estado:** prova de viabilidade sintética tecnicamente aprovada; homologada pelo responsável em 03/12/2026; TFI-PERSIST-02 sintético autorizado. Mandato [ADR-089](../architecture/ADR-089-PERSISTENCIA-LOCAL.md) e [issue #13](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/13). B homologada com ressalvas. Base funcional `7fa14618e6c9514b8fabe4e7fe173791041ad399`, árvore `e890600fca5278af03cd1479eb6dcf33255542d2`. Base do candidato `aba419a0861defdaea1fb75da985f4b0ecc7a5e1`, árvore `1679136c098f0417f9b0fa890b368e1a46bcfd25`. Comparação Git: dois commits exclusivamente documentais após a base funcional. Nenhuma alteração em motores, contratos, configurações ou fixtures homologados.

## Parecer técnico conclusivo — 03/12/2026 — gate sintético aprovado

Evidência de console fornecida pelo responsável, não execução independente pelo conector. SHA funcional `a24eb2e73aa6435331a9e6cc7b638280cc6aad24`, árvore `500df459724889cf6ec002fbbe0aa39939b94d2f`. Fast-forward, identidade física do orquestrador e parser aprovados. Windows 10.0.26300.0, Desktop 5.1.26100.9818 x64, .NET Release 534296, RemoteSigned. Marcador final PERSIST01_PENDING_BATCH_OK, exit 0, workspace preservado; tempo total 151,637 s.

| Etapa | Verificações funcionais registradas | Exit esperado/observado | Tempo ms |
|---|---:|---:|---:|
| Seed | 10 | 0 | 5593 |
| CrashCritical | 11 | 91 | 6325 |
| RecoverCritical | 21 | 0 | 4190 |
| CrashProjection | 11 | 92 | 6223 |
| RecoverProjection | 22 | 0 | 5014 |
| PrepareEmbedded | Inspeção e preparação | 0 | 2690 |
| CoreWAL Embedded | 47 | 0 | 6977 |
| CoreDELETE Embedded | 47 | 0 | 6967 |
| Equivalence Embedded | 11 | 0 | 62975 |
| BenchmarkWAL Embedded | 8 | 0 | 13882 |
| BenchmarkDELETE Embedded | 8 | 0 | 19312 |
| EmbeddedRoundTrip | 23 | 0 | 4257 |
| NativeVerify | 22 | 0 | 4222 |

13/13 etapas aprovadas; 241 asserções registradas (120 no ciclo e 121 nos cinco gates Embedded). PrepareEmbedded é gate separado e não é contado como asserção funcional. Exits 91/92 acompanhados dos marcadores corretos. Preservadas 121 verificações WindowsNative de cinco etapas no SHA a79d594f776858db0fce96f95a92ae22f4621183, não reexecutadas. Não somar verificações repetidas como requisitos distintos nem como uma regressão em um único SHA.

### Dependências e integridade

WindowsNative: SQLite efetivo 3.53.4, System32, assinatura Valid e SHA-256 A9148FBBBB59E40E0BE60B6F0F85D286AC55A4558A8A3B1E4CCDCAC41BFACFAB. Embedded: SQLite efetivo 3.54.1 x64, DLL único, caminho confirmado, SHA-256 4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea. Inspeção estática: import normal kernel32.dll, nenhum delay import, 21 APIs exigidas presentes; EMBEDDED_STATIC_OK e EMBEDDED_PREPARED=1. Preparação controlada sem instalação; System.Data.SQLite, NuGet e Python não são dependências do runtime pretendido (Python auxiliar de inspeção na engenharia). Sem afirmação de aprovação institucional ou de disponibilidade universal.

Core Embedded nos dois journals: rollback crítico e analítico, identidade ordinal e por instância, replays, tombstone, cobertura desconhecida/indisponível, outbox simulada, backup/restauração, migração/rollback sintéticos, integridade e contenção aprovados. Equivalence: 37 observações, 11/11 controles focais, não equivalência do catálogo operacional completo. Encerramentos controlados sem Dispose, reabertura, reentrega, dreno sem duplicação, backups pré-troca e interoperabilidade WindowsNative → Embedded → WindowsNative aprovados no mesmo ciclo. A nova chegada no Embedded e o replay no nativo foram reconhecidos; nenhuma projeção pendente ao final.

### Comparação de desempenho

| Medida a 1000 observações | Native WAL | Embedded WAL | Native DELETE | Embedded DELETE |
|---|---:|---:|---:|---:|
| P95 crítica (ms) | 6,388 | 6,694 | 9,527 | 9,196 |
| P95 projeção (ms) | 4,675 | 4,878 | 7,200 | 6,991 |
| P95 atraso (ms) | 15,782 | 16,844 | 24,746 | 23,790 |
| Máximo atraso (ms) | 59,725 | 60,276 | 641,508 | 605,282 |
| Wall (ms) | 9373,0 | 9853,8 | 15333,8 | 15275,0 |
| Consulta focal máx. (ms; N=3) | 2,743 | 2,765 | 2,886 | 2,941 |
| Banco (bytes) | 593920 | 593920 | 614400 | 614400 |
| WAL (bytes) | 4190072 | 4190072 | 0 | 0 |
| RAM pontual (bytes) | 108908544 | 109539328 | 108236800 | 109096960 |

Todos os alvos preliminares atendidos em ambos os provedores. Máximo de três pendentes e zero nos patamares. WAL Embedded estabilizou nos patamares 500/1000, assim como Native. Core Embedded WAL permitiu commit com leitor ativo (busy=False; 84,508 ms), DELETE bloqueou conforme esperado (busy=True; 1204,732 ms), preservando cursor e permitindo retentativa. WAL reduz wall no Embedded em cerca de 35,5% frente a DELETE. Diferenças entre provedores pequenas neste ensaio único, sem inferência de superioridade estatística. P95 de consulta não robusto com três amostras; RAM pontual não representa pico. Não extrapolar para jornada prolongada ou eventos simultâneos.

### Decisão recomendada e lacunas

**Parecer GO para homologação da prova de viabilidade sintética e autorização subsequente de TFI-PERSIST-02**, com WindowsNative padrão, WAL preferencial e synchronous=FULL; Embedded opcional explícito, sem fallback silencioso, mantendo a ponte compartilhada. Não há novo reteste impeditivo dentro do perímetro de PERSIST-01. A homologação do responsável e autorização expressa de PERSIST-02 permanecem pendentes; C, dados reais e IA operacional continuam bloqueados.

- Integração operacional: catálogo completo, contratos/cursores, idempotência ponta a ponta e retomada; validação de migrações, coexistência/migração JSON, retenção/expurgo, limites/backpressure, consultas e snapshots prolongados, checkpoints WAL, backup/restauração, falhas de negócio em pontos pertinentes. Não presumir que o hash da DLL nativa seja universal.
- Antes da implantação corporativa: política efetiva, versão e capacidades, assinatura/procedência e avisos/licenças de distribuição Embedded; aprovação institucional, proteção da raiz e eventual ponte própria pré-compilada e assinada se Add-Type for bloqueado. Não contornar controles; se nenhuma alternativa autorizada funcionar, bloquear a persistência.
- Limites da prova: saída controlada do próprio processo sem Dispose não equivale a queda elétrica, perda física, kill externo ou teste em todas as instruções; não garante spill antes da saída. Backup VACUUM INTO é consistente no cenário, não incremental; incremental é evolução condicionada a necessidade demonstrada. Recuperação e desempenho de jornada real permanecem gates posteriores, não impedimento para integração sintética.

Não publicar logs brutos, caminhos pessoais, bancos ou binários. Este encerramento é documental; não altera código, fixtures ou contratos. Não solicitar repetição das 13 etapas ou das cinco anteriores sem impacto demonstrado. Preservar regressão final M9.

## Histórico — lote candidato de pendências — Embedded reduzido e ciclo de recuperação/interoperabilidade

Base funcional WindowsNative aprovada: `a79d594f776858db0fce96f95a92ae22f4621183`, árvore `ea0deab61a7e99efce4fed0a7e26bc3803deffdd`. Base documental do delta: `cfc309851093d180226baa95361262a304a961a8`, árvore `3710a840f66f23db607773f98a38026c4f304db2`. Decisão de engenharia dentro do ADR-089: reduzir Embedded a um único SQLite oficial `sqlite3.dll` 3.54.1 x64, mantendo a ponte própria comprovada no nativo. O pacote System.Data.SQLite autenticado anteriormente não será extraído ou carregado. O SHA-256 do DLL embarcado permanece `4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea`; SHA3-256 do ZIP conferido novamente na publicação oficial. O carregador próprio pré-carrega o caminho absoluto com LOAD_LIBRARY_SEARCH_SYSTEM32 antes das chamadas SQLite e valida a identidade efetiva. Preservar marca de origem; não alterar políticas, PATH, instalar, usar rede, elevar ou desbloquear. A licença do núcleo é domínio público segundo https://sqlite.org/copyright.html; revisão institucional dos avisos do binário e da autorização de distribuição permanece obrigatória. O diagnóstico estático exige imports Windows permitidos e disponíveis, delay imports, arquitetura AMD64, ausência de CLR, 21 exports concretos da ponte e os hashes oficiais/observados. Sem acesso ao ZIP local pelo conector; resultados da inspeção são pendentes de execução humana. O Python já disponível é usado somente na engenharia.

| Gate | Evidência exigida |
|---|---|
| Seed | Banco sintético novo, ACL exclusiva, chegada 1 confirmada/projetada e reconciliação |
| CrashCritical | Escritas SQL sintéticas em transação crítica sem commit; marcador TFI_CRASH_ARMED=Critical e saída 91 do próprio processo filho, sem finally/Dispose |
| RecoverCritical | Estado anterior íntegro, reentrega aceita, replay idempotente, chegada 2 durável e projeção pendente |
| CrashProjection | Escritas SQL sintéticas em transação analítica sem commit; marcador TFI_CRASH_ARMED=Projection e saída 92 do próprio processo filho |
| RecoverProjection | Fronteira analítica anterior, dreno único, reconciliação e backup consistente antes da troca |
| PrepareEmbedded | Inspeção estática, ACL, extração somente do DLL já obtido, identidade e marca de origem preservadas |
| Core WAL / DELETE Embedded | Validação dos tipos, parâmetros, transações, journals, backup, migração sintética, contenção e reconciliação no motor alternativo |
| Equivalence WAL Embedded | Comparação focal com JSON, mesmas 37 observações; não reexecutar suítes dos motores |
| Benchmark WAL / DELETE Embedded | Patamares 100/500/1000 e mesmos alvos preliminares |
| EmbeddedRoundTrip | Abrir banco fechado pelo nativo, conferir estado, reconhecer replay, gravar e projetar chegada 3, conferir backup anterior e criar/validar backup pré-retorno |
| NativeVerify | Abrir banco fechado pelo Embedded, reconhecer replay e confirmar estoque, cursores, integridade e legibilidade do backup pré-retorno |

O orquestrador `tests/engineering/Invoke-TfiPersistencePending.ps1` executa 13 etapas em sequência, processos PS5.1 separados, interrupção no primeiro resultado inesperado, mutex local, SHA/árvore e workspace limpo, identidade do executor, marker e exit esperados. `-AuthorizeEmbedded` confirma apenas uso em laboratório autorizado; não representa aprovação corporativa. Guarda LifecycleId para diagnóstico e eventual retomada seletiva com StartAt sob revisão do estado; nunca repetir automaticamente etapa de ciclo já parcialmente confirmada. Laboratórios e backups retidos, sem dados reais. Os exits 91 e 92 são esperados apenas com os marcadores correspondentes; não são falhas da suíte.

Reutilizar evidência WindowsNative intacta: ponte C#, esquema, binding nativo, funções de domínio e bloco de carregamento nativo preservados; seletor/abertura compartilhada simplificados, adicionando guarda de seleção única. Novos controles de ciclo exercitam a composição nativa sem repetir Core/Equivalence/Benchmark já aprovados. Testes Embedded ainda não executados; comparar medidas por provedor sem extrapolar. Encerramentos simulam transações SQL abertas e saída do processo sem Dispose, não crash injetado em cada instrução de negócio nem prova de falha de energia; não demonstram spill obrigatório de páginas antes da saída. Backup segue VACUUM INTO, não backup incremental. Nenhuma execução Windows, compilação ou autenticação adicional foi realizada pelo conector. TFI-PERSIST-02, C, coleta real e IA permanecem bloqueados.

## Resultado humano consolidado — WindowsNative aprovado na prova focal

Referência funcional `a79d594f776858db0fce96f95a92ae22f4621183`, árvore `ea0deab61a7e99efce4fed0a7e26bc3803deffdd`. Windows 10.0.26300.0, Desktop 5.1.26100.9818 x64, .NET Release 534296, RemoteSigned, SQLite efetivo 3.53.4 de System32 com identidade conferida. Todas as cinco etapas exit 0, workspace preservado. Core WAL 47/47 (3669 ms); Equivalence WAL 11/11 (60790 ms, 37 observações, 42 arquivos conferidos); Core DELETE 47/47 (5100 ms); Benchmark WAL 8/8 (11560 ms); Benchmark DELETE 8/8 (17747 ms). Lote das quatro últimas etapas: 95861 ms. Total 121 verificações aprovadas em cinco etapas, não 121 requisitos distintos; não somar os 34 casos do candidato anterior. Equivalence focal confirma apenas as dimensões comparadas, não catálogo completo nem migração operacional.

| N cumulativo | Journal | P95 crítica ms | P95 projeção ms | P95 atraso ms | Max atraso ms | DB bytes | WAL bytes | RAM bytes | CPU ms | Wall ms |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 100 | WAL | 6,678 | 4,310 | 26,863 | 59,725 | 131072 | 4161232 | 119156736 | 1453,1 | 1124,9 |
| 500 | WAL | 6,413 | 4,633 | 16,072 | 59,725 | 339968 | 4190072 | 119767040 | 4828,1 | 4809,0 |
| 1000 | WAL | 6,388 | 4,675 | 15,782 | 59,725 | 593920 | 4190072 | 108908544 | 9125,0 | 9373,0 |
| 100 | DELETE | 11,955 | 7,633 | 34,537 | 69,564 | 135168 | 0 | 106991616 | 1875,0 | 1644,1 |
| 500 | DELETE | 9,556 | 7,322 | 25,177 | 112,670 | 360448 | 0 | 107839488 | 6750,0 | 7364,2 |
| 1000 | DELETE | 9,527 | 7,200 | 24,746 | 641,508 | 614400 | 0 | 108236800 | 13093,8 | 15333,8 |

Nos dois journals, máximo de três pendentes e zero nos patamares, reconciliação e integridade aprovadas. WAL a 1000: máximos crítica 33,857 ms e projeção 39,926 ms; DELETE 409,542 ms e 219,586 ms. Consultas (N=3, sondagem, não P95 robusto): máximos 2,743 e 2,886 ms. Contenção Core WAL: busy=False, 18,679 ms com snapshot antigo preservado; DELETE: busy=True, 1174,634 ms, cursor intacto e retentativa aprovada. Todos os alvos preliminares de latência da prova atendidos. WAL preferencial (37–39% menor wall no patamar final, menor atraso e escrita sem bloquear leitor no cenário), DELETE opção técnica sujeita a política; não tratar a diferença como benchmark isolado de ENG-07/09 ou extrapolar para jornada/volume real. WAL estabilizou nos dois últimos patamares observados; não é garantia de limite sob leitor longo. CPU/RAM são medidas do processo de ensaio; RAM pontual, não pico. Nenhum componente SQLite externo usado.

Parecer parcial favorável a WindowsNative + WAL, sem homologação operacional. Preservar todos os resultados; não repetir as cinco etapas sem impacto. Próximo gate: completar inspeção estática do candidato Embedded (CLR e importações nativas, licenças, avisos e política); preparar pacote restrito somente depois de aprovado e validar Core/Equivalence/Benchmark do backend alternativo e interoperabilidade. Em paralelo de planejamento, mas sem executar outra atividade concorrente, fechar lacunas materiais de encerramento abrupto em processo filho exclusivamente sintético, backup consistente e troca de provedor, sem acesso real, sem exigir repetição de corpus/benchmarks nativos intactos. Não afirmar durabilidade contra falha de energia, aprovação corporativa, adoção, TFI-PERSIST-02 ou C. Nenhum teste adicional executado pelo conector.

## Reteste focal Inventory — identidade física do SQL

Na primeira execução humana do candidato `05e6ce308b4bc1cd39c9b351fc585b0dee97601c`, o fast-forward e a identidade do executor foram aprovados. Inventory interrompeu com exit 1 na comparação física de `schema-v1.sql`, antes do inventário de dependências, carregamento de DLL ou criação do banco. O blob remoto `eee406e12d9a61eafc3b5641e0b6243060513b49` contém 114 LF, sem CR ou BOM. `.gitattributes` não fixava EOL para SQL; conversão de checkout para CRLF é hipótese causal a confirmar pelos bytes locais. Fixar `*.sql text eol=lf`, preservando integralmente o blob e a exigência de identidade física. Caso o checkout existente retenha CRLF, normalizar somente esse arquivo após comprovar que a transformação CRLF→LF reproduz exatamente o hash Git esperado e que o workspace está limpo. Divergência de conteúdo ou outra origem bloqueia o reteste. Não alterar configuração Git global, não repetir suítes históricas, não executar Core/Equivalence/Benchmark ainda. Reexecutar apenas Inventory e registrar o resultado. Nenhum teste funcional executado por esta correção.

## Evidências humanas e mudança de prioridade em 03/12/2026

- Inventory exit 0 em `dd08822b8a8cccceeefa92bdd891e03bc185c362`, árvore `de91cfc1b00b5f4a30c82494ea5392871df6fc5b`: Windows 10.0.26300.0, Desktop 5.1.26100.9818 x64, .NET Release 534296, RemoteSigned; CRLF/índice solucionados, 3 arquivos com identidade física conferida, workspace limpo. Sem DLL carregado. [Evidência](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/13#issuecomment-7382536244).
- Autenticação preliminar do candidato embarcado: NuGet CLI 8.0.0.137 Authenticode Valid Microsoft, verify -All exit 0, assinatura Repository NuGet.org by Microsoft, proprietário SQLite. Pacote gerenciado SHA-256 `5D5AA9ACF03599C0EDFCE25DE9B4D10B3C40A1F2D551F4A91DDDBCCCE58A2F59`; ZIP nativo SHA-256 `F436F53AD8F965AF43F3817B42C99C0689E6787F6B7ACE208FE38DAB7FFC4971`; SHA3-256 corresponde ao publicado. DLL gerenciado `833f96850d8fae7aa30398a2ec5a048f34aa2cca0391469019a5cb64bfcfc7ef` (398336 bytes, PE 0x14c; flags CLR pendentes), nativo `4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea` (3519488 bytes, AMD64). Inspeção exit 0, sem extração/carregamento. Licenças, dependências transitivas, compatibilidade e autorização de carregamento ainda exigem gate. [Registro](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/13#issuecomment-7382896541).
- Diagnóstico WindowsNative: winsqlite3.dll System32, versão de arquivo/produto 3.53.4, assinatura Valid Microsoft Windows, SHA-256 `A9148FBBBB59E40E0BE60B6F0F85D286AC55A4558A8A3B1E4CCDCAC41BFACFAB`, FullLanguage, RemoteSigned, sem carregamento. O responsável determinou usar SQLite nativo prioritariamente, com Embedded opcional. [ADR-089](../architecture/ADR-089-PERSISTENCIA-LOCAL.md) prevalece sobre a estratégia histórica exclusivamente embarcada abaixo.

Próximo delta: porta comum para ambos os modos, prova de integração nativa sem dependências SQLite de terceiros, seleção explícita e diagnóstico fail-closed. Preservar o esquema SQL e a lógica de transação/projeção sempre que possível; adaptar apenas a fronteira hoje acoplada a ADO.NET. Não repetir Inventory antigo ou a autenticação dos mesmos bytes sem mudança material; validar identidade de cada novo arquivo e capacidade real do novo backend. Testar Core/Equivalence/Benchmark seletivamente em cada candidato, incluindo troca controlada de modo e compatibilidade de dados. Nenhum teste funcional de persistência foi executado ainda. Não solicitar novas instalações ou downloads antes da prova nativa.

## Core WindowsNative WAL — correção focal de parâmetros PSObject

Execução humana no SHA `9fb0bcc6f57a1d14d6d9ee0117ad783905b33767`, árvore `9ffa6cf964151dc70e2b5f70dbb38c505f1e30ad`: Windows Desktop 5.1 x64, SQLite efetivo 3.53.4 de System32, assinatura e SHA-256 conferidos, compilação e carga da ponte aprovadas. Casos 1–34 aprovados, incluindo rollback crítico/analítico, replay, cursores, consolidação e FK. Exit 1 após caso 34, durante início da etapa de backup: a ponte rejeitou parâmetro CLR System.Management.Automation.PSObject; tempo 3757 ms, workspace preservado. Hipótese causal específica: valor de caminho retornado por Join-Path e retido no hashtable de VACUUM INTO. Corrigir a fronteira PowerShell/C# desembrulhando BaseObject antes do binding, mantendo tipos, NULL e rejeição de valores não suportados. Sem conversão para string, alteração de SQL, ponte C#, esquema ou regras de domínio. Acrescentados dois casos focais: caminho de cmdlet/Int64 encapsulado/NULL e rejeição de DateTime. Reexecutar apenas Core WAL em laboratório novo (mesma suíte integrada, fronteira comum a todos os binds; 34 resultados anteriores preservados no SHA original, não somados ao novo total). Backup/migração/contenção ainda não demonstrados. Nenhum teste executado pelo conector. Core DELETE, Equivalence, Benchmark, Embedded e troca de provedor pendentes. Não executar suítes históricas nem avançar adoção.

## Candidato WindowsNative — integração focal

Implementada ponte C# própria `tests/engineering/persistence/WindowsNativeBridge.cs`, compilada pelo Add-Type do .NET Framework já existente somente no laboratório de desenvolvimento. P/Invoke com busca System32, sem instalação, sem DLL SQLite de terceiros, sem alterar política. Executor aceita `-Provider WindowsNative` (padrão) ou `Embedded`; exige SHA-256 nativo da estação previamente observado e assinatura Microsoft Windows, verifica o módulo efetivamente carregado, versão real >=3.51.3 e <4, processo limpo e FullLanguage. O limite de versão é conservador para a prova WAL, não garante ausência de vulnerabilidades. Embedded preserva a seleção anterior e as verificações de hashes. O módulo de prova compartilha abertura, esquema, consultas, transações e regras de chegada/projeção; a ponte trata parâmetros nomeados, NULL, Int64, REAL e UTF-16, finalização de statements e rollback no Dispose de transação. Não é ADO.NET geral, não suporta BLOBs ou parâmetros posicionais; não é runtime operacional. Não habilita extensões SQLite. O gate Core nativo acrescenta seis verificações específicas da porta (Unicode parametrizado, Int64, NULL/vazio/REAL, parâmetro ausente, múltiplas linhas e recuperação após erro). Reutiliza casos Core já preparados, ainda não executados. Primeira execução humana: Core WindowsNative WAL em processo limpo, sem uso de pacotes embarcados. Se aprovado, Core DELETE para contenção, Equivalence e Benchmark focais; Embedded e troca de backend ainda exigem validação própria. Não repetir Inventory anterior nem suítes homologadas. A política corporativa pode bloquear Add-Type, compilação temporária ou P/Invoke: não contornar; alternativa de distribuição de ponte própria previamente compilada/assinada fica para avaliação e não é implementada nesta prova. Nenhum teste Windows/compilação C# executado pelo conector; somente revisão estática e verificação do delta. Sem adoção, TFI-PERSIST-02 ou C.

## Decisão de provedor e dependências (candidato embarcado original)

| Componente | Versão e origem | Licença, dependência e identidade |
|---|---|---|
| System.Data.SQLite | [2.0.4, pacote oficial NuGet](https://www.nuget.org/packages/System.Data.SQLite/2.0.4), assembly de lib/net471 | Public Domain conforme página do pacote; alvo .NET Framework 4.7.1, sem dependências NuGet declaradas nesse alvo. Versão do assembly e SHA-256 dos bytes efetivamente aprovados: pendentes. |
| SQLite nativo x64 | [SQLite 3.54.1, distribuição oficial Windows x64](https://sqlite.org/download.html), arquivo sqlite-dll-win-x64-3540100.zip | [Domínio público](https://www.sqlite.org/copyright.html). SHA3-256 oficial do ZIP: `c2d09c8babb9399277055c057c97a53f1ffd7c5f11d0c1f2118ffdfa39f2daa4`. SHA-256 do DLL e dependências nativas efetivamente utilizadas: pendentes de verificação. |
| Windows / .NET Framework | Desktop 5.1 x64, .NET Framework 4.7.1 ou superior | Componentes do ambiente existente; confirmar Release, política, caminho, capacidade de carregamento e eventual dependência nativa ausente, sem instalar. |

O mantenedor [documenta a separação ADO.NET/PInvoke e a possibilidade de renomear sqlite3.dll oficial para e_sqlite3.dll](https://system.data.sqlite.org/home/info/1549bed217c73c3654a00db221cbe66d69582c93). A série 2.x evita o interop misto anterior. A versão nativa escolhida é posterior à [correção WAL-reset 3.51.3](https://www.sqlite.org/releaselog/3_51_3.html); o executor exige exatamente 3.54.1 efetivamente carregada. Não presumir inexistência de outras vulnerabilidades. Antes de executar, confirmar política de dependências e avisos de segurança vigentes. ESE requer wrapper e camada própria de consultas; LocalDB implica provisionamento; journal próprio teria maior risco de implementação. Não iniciar alternativas enquanto não houver evidência de inviabilidade do candidato prioritário.

**Bloqueio de procedência:** o conector consultou metadados e checksum publicado, não recuperou os binários para validar seus bytes. Não inventar hashes. Em máquina de desenvolvimento autorizada, obter os dois artefatos por canal oficial separado, verificar autenticidade do pacote NuGet por ferramenta/processo aprovado (assinatura, versão, licença e cadeia de confiança), verificar SHA3-256 do ZIP com ferramenta aprovada já disponível e inspecionar dependências x64. Não confundir SHA3-256 com SHA-256. Sem essa verificação, permanecer em Inventory. Não desabilitar verificações ou instalar ferramentas automaticamente. Extrair apenas o assembly net471 e o DLL x64 (renomeado conforme mantenedor) para `C:\IA-PROJETOS\dependencies\TFI-PERSIST-01`, fora do Git e de clientes, com ACL restrita, sem GAC, instalador, desbloqueio de arquivos, elevação ou alteração de política. Não executar DLLs da pasta de downloads. Registrar SHA-256 dos dois DLLs a partir dos artefatos autenticados, versões, dependências, avisos/licenças e fonte em inventário local aprovado. Não tratar um hash calculado de arquivo de origem desconhecida como autenticação. Fornecer ao executor os hashes aprovados separadamente; não são segredos. O gate de adoção exige congelar esses valores e evidências. Nenhum binário ou banco será commitado.

## Implementação e fronteiras

Código isolado em `tests/engineering/persistence/`: esquema SQL v1, módulo sem efeitos na importação e executor `tests/engineering/Test-TfiPersistence01.ps1`. É prova de engenharia, não novo motor operacional. O fluxo recebe metadados derivados sintéticos, sem texto original. Identidade por instância com comparação binária, delivery separado de revisão e observação. A transação crítica grava revisão/cabeça, decisão de atenção reduzida, intenção simulada, trabalho de projeção e cursor numérico sintético; replays antigos não avançam posição e observações novas de entregas repetidas avançam apenas a fronteira. A transação analítica drena uma observação por vez, retrai o estoque anterior, atualiza acumuladores e cursor. A visão SQL expõe cobertura desconhecida e diferença de fronteiras. A equivalência usa uma partição do corpus existente e compara somente entregas, replay, revisões, identidades, estoque e termos da razão vigente de saudações; não reexecuta suíte histórica. A origem de grupos dessa comparação é fictícia porque o envelope escolhido não fornece ID de grupo.

O esquema usa chaves compostas, STRICT, parâmetros, foreign_keys por conexão, synchronous=FULL e WAL ou DELETE. Nenhuma execução externa de alertas. Um único escritor; segundo leitor apenas no teste controlado. Dados em raiz exclusiva com ACL da identidade local em LocalAppData, fora do repositório; diretório e artefatos de cada execução são mantidos para inspeção, não expurgados automaticamente. Não copiar banco isolado com WAL ativo. Backup focal por VACUUM INTO, restauração em arquivo separado; avaliar a API de backup incremental antes de adoção. A migração demonstra DDL e user_version transacionais, bloqueio de versão desconhecida e preservação do v1, não converte o estado JSON operacional.

## Matriz de impacto e gate seletivo

| Componente | Alteração | Evidência preservada | Testes novos necessários | Justificativa |
|---|---|---|---|---|
| Provedor / DLL | Dependência nova, externa | Nenhuma evidência anterior de carregamento | Inventory, versão, hash aprovado, origem, caminho, PS5.1 x64 | Compatibilidade e segurança eliminatórias |
| Esquema / transação crítica / analítica | Nova prova isolada | ENG-01 a ENG-09 e contratos por seus SHAs | Core: cursor, rollback, replay, revisões, tombstone, FK, saldo, status, partição, outbox, backup, migração, contenção | Integridade nova, risco material |
| Composição com JSON | Leitura de corpus e motores intactos | SEM-02 e suites anteriores intactas | Equivalence: uma geração de 37 observações e comparação de subconjunto | Equivalência focal, sem regressão integral |
| Capacidade | DB sintético em crescimento | PERF-01 a PERF-04 como contexto não diretamente comparável | Benchmark: patamares cumulativos 100/500/1000, chegada individual e drenagem de até 3, WAL/DELETE | Medir custo e atraso reais do novo armazenamento |
| Reporting, IA, fonte real, multicanal | Nenhuma | Evidências e gates anteriores | Nenhum | Fora do mandato |

Executar primeiro Inventory quando as dependências não estiverem autenticadas. É inventário somente leitura, sem DLL carregado, banco ou execução de motores. Com hashes aprovados, usar processo limpo PS5.1 x64 sem perfil; executar Core em WAL e DELETE (a semântica de journal e recuperação difere), Equivalence uma vez em WAL, Benchmark em WAL e DELETE para comparação. Cada etapa é independente e permite reteste exclusivo. Comandos, SHAs e árvore do candidato são fornecidos pelo arquiteto no gate local; conferir bytes e parser antes de executar o próprio executor. O executor confere novamente somente seu delta e, na equivalência, as dependências transitivas do corpus. Capturar marcador PERSIST01_STAGE, exit code, versão efetiva, casos e workspace; não interpretar INVENTORY_ONLY como aprovação funcional.

## Critérios e limites para decisão

- Bloqueio absoluto se falhar origem/hash/licença/política, carregamento, integridade, rollback, replay, comparação focal, proteção da raiz, migração ou restauração. Não adotar se houver saldo divergente ou avanço de cursor sem confirmação.
- Alvos preliminares propostos (não medições): P95 crítica <= 250 ms e P95 analítica <= 500 ms no patamar de 1000, atraso máximo <= 2 s na pequena rajada, consulta focal <= 500 ms, sem crescimento descontrolado de WAL ou RAM. Registrar CPU, RAM, bytes e latências. Consulta tem apenas três amostras por etapa; tratar como sondagem, não estimativa robusta de P95.
- O teste de interrupção é falha induzida antes do commit com descarte/fechamento e reabertura, não desligamento abrupto de máquina ou comprovação de durabilidade diante de falha de hardware. O banco não implementa catálogo completo de métricas, histórico completo de classificação, versionamento de configuração como entidade, checksum interno de migração, retenção/expurgo, criptografia, cursor opaco da fonte, vínculo de agenda, reconciliação de entrega externa ou integração de produção. Comparação ordinal é igualdade de identidades válidas, não ordem lexicográfica UTF-16. O mapeamento focal pressupõe envelope confiável dos motores; não substitui sua validação.
- A validação local é pendente; revisão estática não é prova de compatibilidade. Caso falte dependência aprovada, bloquear o carregamento; caso haja falha, corrigir somente o delta correspondente. Parecer final de adoção exige resultados, avaliação de lacunas materiais (inclusive backup incremental, encerramento abrupto, integridade e limites representativos), inventário congelado e decisão do responsável. TFI-PERSIST-02, C, fontes reais e IA seguem não autorizados. Rollback de código por revert controlado; bases sintéticas próprias permanecem isoladas.
