# SEM-03H2A/B — parecer técnico do gate focal

Evidência humana recebida no chat, analisada e recontada, não reexecutada pelo ChatGPT. Referência executável aprovada tecnicamente: `b8ce415c71dc46570e82862e0f255a4835d52638`, árvore `6bb671185ddef4ff37872f1f4e2d8ffec50f0e19`. Fast-forward local a partir de 55c6ca0, Windows 10.0.26300.0, PowerShell Desktop 5.1.26100.9818 x64. Comando: powershell.exe -NoLogo -NoProfile -File tests/engineering/Test-TfiSem03H2.ps1 -ExpectedCommit <SHA acima> -ExpectedTree <árvore acima>. IDENTIDADE_OK arquivos=77; parser focal=14. SEM03H2_OK corpus=38; integracao=6; checks=96; duracao_ms=99339; workspace=preservado. SEM03H2_JS_OK casos=11. Exit 0; git status --short sem saída.

## Evidência

Recontados 38 registros de caso com IDs únicos, método 1.2 e 96 linhas APROVADO. Distribuição coincidente com a fixture imutável demand-h2.v1.json. Os 38 casos já integram as 96 verificações; as seis observações integradas são população do laboratório, não seis checks adicionais.

| Categoria | Quantidade |
|---|---:|
| OperationalDemand | 11 |
| ExclusiveGreeting | 1 |
| ExclusiveThanks | 1 |
| Inconclusive | 25 |
| Total | 38 |

Atenção: Alert 9, Defer 1, Suppress 3 (dois protocolos e uma comunicação enviada), Inconclusive 25. Prioridade: P2 10, P3 1, P4 2, PX 25. DemandSignal Yes 11, No 2, Unknown 25.

Oito provas implícitas aprovadas, incluindo S3-008/009 (H2-001/002), seis recebidas com alerta, uma recebida com foco ativo (Defer), uma enviada (Suppress). H1-038 (H2-022) deixa de emitir alerta por mera solicitação opcional; cinco outros contrastes de opcionalidade/abstenção também aprovados. H2-033 ainda permanece Inconclusive de forma intencional: “Pode revisar se quiser. Favor verificar o saldo.” Essa limitação conhecida perde a demanda independente; não considerar H2B integralmente resolvido. Nenhuma divergência do contrato 1.2; não inferir precisão/recall em corpus real ou ausência de falsos negativos semânticos.

Cinco controles H1, um envelope legado, nove regressões focais H1, três contrastes de precedência pessoal, recusa de versões incorretas, catálogo 76, estados 1.0/1.1/1.2, replay e reidratação aprovados. Seis observações integradas: prefixo H1, demanda e opcionalidade H2, edição entre versões, exclusão, retomada, rollback prospectivo, fila zero e integridade SQLite, linhagem durável, Insights e modelo HTML. JS 11/11 no Node; sem nova inspeção visual humana em navegador.

## Desempenho e limites

38 amostras: P95 1154,8525 ms, máximo 1560,0471 ms. Duração integral 99,339 s. H1 tinha P95 1060,2118 ms e máximo 1257,0373 ms em 44 amostras de composição diferente; aumentos aritméticos de aproximadamente 8,9% e 24,1%, respectivamente, não demonstram regressão causal. Não iniciar otimização nem repetir H1/H2 integralmente sem evidência de impacto ou orçamento de latência comprometido. Sem extrapolação para carga real.

## Parecer

Gate H2A/B aprovado tecnicamente. Último executável validado passa a ser b8ce415c71dc46570e82862e0f255a4835d52638; perfil 1.2 disponível para escolha explícita, sem promoção automática. Aceite do responsável pelo recorte permanece distinto da validação técnica. H2 autorizado anteriormente; #2 continua aberta pelo refinamento de opcionalidade e H2C–G. Próximo lote único recomendado: concluir escopo de oração e introduzir somente categorias adicionais cuja prova e política forem sustentáveis, com um gate seletivo integrado. Não repetir evidências preservadas. Rollback prospectivo por perfil reconhecido, sem apagar histórico ou usar runtime anterior para estado novo. Nenhuma mudança executável neste registro, sem Codex, IA, ZIP ou coleta real. REAL-02 NO-GO.
