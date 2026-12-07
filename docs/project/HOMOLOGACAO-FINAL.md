# TFI — matriz de liberação para homologação

Referência técnica: ALT-04 aprovada e publicada; ALT-05 candidato de integração. A aprovação de laboratório não é autorização de produção.

| Frente | Evidência requerida | Situação antes do gate ALT-05 |
|---|---|---|
| Configuração/UX multiprovedor | Gate ALT-04 preservado | Aprovada no perímetro técnico |
| Preferência Outlook | Ambos detectados, Auto=New; seleção explícita | Aprovada |
| Motores de análise e projeções | Gates anteriores preservados | Aprovados em seus perímetros sintéticos |
| Aquisição incremental via feed fictício | Gate ALT-05, fronteiras transacionais, recuperação, paridade nativa | Candidato |
| Agenda lógica/física | Paridade de registros e ocupação no corpus, sem contagem dupla | Gate ALT-05 pendente |
| Relatório | HTML ALT-05, CSP, indicadores e aceite visual | Candidato; aceite humano pendente |
| Escala integrada | Medidas comparáveis, sem aumentar limites não provados | 250/1000 integrados residuais de 7E |
| Novo Outlook / Teams / agendas | Interface documentada, autorização, chegada/alteração/exclusão, fronteira e recuperação reais | Não comprovadas |
| Outlook clássico | Gate OOM em perfil exclusivo fictício, depois autorização aplicável | Não executado |
| Microsoft Graph | Disposição institucional REAL-02 | NO-GO |
| Qualidade humana | Revisão cega e aceite visual residual | Pendente |

## Gate de liberação técnica sintética

Executar apenas Test-TfiWaveAlt05.ps1 com SHA/árvore do candidato em worktree isolada, Windows PowerShell Desktop 5.1 x64, usuário não elevado, SQLite WindowsNative. Esperar TFI_ALT05_GATE_OK e exit 0; não repetir ALT-04/ALT-001/7E. A evidência de referência é a execução nativa reportada, não a revisão estática. Após sucesso, publicação fast-forward com fechamento documental e sem modificar blobs executáveis testados. O candidato não habilita fontes reais.

## Gate de homologação real

Antes de liberar coleta contínua, estabelecer interface por versão/superfície, cobertura declarada (inclusive ausência, cancelamento e exclusão observável), identidade e checkpoint, autorização e política de dados, falhas/retomada, deduplicação de agenda compartilhada e piloto em escopo permitido. Inventário, exportação manual, fixture ou aprovação do laboratório não atendem a este gate. Não usar cache protegido, tokens da sessão ou contornar autorização. Sem migração de banco existente ou fallback por negativa. O aceite humano de interface e semântica permanece separado. Não afirmar homologação final real sem essas evidências.
