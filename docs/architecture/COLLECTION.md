# ENG-01 — TFI.Collection 0.1.0 (TFI-F1B-001)

Estado: motor mínimo implementado, testes locais Windows PowerShell 5.1 aprovados (35/35); homologado para avanço. Foco Microsoft Teams, fonte exclusivamente sintética. Nenhuma dependência de Teams instalado, Outlook, IA, rede operacional, armazenamento ou privilégios administrativos.

## Porta operacional interna v1

`Get-TfiCollectionBatch -ApplicationConfiguration <objeto> -ChannelProfile <objeto> -SourcePort <objeto> -ReadBatch <scriptblock confiável> [-Cursor <string>] [-RequestedBatchSize <int>]`.

O chamador (composição explícita; nesta etapa apenas a suíte) injeta um objeto SourcePort com PortVersion = '1.0', MaxBatchSize inteiro 1–1000 e Capabilities (SourceCapabilities v1 declarada sem coleta). O scriptblock recebe cursor opaco e limite efetivo como argumentos posicionais e retorna um único envelope do adaptador: State, Capabilities, Events, NextCursor, IsComplete, Error. A declaração de capacidades não acessa a fonte; o lote informa disponibilidade observada. O contrato de porta é interno; os 18 schemas v1 não mudam. Não há descoberta de módulos, caminhos, clientes ou execução de código configurável. Scriptblock é código confiável versionado, nunca texto do usuário ou da mensagem. A porta não é sandbox: só registrar adaptadores revisados e autorizados.

Antes de chamar: validar configuração e perfil canônicos, composição Teams/Synthetic, IA/coleta real desativadas, perfil habilitado, declaração somente leitura e retomada, porta v1, tamanho e cursor. Limite efetivo = min(pedido, configuração, teto da porta). Não assumir teto universal de 100; o simulador declara 100 na composição. Cursor inicial vazio; retorno não vazio, opaco, até 4096 caracteres, sem controles ASCII; nunca interpretar, registrar ou persistir. Nesta porta sintética, indisponibilidade consome um passo e exige avanço; fontes reais precisarão de semântica própria autorizada, inclusive espera/repetição sem avanço.

Uma chamada síncrona por invocação. Validar envelope fechado, capacidade, linhagem, estados, limites, contratos de cada evento, tipos observáveis e perfil. Rejeitar lote integral em inconsistência; nenhum cursor avançado retornado em erro. Resultado: State, Capabilities, Events, NextCursor, IsComplete, EffectiveBatchSize, Error. Erros ContractError com códigos fixos TFI_COL_* e mensagens sanitizadas; sem conteúdo bruto, exceção, caminho local, código livre ou cursor da fonte. Não confundir estado Unavailable com zero mensagens. Não normalizar, deduplicar, classificar, armazenar ou disparar alertas; preserva entregas/revisões transitórias. Não há timeout/preempção de scriptblock nem buffer contra adaptador malicioso; chamada confiável delimitada, supervisão futura antes de fonte real.

## Validação e isolamento

`& ./tests/unit/Test-TfiCollection.ps1`, em sessão limpa no ambiente pessoal de desenvolvimento, após sincronização controlada, revisão do conjunto executável e verificação dos bytes locais. 35 asserções unitárias/integradas; mocks em memória e adaptador sintético existente. Nenhum cliente Microsoft é chamado; não usar em equipamento corporativo nesta atividade. Ver [procedimento de ambientes](../governance/EXECUTION-ENVIRONMENTS.md). Teste não comprova ausência absoluta de efeitos colaterais de PowerShell/Windows ou de callback não confiável. PS7, carga e fonte real pendentes. Compatibilidade com snapshot ENG-04 validada em F1B-002 no cenário sintético testado; módulo ENG-01 preservado.

FND-01 tratado nesta porta com teto explícito. FND-02 recebe validação mínima antes da chamada; resolução de política e snapshot permanecem em ENG-04. FND-03–06 permanecem conforme [gate da fundação](../project/FOUNDATION-GATE.md).
