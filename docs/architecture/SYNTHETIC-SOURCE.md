# TFI.Source.Synthetic — 0.1.0

Adaptador de entrada exclusivamente sintético, sem acesso a clientes Microsoft, rede, credenciais, IA ou persistência. Um export: `Get-TfiSyntheticBatch [-Configuration <PSCustomObject>] [-Cursor <string>] [-BatchSize <int>]`. O módulo importa TFI.Contracts por caminho explícito durante a chamada; a importação do adaptador não coleta nem lê o catálogo. A dependência deve estar presente no layout versionado. Catálogo: synthetic-data/scenarios/catalog.v1.json; exemplo: config/synthetic.example.json (leitura UTF-8 estrita). Configuração operacional interna fechada, não altera ApplicationConfiguration v1.

## Sequência e limites
25 IDs SIM-001–025, com templates separados da geração; SIM-016/017 têm duas revisões do mesmo evento, SIM-018 repete a entrega integral, SIM-019 inverte horário original, SIM-022 emite indisponibilidade sem evento, SIM-023 emite interrupção e recuperação, SIM-024 gera rajada com horário comum. Não classifica mensagens. ScenarioIds permite selecionar/repetir cenários e definir distribuição/ordem; Cycles 1–100, BurstCount 1–100, IntervalSeconds 1–3600, Seed 0–2147483647, StartUtc UTC integral anos 2000–2090, no máximo 100 seleções e 10.000 passos incluindo interrupções, lote 1–100. A semente distingue identidades de execuções, não simula aleatoriedade. SHA-256 do catálogo textual e parâmetros fixos define identidade da sequência; a execução repetida gera os mesmos eventos e cursores. Horários independentes do relógio real, observação por posição lógica (rajada simultânea, duplicata idêntica). Não há garantia de tempo real; frequência é virtual.

## Interface operacional interna
Retorna State (Available, Unavailable, Completed, Error), Capabilities (SourceCapabilities ou null em erro), Events (array de SourceEvent), NextCursor (string ou null em erro), IsComplete (bool) e Error (ContractError ou null). Inicial: cursor vazio; próximo cursor fingerprint:offset; validar configuração e fingerprint. Cursor é posição lógica não autenticada, uso exclusivo no cenário sintético; não serve como mecanismo de segurança ou persistência. Indisponibilidade é consumida em chamada própria sem eventos; próxima chamada retoma pelo cursor, inclusive após reiniciar o módulo. Fim: cursor estável, lote vazio em novas chamadas. Uma interrupção final pode ter IsComplete=true e State=Unavailable. Erros sanitizados não incluem entradas nem caminhos locais. Contratos canônicos permanecem fechados. Não inserir expectativas de classificação no evento. Cobertura Known refere-se à sequência sintética, nunca ao Teams real.

## Execução
No workspace sincronizado:
```powershell
Import-Module ./src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1
$b = Get-TfiSyntheticBatch -BatchSize 5
$b = Get-TfiSyntheticBatch -Cursor $b.NextCursor -BatchSize 5
& ./tests/synthetic/Test-TfiSynthetic.ps1
```
Limitação: sequência reconstruída em memória em cada chamada, sem promessa de desempenho operacional; medir em atividade futura. Sem integração ENG-01 completa, deduplicação ou classificação. Validação local em Windows PowerShell 5.1.26100.9818 aprovada: 50/50 casos, incluindo 25/25 cenários; evidência no PROJECT-STATUS.md. Homologada para avanço por autorização humana; PowerShell 7 complementar pendente.
