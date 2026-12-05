# SEM-03H2 — escopo residual para lote integrado

Referência validada: b8ce415c71dc46570e82862e0f255a4835d52638. H2A/B passou no gate; não repetir 96 verificações integralmente. H2B residual e H2C–G permanecem no mandato H2 já aprovado, sem autorização para novas frentes. Este desenho não é implementação nem promoção de perfil.

## 1. Prioridade de valor: recuperar demanda independente sem reintroduzir falso alerta

H2-033 deverá passar de Inconclusive para OperationalDemand/P2/Alert quando duas orações declaradamente independentes permitirem prova. A guarda de opcionalidade não deve liberar todos os termos da mensagem: segmentar conservadoramente fronteiras inequívocas, delimitar o escopo do marcador opcional, exigir termo ativo e prova positiva da demanda fora desse escopo. Não liberar por simples presença de ponto, vírgula, ponto e vírgula, conjunção ou segundo termo. Tratar citação, negação, condição que abrange outra oração, abreviação, ausência de objeto, sinal de urgência de oração opcional, metadado desconhecido e segmentação incerta. Sem prova, manter Unknown e não suprimir. Não mudar a gramática implícita 1.2 sem contraste correspondente.

| Contraste | Resultado a provar no próximo método |
|---|---|
| Pode revisar se quiser. Favor verificar o saldo. | Demanda independente P2; recuperar H2-033 |
| Favor verificar o saldo. Pode revisar se quiser. | Mesma decisão, ordem invertida |
| Pode revisar se quiser. Pode conferir se desejar. | Não afirmar demanda obrigatória |
| Se quiser, pode revisar e favor verificar o saldo. | Escopo ambíguo: abstém |
| Pode revisar se quiser. “Favor verificar o saldo.” | Citação não prova demanda independente |
| Pode revisar se quiser. Não precisa verificar o saldo. | Não afirmar demanda |
| Obrigado, pode revisar se quiser. | Preservar H2-022: Inconclusive, não Suppress |
| Pode revisar a minuta? | Preservar alerta H2-026 |
| A autorização do pagamento depende da sua análise. | Preservar prova H2-002 |

Incluir contrastes de foco ativo, direção, menção, remoção/desativação de termo pessoal, Unicode/pontuação e urgência restrita à oração opcional. Fixar corpus novo antes da implementação, sem alterar as expectativas históricas H2-033 no perfil 1.2.

## 2. Categorias primárias — somente prova afirmativa

| Categoria | Prova candidata e limite |
|---|---|
| Informational | Enunciado informativo reconhecível integralmente, por padrão configurado e gramática restrita. Pode comunicar estado sem provar ausência de ação contextual. Não confundir frase declarativa com inexistência de demanda implícita. |
| Mixed | Duas famílias semanticamente provadas e separáveis, sem resíduo não explicado; por exemplo, protocolo + informação comprovada. Não usar dois hits lexicais isolados; demanda operacional comprovada mantém precedência. |
| Social | Expressão social explícita de mensagem integral (por exemplo felicitação de aniversário). Social não significa improdutivo ou alheio ao trabalho. |
| NonWork | Exige evidência afirmativa de escopo declarado/configurado pelo usuário, não inferência por tópico como futebol ou família; sem base suficiente, manter Inconclusive. Não usar categoria para ranking de pessoas ou produtividade. |

A classificação da forma comunicativa é distinta de ação/atenção/responsabilidade. Para as classes novas, propor ação Unknown, prioridade PX e atenção Inconclusive em recebidas sem prova de ação; não introduzir supressão automática. A direção Sent mantém política já validada. Não afirmar DemandSignal No por ausência de termos; se o resultado de categoria tiver prova positiva e demanda Unknown, revisar deliberadamente o bloqueio de regras triestado, sem perder precedência de demanda Yes nem permitir sobreposição por configuração pessoal. Novos sinais e provas precisam de vocabulário fechado, regras obrigatórias e versões reconhecidas. Se uma categoria não for sustentada pelo corpus, deixá-la não emitida com limitação registrada, não criar regra artificial para reduzir Inconclusive.

## 3. Impactos verificados no runtime 1.2

- Configuration: categorias de termos/sinais/resultados são allowlists, precedência por ID e chave normalizada. Novos termos e regras exigem extensão apenas no perfil novo, validação de prova obrigatória e rejeição em perfis anteriores.
- MessageAnalysis: guarda opcional global antecede DemandDetected; cobertura integral H1 já fornece referência de prova por família. Segmentar com limites de execução e sem persistir texto; novas provas exigem vetos e escopo explícitos.
- Classification: primeiro resultado Unknown pode bloquear regras inferiores; ramo não protocolar atualmente assume demanda. Separar classificação informativa/social/mista de demanda e formalizar precedência; não usar prioridade ou ação de demanda em classe nova.
- Attention e Metrics: allowlists e invariantes de método, prioridade, prova e supressão precisam de revisão focal. Preservar direção, foco, P1/P2, responsabilidade Unknown e sinais triestado.
- Consolidation: a população classificada soma três categorias históricas mais as três protocolais por dimensão; atualmente todas as extras exigem P4 e prova de protocolo. Separar os invariantes de categorias novas, reconciliar total e versões por configuração; não exigir sinal de protocolo para Informational/Mixed/Social/NonWork.
- SQLite, Insights e HTML: Category é dimensão existente; catálogo 76 e migrations aplicadas devem permanecer intactos se suficientes. Propagar método próprio e rótulos pt-BR, compor histórico/estoque por categoria, denominadores e configuração, preservar versão anterior e dados históricos. Testar renderização e interação focal no navegador real para o delta visual, além de lógica JS.
- Próxima versão proposta 1.3 opt-in, somente se implementada como lote integrado; não reutilizar 1.2 para semântica alterada. Preservar snapshots, envelopes e leitura dos estados 1.0–1.2; novo estado apenas quando necessário, rollback prospectivo sem reclassificação.

## 4. Gate e encerramento

Um único gate humano para o delta residual: casos novos, contrastes positivos e negativos afetados, regressões focais sobre os resultados humanos arquivados, personalização, rejeição de prova/versão inválida, consolidação convencional e persistente, edição/exclusão/replay/retomada/rollback, reconciliação SQL/HTML e interação de novos filtros/categorias, custo focal. Não repetir testes homologados sem impacto. Não exigir novo teste nativo por este registro exclusivamente documental. Após o gate, revisar os critérios originais da #2 e distinguir escopo sintético concluído de capacidades futuras (interface de edição da Fase 5, IA e outros canais). Não encerrar a issue antes do aceite e de registro explícito do tratamento de cada residual. Nenhum novo acesso real ou outra frente autorizados; REAL-02 NO-GO.
