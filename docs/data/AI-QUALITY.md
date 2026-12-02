# IA opcional e qualidade

Estado: especificação, sem provedor ou integração implementados. Core Only, AI Assisted, AI On Demand, AI Unavailable e AI Budget Exhausted são modos candidatos. Núcleo determinístico sempre disponível quando entradas autorizadas existirem; tarefas exclusivamente semânticas podem abster-se. IA externa desabilitada por padrão.

ENG-11 devolve evidência estruturada, não executa comandos nem altera regras. Provedor substituível, timeout, quotas, limites diários/mensais/tokens, contabilização, backoff, circuit breaker, credenciais protegidas e suspensão. Não trocar para opção paga sem autorização. Não enfileirar texto real esperando saldo. Context Intelligence analisa relevância/semântica autorizada; Performance Intelligence recebe apenas indicadores. Respostas inválidas, indisponíveis e divergentes geram estado explícito; não suprimir alerta crítico determinístico automaticamente.

## Avaliação (ENG-12)

Separar disponibilidade, validade estrutural, confiança autodeclarada, escore heurístico e qualidade empírica. Confiança não é probabilidade calibrada. Avaliar por canal, tarefa, classe, provedor/modelo/versão (desconhecida se não verificável), prompt, regras, perfil, amostra e período. Referência humana ou sintética independente; separar ajuste de avaliação e sintético de real autorizado. Comparar regras isoladas versus assistidas. Feedback casual não representa amostra imparcial.

Métricas candidatas:
- Precisão = VP/(VP+FP); revocação = VP/(VP+FN); F1 = 2PR/(P+R); matriz de confusão por classe.
- Taxa de abstenção, respostas inválidas, cobertura de enriquecimento, divergência, correções humanas, latência e custo.
- Avaliação qualitativa de fundamentação e extrapolações para insights, separada de classificação.

Informar população, denominadores, distribuição, limitações e versão. Denominador insuficiente implica indisponível. Sem IA: não avaliada/não aplicável, não zero. Reavaliar após alteração de modelo/prompt. Divergência segue política versionada com abstenção ou revisão humana; não permitir que IA sobreponha segurança. Sem meta empírica definitiva antes de amostras adequadas.

Proteger contra prompt injection, validar formato e conteúdo, minimizar dados, impedir retenção de texto, prompts e respostas brutas. Uso de IA no desenvolvimento não é integração IA no produto.

## Parametrização multiprovedor e idioma — requisito futuro

Avaliar na Fase 4 OpenAI/ChatGPT, Anthropic/Claude, DeepSeek, GitHub Copilot, Microsoft Copilot e alternativas autorizadas; compatibilidade não presumida. Separar provedor, modelo, esforço, perfil de execução, roteamento por tarefa, catálogo de prompts e referência segura à credencial. Prompts padrão en-US; interface, relatórios, documentação e apresentação padrão pt-BR. Humano autorizado pode ajustar idioma de prompt e apresentação independentemente, sem traduzir entradas originais ou enums/chaves canônicas. Validar capacidade e idioma antes de ativar alterações; snapshot por requisição, sem fallback externo não autorizado. Avaliar custo de tokens e qualidade empiricamente por idioma e tarefa; não presumir superioridade universal do inglês. Versionar prompt, idioma e perfil; reavaliar qualidade após alterações. Detalhes e critérios de aceite na [issue #1](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/1). Nenhuma integração implementada nesta fase.

## Roteamento por tarefa e prompts candidatos

[Catálogo ENG-11/12](../architecture/AI-TASKS-AND-PROMPTS.md): seis tarefas semânticas explícitas, prompts en-US candidatos versionados, blocos comuns, entradas/saídas propostas, fallback determinístico, validação independente por atributo/relação. Não ativar prompts nem alterar contratos v1 sem gate autorizado. Confiança nominal não equivale a probabilidade calibrada.
