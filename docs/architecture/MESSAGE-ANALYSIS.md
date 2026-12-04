# ENG-05 · MessageAnalysis mínimo 0.1.0

## SEM-03G — imperativos delimitados (candidato, 04/12/2026)

Apenas LayerVersions.ProductDefault=sem03-product-1.0 habilita oito novos globs com prefixo imperativo e artigo. Guarda SEM02 mantida para os dois perfis opt-in; IDs sem03-imp-* exigem objeto textual após o núcleo e ausência de marcadores explícitos de opcionalidade. Limites de tamanho/tempo e tri-state existentes; não há parser gramatical, resolução contextual completa ou inferência de responsabilidade. Sem mudança em snapshots legados, enum, saída ou contrato. [Gate focal](../engineering/TFI-SEM-03.md).

TFI-F1B-005 / M1 / ADR-085. Candidato de engenharia sintético validado localmente em Windows PowerShell 5.1, 62/62 casos específicos e 385/385 no gate M1. Homologado para avanço pelo responsável em 02/12/2026.

## Porta e fronteira

`Get-TfiMessageAnalysis -CanonicalEvent <objeto> -IntegrityRecord <linha ENG-03> -SnapshotJson <string ENG-04>`. Os contratos CanonicalEvent e IntegrityDecision v1 e o envelope interno ENG-03 (DeliveryId/Decision/Previous) são validados. Correlaciona entrega, identidade, revisão, versões, partição e horário de processamento; valida snapshot, hash de versão, vigência, política e capacidade declarada. Snapshot e decisão são entradas da composição confiável, não certificados de autenticidade; hash não autentica fonte. Criação Accepted/NewEvent e edição Correction aplicada produzem análise; exclusão Correction retorna Deleted sem análise, demais decisões retornam Duplicate, Rejected ou Inconclusive sem análise. Falha estrutural retorna State=Error, Analysis=null e ContractError sanitizado. Sucesso retorna State=Available, Analysis=MessageAnalysis v1 e Error=null. Sem texto, trecho, termo, alias, hash de texto ou snapshot no derivado; apenas IDs canônicos sintéticos e códigos fechados. Importação sem coleta, persistência, rede, IA ou alerta. ENG-05 não invoca os motores de domínio para decidir elegibilidade ou obter fonte, e usa o validador de contratos explicitamente na chamada.

## Método LexicalMethodV1

Consome Terms[].Definition ativos do snapshot já resolvido, com precedência, remoção e desativação do ENG-04. Valida formato e teto. NFC, caixa e acentos quando configurados; pontuação ignorada vira separador (preserva @ e _); espaços são compactados. Exact cobre mensagem integral; Phrase usa fronteiras Unicode de letras, marcas, números e underscore; Glob ancorado apenas com * nas extremidades, literal escapado, sem regex do usuário. Espaço adjacente ao curinga delimita o restante. Aliases não aceitam glob nem remoção de pontuação; referências textuais próximas a endereços eletrônicos são suprimidas. Nome não prova identidade; metadado formal não informa seu alvo.

Saudação exclusiva exige caminho integral de segmentos literais não sobrepostos de saudação e complemento neutro sob uma mesma combinação de opções de normalização (espaços entre segmentos permitidos), sem conteúdo residual ou evidência coexistente de demanda, urgência, interesse, referência, despedida, agradecimento, confirmação ou técnica. Curinga não cobre conteúdo livre. FormalMention=No e ausência de referências sob os dois grupos de aliases configurados são necessários para Yes. Opções de normalização incompatíveis podem impedir prova de exclusividade mesmo com conteúdo neutro; esta é uma decisão conservadora, não inferência semântica. Yes/No indicam resultado segundo o método lexical; Unknown é explícito quando evidência necessária falta. DemandSignal=Yes com termo de demanda sem marcador comum de negação; negação contextual simples produz Unknown; ausência de termo não comprova ausência semântica (Unknown), salvo saudação exclusiva provada (No no perímetro lexical). TextReference=Yes se alias configurado encontrado; No se ambos os grupos estão disponíveis e não há correspondência; Unknown se grupo necessário ausente ou corpo indisponível. FormalMention reproduz o metadado original, inclusive Unsupported.

| Evidências v1 | Interpretação |
|---|---|
| LexicalMethodV1 | Identificação do método desta versão |
| GreetingDetected, NeutralRemainder, NeutralComplementDetected | Saudação, prova do restante, presença de complemento |
| PersonalAlias, CollectiveReference | Referências textuais; não significam PersonalMention/CollectiveMention formal |
| DemandTermMatched, DemandDetected | Termo lexical encontrado, sinal positivo sem negação detectada |
| RelevantSubject, UrgencyDetected, TechnicalDetected | Sinais configurados, não prioridades ou responsabilidade |
| FarewellDetected, ThanksDetected, AcknowledgmentDetected | Sinais coexistentes |

Limitações estáveis: LexicalNotSemantic, FormalTargetNotObservable, TextUnknown, TextUnsupported, TextUnavailable, AliasNotIdentity, ReferenceAmbiguous, ReferenceTermsAbsent, DemandContextAmbiguous, DemandAbsenceNotProven, GreetingTermsAbsent, NeutralRemainderNotProven, AddressingUnknown. ENG-06 deve consumir esses códigos com estados triestado; não converter ausência de código em falso indiscriminadamente nem atribuir alvo formal a alias. Não há diferenciação autônoma de pedido vs demanda, resolução de homônimos, semântica ampla de negação, análise sintática natural, confiança empírica ou reconhecimento de destinatário formal. A comparação de palavras suplementares Unicode, colisões lexicais complexas e endereços não convencionais necessita refinamento; não tratar como cobertura semântica.

## Limites e validação

Texto até 16.384 caracteres de unidade UTF-16, snapshot até 1.048.576, termos até 256 de 128 caracteres, regex de literais com timeout de 100 ms, trabalho de cobertura até 65.536 segmentos e orçamento cooperativo de 5 s para matching (não preempção rígida; medir em Windows). Unicode inválido rejeitado; limite/erro não retorna análise parcial. Limites não garantem latência do lote ou desempenho em dados reais. Sem conteúdo original persistido.

Suíte focalizada com 62 casos previstos e composição com os motores homologados e simulador. Cenário padrão: 37 entregas, 35 análises, uma duplicata, uma exclusão e duas interrupções. Gate M1 exige também 323 casos originais no SHA candidato, total esperado 385. Execução local em 02/12/2026 aprovada: 62/62 e 385/385 no SHA `4069378313a2b3328d8e3e7789d11dd833380c0d`, PS5.1 Desktop, conforme saída fornecida pelo responsável. Não executada independentemente pelo ChatGPT. Sem medição explícita de timeout, teste exaustivo de 256 termos ou avaliação de qualidade semântica. Revisão humana: saudação exclusiva, saudação com demanda/urgência, alias abreviado, referência coletiva, indisponibilidade; verificar coexistência, desconhecidos e ausência de conteúdo no derivado. M2–M5 autorizados em 02/12/2026 com gates técnicos individuais.

Rollback por revert controlado da atividade, preservando referência homologada e reexecutando gate aplicável. Não reescrever histórico.

## Variante opt-in M5-SEM-02

Somente snapshots com LayerVersions.ProductDefault=sem02-product-1.0 ativam a guarda de contexto citado/metalinguístico e o perfil candidato associado. Mantém códigos v1 e guarda de negação, não altera comportamento de snapshots anteriores. [Escopo, limites e testes focais](../engineering/M5-SEM-02.md). Validação humana pendente.
