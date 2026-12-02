# Matriz de riscos

Avaliação qualitativa preliminar: probabilidade (B baixa, M média, A alta, I indeterminada), impacto (M médio, A alto, C crítico). Criticidade eliminatória para segurança/autorização. Estimativas não são medições; evidências pendentes salvo indicação.

| ID | Risco | Prob./impacto | Mitigação e evidência necessária |
|---|---|---|---|
| R-01 | Alteração de origem ou expurgo externo | I/C | Fail closed, limites de caminho e teste de efeitos colaterais |
| R-02 | Fonte local insuficiente ou instável após atualização | I/C | Simulador; matriz de cobertura e avaliação autorizada independente |
| R-03 | Tratamento ou envio externo não autorizado | I/C | Política eliminatória, IA desligada, autorização |
| R-04 | Vazamento no Git (inclusive histórico público) | M/C | Somente sintético, revisão de diff/segredos, privacidade recomendada |
| R-05 | Mistura de canais, modos, versões e cobertura | M/A | Chaves de partição e testes de reconciliação |
| R-06 | Duplicidade, lacunas, perda após reinício | M/A | Idempotência, cursores quando suportados e recuperação |
| R-07 | Classificação incorreta/alertas excessivos | M/A | Referência independente, feedback, episódios e abstenção |
| R-08 | Confiança IA confundida com acurácia | M/A | Avaliação por tarefa/versão e denominadores |
| R-09 | IA indisponível, quota ou custo | A/M | Núcleo determinístico, limites e circuit breaker |
| R-10 | Volumetria interpretada como produtividade | M/A | Limitações explícitas; sem ranking |
| R-11 | Acesso gerencial indevido/reidentificação | I/C | Futuro RBAC, agregados, supressão de grupos pequenos |
| R-12 | Retenção excessiva ou inconsistência após expurgo | M/A | Política por categoria e reconciliação de dados próprios |
| R-13 | Uso excessivo de CPU/RAM/disco | M/A | Orçamento e testes por carga/perfil |
| R-14 | Incompatibilidade PS5.1 / mojibake | M/A | BOM por extensão, round-trip ordinal e CI Windows futuro |
| R-15 | Complexidade prematura, dependência circular | M/A | Fatia vertical, isolamento e layout evolutivo |
| R-16 | Configuração inválida sobrescreve política | M/A | Validação e snapshot, precedência eliminatória |
| R-17 | Outlook clássico/novo incompatíveis | I/A | Fora da PoC; investigação futura separada |
| R-18 | Divergência local/remoto | M/A | Sincronização não destrutiva, fast-forward, inspeção de alterações |
| R-19 | Ausência de diagnóstico original/ADRs históricas | A/M | Recuperar originais, não inventar evidências |
| R-20 | Cobertura desktop confundida com atividade integral | M/A | Exibir origem, capacidade e cobertura desconhecida |

Riscos críticos não diminuem pela mera presença de diretórios ou permissões técnicas. Reavaliar após evidências; nenhuma coleta real ou compartilhamento autorizado por esta matriz.
