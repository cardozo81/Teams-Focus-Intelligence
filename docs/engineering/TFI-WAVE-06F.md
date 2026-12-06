# Onda 6F — continuidade operacional sintética

A Onda 6F usa o mesmo supervisor, projeções, adaptadores simulados, SQLite schema 6, provedor WindowsNative e 13 visões. O gate técnico 6C/6D/6E foi concluído separadamente sobre os artefatos originais. [Registro da 6E](TFI-WAVE-06E.md).

## Retomada e configurações

O lançador registra a revisão por SHA-256 dos bytes, cria o banco e publica o vínculo privado antes da primeira aquisição. O vínculo identifica o laboratório, o banco e o pacote. A retomada lê a revisão imutável e verifica o vínculo, a identidade interna do SQLite e suas migrações sob a exclusividade do laboratório antes de configurar a conexão de escrita. O supervisor volta aos cursores, fronteiras e decisões persistentes. O ciclo de IA conserva o mesmo identificador contábil nas retomadas do laboratório e mantém as reservas, cotas e cobranças já registradas.

A primeira comparação com orçamento restritivo identificou três trabalhos com disposição diferente entre as execuções sequenciais contínua e retomada. A rotação das fontes mudou a ordem de inserção na fila após a pausa. A 6F passou a ordenar os trabalhos já disponíveis por identidade canônica antes de aplicar os limites. O contraste entre modos verifica o núcleo determinístico. A ordem de disponibilidade dos trabalhos continua podendo variar na execução concorrente.

Os arquivos de configuração ficam em `%LOCALAPPDATA%\TFI-Operational`, com ACL privada do usuário e verificação de reparse points e hard links. O registro usa arquivo temporário irmão, flush e publicação por rename sem sobrescrever. Arquivos ainda não publicados ficam fora do histórico. A verificação de hash detecta alteração em uma revisão publicada. Uma falha antes da primeira publicação do vínculo pode deixar um banco recém-criado sem vínculo. Nesse estado a operação é iniciar outro laboratório pelo pacote registrado. Os laboratórios anteriores à onda continuam com seu fluxo original, sem adoção de vínculo por inferência.

No Windows PowerShell Desktop 5.1 x64, sem elevação, partindo da raiz:

```powershell
$op = '.\src\Invoke-TfiOperationalConfiguration.ps1'
$package = '.\config\operational.bundle.synthetic.example.json'
$plan = & $op -Action Inspect -Path $package
$run = & $op -Action Run -Path $package -ExpectedFingerprint $plan.Fingerprint -MaxPolls 1
& $op -Action Status -Lab $run.Name -ExpectedDatabaseId $run.DatabaseId
$ended = & $op -Action Resume -Lab $run.Name -ExpectedDatabaseId $run.DatabaseId -ExpectedFingerprint $plan.Fingerprint -MaxPolls 100
```

Guarde o nome, a identidade e o SHA-256 exibidos pelo lançador antes de uma eventual interrupção. `-MaxPolls` limita a sessão. Em console interativo, `-MaxPolls 0` permite encerrar com **S**. O supervisor invalida aquisições pendentes de confirmação, drena o trabalho já admitido e fecha a conexão. Retornos fora da fronteira corrente continuam descartados pelo supervisor. A sessão também termina quando todas as fontes concluem o corpus ou esgotam as retentativas.

`Register -Path ... -ExpectedFingerprint ...` publica somente a revisão. `History` mostra as revisões e hashes. `Compare -PreviousPath ... -Path ...` compara seções. `Run -ExpectedFingerprint ...` seleciona uma revisão arquivada para iniciar outro laboratório. Essa é a reversão de configuração. A restauração do banco segue o procedimento SQLite já existente e cria outra identidade, que não satisfaz o vínculo de retomada.

## Saúde e preferências

Operação e preferências apresenta as quatro fontes físicas, a associação da agenda compartilhada, disponibilidade, cobertura, fronteiras, backlog, capacidade e saldo simulado por laboratório. CPU, memória, latência, última aquisição bem-sucedida, falhas e retentativas descrevem a sessão que publicou o HTML. `Status` abre um snapshot privado de leitura. O campo desconhecido permanece nulo quando não existe medição. P50, P95 e P99 usam mínimos de 2, 20 e 100 amostras, respectivamente, com limite de 10.000 por etapa.

O editor mantém bundles 1.0 e permite optar pelas preferências 1.1. Modos por canal, prioridades, vigência de grupos e silêncio em horário de São Paulo afetam uma simulação sobre os sinais determinísticos no estoque processado. Eventos de agenda compartilhados podem ocorrer nas duas superfícies. A simulação não cria alertas persistentes nem altera evidência, classificação ou políticas de IA. A página mostra o resultado separado das decisões operacionais existentes.

## Gate seletivo

`tests\engineering\Test-TfiWave06F.ps1` cobre o caminho efetivo pelo lançador, a identidade e o histórico privado, recusa de divergência, exclusividade, equivalência contínua e retomada, descarte de retorno obsoleto, comparação sequencial e concorrente, orçamento, falha isolada, simulação e Chrome real. A comparação mantém decisões, revisões e projeções, com exclusão do timestamp de processamento da decisão de atenção. As três volumetrias são checkpoints crescentes do mesmo corpus sintético. São medições de engenharia da sessão, sem extrapolação para a capacidade corporativa.

Na amostra de lote 7 e backlog máximo 14, os checkpoints sequenciais acumularam 27, 56 e 100 observações de trabalho. O corpus final reconciliou 8 observações Teams, 58 Outlook e 34 agenda. Os tempos descrevem cada trecho do supervisor, com publicação periódica quando ocorre, e excluem a validação do pacote e a publicação final. Os bytes incluem WAL e arquivos auxiliares, por isso podem diminuir após checkpoint. A primeira etapa inclui o aquecimento.

| Trecho sequencial | Observações acumuladas | Bytes SQLite | Tempo do supervisor | CPU | Pico residente amostrado |
|---|---:|---:|---:|---:|---:|
| Execução até o primeiro limite de ciclos | 27 | 3.124.296 | 72.115 ms | 61.906 ms | 247.201.792 bytes |
| Primeira retomada | 56 | 1.604.016 | 3.657 ms | 4.281 ms | 277.078.016 bytes |
| Retomada até o fim do corpus | 100 | 1.863.576 | 4.453 ms | 4.531 ms | 263.507.968 bytes |

O Chrome valida uma cópia byte a byte do relatório publicado no perfil temporário. O verificador registra SHA-256, conferência de CSP, conexão, resposta à requisição local, carregamento, execução, tráfego HTTP e encerramento. O diagnóstico observou atrasos antes da resposta do arquivo local, com prazos mantidos.

### Resultado em 06/12/2026

Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64, WindowsNative, Node 24.17.0 e Chrome 158.0.8127.108. `TFI_6F_OK`, exit 0. Foram 35 verificações nativas, build reproduzível e 17 verificações no Chrome, com CSP válida, zero erros JavaScript, zero HTTP e encerramento confirmado. O laboratório `wave05-ai-8f220fcc3e2c41b1892b1f11b11dc855` preserva o HTML validado após a retomada idempotente, em `reports\multichannel.html`, SHA-256 `f89301ca4129c296fd96902f8d533b4c300f1933cd6eda66218a532081637641`.

Os modos sequencial contínuo e retomado reconciliaram as 11 projeções canônicas, inclusive o livro de IA. O orçamento por laboratório contabilizou 1.876 de 2.200 unidades, com 35 recusas por orçamento, duas abstenções e onze resultados simulados. A comparação entre sequencial e concorrente reconciliou as dez projeções determinísticas. No cenário de indisponibilidade de Outlook, Teams e Agenda concluíram o corpus, e Outlook esgotou as retentativas. O retorno obsoleto foi recusado sem avanço da fronteira.

| Execução contínua | Observações | Bytes SQLite | Tempo do supervisor | CPU | Pico residente amostrado | Pico de trabalhadores / créditos |
|---|---:|---:|---:|---:|---:|---:|
| Sequencial | 100 | 3.140.680 | 17.202 ms | 17.875 ms | 346.505.216 bytes | 1 / 7 |
| Concorrente | 100 | 2.872.928 | 16.521 ms | 16.609 ms | 349.859.840 bytes | 2 / 14 |

Uma passagem por modo, após o aquecimento das retomadas. Os pares observados não estimam ganho de concorrência nem dimensionamento. O P99 foi verificado por contraste numérico com população controlada. Queda abrupta do processo, escala representativa e avaliação semântica independente não foram homologadas por este gate.

REAL-02 NO-GO. O aceite visual humano e a qualidade semântica independente obedecem aos seus critérios próprios.
