# SEM-03H1 — parecer do gate integrado

04/12/2026. Evidência de execução humana recebida no chat, não reexecutada pelo ChatGPT. Referência executável aprovada tecnicamente no perímetro sintético: `55c6ca04ed69d4c9738f349f293eed57b4f32f2d`, árvore `08e560909b65b120c27552300d44397399831519`. Fast-forward local a partir de 2d24015 confirmado no relato. Comando: powershell.exe -NoLogo -NoProfile -File tests/engineering/Test-TfiSem03H1.ps1 -ExpectedCommit <SHA acima> -ExpectedTree <árvore acima>. Windows 10.0.26300.0; PowerShell Desktop 5.1.26100.9818; x64. IDENTIDADE_OK arquivos=76; parser focal=14. SEM03H1_OK corpus=44; integracao=7; checks=95; duracao_ms=87584; workspace=preservado. SEM03H1_JS_OK casos=11. Exit 0; git status --short sem saída.

## Evidência recontada

44 registros SEM03H1_CASE, IDs únicos, todos método 1.1; 95 linhas APROVADO. Distribuições observadas coincidem com as expectativas fixadas do corpus. As 44 verificações de caso integram as 95, não são cumulativas; as sete observações da integração constituem população do laboratório, não sete verificações extras.

| Categoria | Quantidade |
|---|---:|
| ExclusiveThanks | 5 |
| ExclusiveFarewell | 3 |
| SimpleAcknowledgment | 5 |
| ExclusiveGreeting | 1 |
| OperationalDemand | 7 |
| Inconclusive | 23 |
| Total | 44 |

Prioridades: P4=14, P1=1, P2=6, PX=23. Atenção: Suppress=13 (12 ExclusiveProtocol, 1 SentCommunication), Alert=6 (1 DemandUrgent, 5 DemandRecommended), Defer=1 (FocusActive), Inconclusive=24 (23 ClassificationUncertain, 1 DirectionUnknown). A direção desconhecida não foi suprimida. Nenhuma divergência em relação às expectativas do gate; não confundir acerto contratual com precisão semântica populacional. H1-038 ("Obrigado, pode revisar se quiser.") continua P2/Alert por limitação explicitamente preservada do SEM02; não afirmar ausência de falso positivo semântico real.

## Integração e compatibilidade

12 controles de perfis legados e seis regressões focais SEM03G aprovadas; quatro contrastes de personalização, recusa de regra sem prova e de versões incompatíveis, catálogo 76 preservado. Consolidação convencional mista, linhagem, replay e reidratação fria aprovados. Integração de sete observações demonstrou prefixo legado, três protocolos, edição e exclusão, retomada, rollback prospectivo, fila zero e integridade SQLite, histórico e estoque, versões distintas, modelo HTML sem texto original. JS 11/11 em execução Node para lógica de composição/filtros. Não há nova evidência de inspeção visual humana ou interação em navegador real, nem prova de leitura de estado JSON 1.1 por runtime anterior. Preservar aceite UX anterior sem estendê-lo automaticamente ao visual novo.

## Custo focal

44 amostras do pipeline de casos: P95 1060,2118 ms; máximo 1257,0373 ms. Pares individuais H1/SEM03 (ms): H1-001 1257,0373/1132,2165; H1-005 693,794/982,1265; H1-007 679,2583/1035,28; H1-012 694,4794/998,1861. Confirmação DB: legado 47,4109 ms (1 observação); H1 31,7887 ms (3); correções 22,4491 ms (2); rollback 20,9581 ms (1). Lotes distintos, pares não repetidos/alternados, sem inferência causal de ganho ou regressão estatística; custo observado restrito ao laboratório e não à latência de ponta a ponta de fonte real. Nenhuma meta nova inventada.

## Parecer e residual

H1A–D tecnicamente concluídos, perfil 1.1 disponível por escolha explícita; recomendação de aceite do lote pelo responsável. Não reexecutar gate aprovado por mera atualização documental. #2 permanece aberta: H2 ainda não autorizado e aceite final pendente. Recomenda-se próximo lote focal H2 de diagnóstico e contrastes para S3-008/009 (demanda implícita) e H1-038 (opcionalidade), antes de decidir se Informational/Mixed/NonWork ou demais categorias têm evidência suficiente para implementação. Não reduzir Inconclusive por meta arbitrária; preservar demanda comprovada, vetos, alertas, IA opcional e histórico. Autorizar H2 separadamente, sem promover default ou abrir frente paralela. Rollback prospectivo pelo perfil anterior no runtime H1. Sem alteração de código nesta documentação, sem acesso real, sem Codex, sem ZIP. REAL-02 NO-GO.
