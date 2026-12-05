# Onda 4A — primeiro lote integrado de engenharia (#9/#18)

## Onda 4A — expansão sintética autorizada (05/12/2026)

Responsável aprovou a recomendação de expansão multicanal após gate Onda 3A. Aceite para avanço do perímetro multifonte Teams, com ressalvas registradas; não equivale a métricas de benefício, homologação de dois canais ou autorização institucional. #9 segue aberta para prova de Teams+Outlook; #18 conduz a fatia de e-mail. REAL-02 NO-GO, #20/#12 independentes. #19 não iniciado.

Primeiro lote executável candidato: contrato Outlook fechado e corpus rotulado, adaptador finito, semântica determinística específica, revisões/entregas/observações/estoque, transação SQLite única, schema 3 opt-in em novo laboratório wave04-* (migrations 001/002 intactas), backup/restauração explícitos, integração sequencial de Teams e Outlook no mesmo processo e banco, HTML local por canal com filtros de Outlook, gráfico de composição e datas DD/MM/AAAA. Outlook desligado por padrão. Gate focal Test-TfiWave04A.ps1 preparado. Nenhum Windows PS5.1 executado pelo ChatGPT; não homologar até gate. Não é toda a Onda 4A: concorrência heterogênea, extração e-mail real/texto citado, cobertura representativa, aliases, prazos, respostas, personalização, refresh com preservação, UX completa, segurança browser e viabilidade real pendentes. Sem COM/Graph/rede/IA/som/agenda efetiva. Nenhum acesso real.


## Decisões de arquitetura e perímetro

Auditoria em `1593c1898703a3616a656cc82b43ace954b69b44`: registry v1 e validadores de Configuration, Collection, Normalization, Integrity, MessageAnalysis, Classification, Attention, Metrics e Consolidation contêm restrições Teams; migration 001 tem CHECK channel='Teams'. Não trocar literais silenciosamente, nem classificar e-mails como chats. Primeiro contraste utiliza contrato de domínio independente [Outlook v1](../../contracts/outlook/v1/README.md), projeção SQL por partição e writer SQLite existente, sem reescrever os motores Teams. O contrato de composição TFI.Multichannel/1.0 é opt-in, ponto de entrada Start-TFI.ps1 -Multichannel. Um Teams + um Outlook, sequenciais; modo multifonte anterior não foi substituído. A futura generalização das portas e aquisição concorrente heterogênea depende de evidência, não é implementada neste lote.

Schema 3 somente em laboratório novo wave04-* explicitamente opt-in, sem promoção dos bancos antigos; recusar schema 2 existente mesmo com -Create. Backup/restore explicitamente opt-in com WindowsNative; sem troca de provider ou migração de dados. Reversão: manter o executável validado anterior e seus bancos schema 2; não abrir schema 3 com runtime antigo; não excluir laboratório. Hashes das migrations 001/002 preservados. Revisões, entregas e observações Outlook em tabelas próprias; identidade de instância protegida também entre domínios. Não persistir texto ou assunto; fingerprints sintéticos não autorizam uso real.

## Gate focal e expectativas fixas

- Corpus: 19 observações, 18 entregas, 13 identidades, 17 revisões, 12 mensagens vigentes; 12 aceitações, 3 correções, 1 duplicata, 1 replay, 1 revisão sem criação conhecida, 1 revisão tardia; 2 revisões com intenção simulada de alerta. Classificação/prioridade/atenção rotuladas; matriz de confusão por observação, incluindo repetições, não amostra independente nem estimativa generalizável. A meta deste corpus controlado é correspondência de todos os rótulos antes de medir; não é precisão/recall de produção.
- Fronteira Outlook: indisponibilidade sintética sem avanço, falhas antes/depois do commit, retomada. Equivalência Teams com prefixo de 8 observações conhecido no gate anterior; não reexecutar as suítes dos motores.
- Schema: default 2, recusa de migração implícita, 3 opt-in, integridade/backup/restauração dos dois canais. Configuração inválida/duplicada, alteração de corte recusada.
- HTML: segregação Teams/Outlook, CSP, ausência de texto original, filtros Outlook por período, pasta, direção, categoria, prioridade e base; inspeção browser ainda necessária. F5 manual; publicação periódica oportunista e final. Sem soma semântica entre canais.
- Falha parcial: Teams indisponível no catálogo SIM-022; Outlook conclui. Contraste inverso em supervisor ainda pendente; a porta Outlook direta testa indisponibilidade e recuperação. Sem benchmark heterogêneo nem teste de volume representativo.
- Executar apenas Test-TfiWave04A.ps1 com SHA/árvore fixos e workspace limpo, Windows Desktop PS5.1 x64 não elevado. Resultados e HTML apenas sintéticos. Nenhum teste executado nativamente pelo ChatGPT.

## Pendências para lote seguinte

Generalização de portas, concorrência heterogênea e isolamento bidirecional; origem explícita em todos os relatórios; semântica ampliada e corpus independente com métricas de qualidade, citações, respostas, destinatários/aliases, remetentes e prazos; regras de personalização por canal; notificações relacionadas a agenda sem equiparar identidade de mensagem e reunião; refresh preservando filtros, UX global e validação browser; prova de pressão de recursos e benchmark representativo. Fonte real e OUT-01/06/07 possuem gates próprios. Não inferir uso de Outlook, conteúdo real ou autoridade institucional. Não encerrar #9/#18 com esta implementação candidata.

## Revisão estática antes de publicar

Conferência de árvore: 17 arquivos no delta, 249 blobs preservados e nenhum removido; 8 arquivos PS1 no delta com BOM UTF-8. Validação independente em JavaScript das cardinalidades fixadas do corpus: 19/18/13/17/12 e disposições previstas. Script do filtro HTML compilado em V8 e 10/10 contrastes de DOM simulado aprovados (base, direção, pasta, categoria, prioridade, início, período invertido, data inválida e reset). Não é execução do classificador PowerShell, SQLite nativo, CSP ou navegador real. Gate Windows permanece pendente.
