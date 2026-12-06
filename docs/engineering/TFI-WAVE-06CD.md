# Onda 6C / 6D — cadência de comunicação e evidência de notificações (06/12/2026)

Base de implementação: `1eb084101a9fea79eed234fde7c5180cffa5390f`. Mandato vigente: avanço de baixo risco pelo ChatGPT/GitHub, escritor único, sem máquina local ou Codex. Candidato incremental; não homologado.

## 6C — cadência observada dos grupos

A visão Grupos e canais, no relatório multicanal, ganha dias civis distintos com classificações, pico diário e dias com demandas observadas, por grupo no recorte de configuração, categoria, prioridade e período já existente. O cálculo utiliza as linhas agregadas de detalhe e a mesma função de medição/versionamento da interface. A soma dos dias deve reconciliar com o indicador agregado; incompatibilidade, ausência de evidência ou divergência não é convertida em zero. Preferências humanas são apresentadas sem alteração. Frequência, volume e demanda não determinam obrigatoriedade ou recomendação de acompanhamento. Dias sem linhas não provam ausência de comunicação. Não há alteração de motor, configuração, aquisição, persistência ou método classificatório.

COM-E06/E07/E10: incremento de apresentação e cálculo observado. Agrupamento por assunto (COM-E04), taxonomia semântica avançada, relação contextual e avaliação independente permanecem residuais: a base não contém texto/assunto bruto nem identidade temática persistida; não reconstruir identidades por similaridade.

## 6D — comunicação de agenda: projeção de evidência verificável

TFI.Calendar.NoticeEvidence/1.0 é uma projeção aditiva, de leitura na mesma transação dos indicadores de agenda. Uma notificação confirmada contribui uma vez; replays e duplicatas não contam novamente. Candidatos são uma unidade diferente. Estados: sem candidato, chave estável registrada na captura, contextual, múltiplos, contraditório e desconhecido. Para candidato estável único, consulta o estado mais recente do alvo pela identidade composta calendário/ocorrência: observado, cancelado, excluído, conflito de representação ou desconhecido. Não reclassificar evidência histórica pelo estado atual. Não promover candidatos contextuais nem ligar mensagens persistidas pelo texto, horário ou semelhança.

A nova tabela da agenda mostra natureza, superfície de comunicação, direção, papel, atenção, evidência, estado do alvo, quantidade de notificações e candidatos. Não está subordinada à janela de ocupação: usa a fronteira de captura das fontes habilitadas. Nenhuma soma com mensagens Outlook/Teams, nenhuma alteração de ocupação ou eventos, nenhuma inferência de presença, aceite ou produtividade. O estado Unavailable é explícito se a projeção falhar, sem substituir indicadores de agenda anteriores por zeros. Sem IDs internos no contrato de projeção/HTML. Nenhuma migração.

A ligação entre notificação e uma revisão efetivamente persistida de mensagem Outlook/Teams continua residual: os contratos atuais não têm chave comum verificada. Esta entrega não demonstra a correlação transversal completa da 6D.

## Evidências e gate acumulado

- SQLite 3.46.1 Linux: 15/15 contrastes isolados no SQL de notificações, esquema mínimo sintético, com isolamento por fonte/calendário, repetição, ausência, multiplicidade, contradição e estados atuais do alvo. Hash Git do SQL e teste conferidos contra os bytes executados.
- V8: 11/11 contrastes da cadência, extraindo a função nova e a medição/versionamento existentes; agrupamento diário, incompatibilidade, desconhecidos, reconciliação e base estoque/histórico. Análise sintática V8 dos ativos alterados.
- Evidências anteriores de engenharia 6C preservadas conforme identidade dos arquivos não alterados. Nenhum novo teste WindowsNative/PowerShell Desktop/Chrome real executado.
- Gate único acumulado: `tests/engineering/Test-TfiWave06C.ps1` no candidato atual, abrangendo o delta desde c8a1d9440d2760c2abcee06436d15fd01f27f754 (inclui a 6C não homologada). O gate anterior foi ampliado, não deve ser executado separadamente no SHA antigo. Consulta somente leitura ao laboratório sintético aprovado, gera novo HTML e preserva os anteriores. Chrome valida reconciliação da nova tabela (9 notificações, 9 candidatos esperados) além da interação 6C. Não repetir gates 6B/5 inalterados.
- #9, #18 e #19 permanecem abertas. #1 sem alteração. REAL-02 NO-GO. Nenhuma fonte real ou provedor externo.
