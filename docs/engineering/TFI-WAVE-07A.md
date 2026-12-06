# Onda 7A — Central de Configurações, incremento candidato

## Situação atual — expansão funcional integrada

O incremento inicial descrito abaixo foi sucedido pela expansão integrada da própria Onda 7A. O procedimento e gate atuais estão em [TFI-WAVE-07A-CENTRAL.md](TFI-WAVE-07A-CENTRAL.md). As instruções abaixo são histórico do candidato anterior; não executar o antigo gate separadamente. As evidências V8 daquele incremento ficam preservadas; não há aceite Chrome/nativo novo.

Base `b9a761bcf338c98f107a3d3c63f1b4d28cfcc3e4`, árvore `ee282bf38dbb6ad7ff416d75f487632659b657ae`. Escritor exclusivo ChatGPT/GitHub; Codex temporariamente indisponível. Perímetro sintético, REAL-02 NO-GO.

## Entrega

- Estado único, rascunho guiado e JSON pendente separados; validação conjunta de campos, preservação de entradas inválidas ao alternar áreas, confirmação explícita para importação e descarte, revisão não exportada sinalizada.
- Navegação nas 13 áreas, tokens extraídos da baseline TFI-UX-BASELINE-001, menu retrátil, cards dos quatro canais e matriz declarativa das rotas de IA. Nenhuma inferência de conexão ou validação nativa.
- Catálogo `src/operational/editor-fields.js`: 30 campos guiados, com caminho, consumidor, descrição, aplicação, dependências, limites quando comprovados, exemplo quando pertinente e referência. Valores do modelo sintético são apresentados como tais. Ajuda com details/summary acessível; os parâmetros avançados mantêm JSON integral.
- Fronteiras editáveis em São Paulo e convertidas a UTC; recusa de horários ambíguos/inexistentes. Workers sem edição no sequencial, valor declarado preservado. Fontes de agenda não selecionadas visualmente quando domínio desativado, intenção preservada.
- Contratos, modelos, motores, lançador, persistência, arquivos de configuração e baseline original preservados. O navegador não possui integração com PowerShell; os comandos são exemplos para seleção manual. Exportação solicitada não comprova arquivo gravado.

## Evidência e gate focal

Identidade da base e árvore conferidas pela API Git; reprodução exata do HTML 6F em JavaScript, SHA-256 contrastado com vetor conhecido, parser JS dos assets e teste de shape 1.0/1.1 no modelo anterior, cobertura estática dos 30 helpers e ausência de IDs duplicados. 39 contrastes adicionais passaram no V8 com DOM simulado sobre os blobs do candidato: correspondência de ativos, estado inicial, dependências, preservação de entradas inválidas, aplicação conjunta, conversão de São Paulo inclusive transições históricas (horário inexistente e ambíguo recusados), fontes físicas, opt-in 1.1, silêncio, estado não exportado, importação cancelada e confirmada, JSON inválido, descarte cancelado e confirmado, exportação por Blob simulado, navegação nas 13 áreas, identidade e ancestralidade. Não houve execução em Chrome ou Windows Desktop 5.1 neste ambiente. O ensaio simulado não certifica DOM real, CSP aplicada, seletor nativo de data, download em disco ou acessibilidade.

Na máquina pessoal, sincronizar por fast-forward após verificar workspace limpo e a identidade do candidato. Usar Node com WebSocket nativo e Chrome local, sem rede ou dados reais:

```powershell
node .\src\operational\build-editor.js --verify
if ($LASTEXITCODE -ne 0) { throw 'TFI_7A_BUILD' }
node .\tests\engineering\Test-TfiWave07AChrome.js .\src\operational\editor.html "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
if ($LASTEXITCODE -ne 0) { throw 'TFI_7A_CHROME' }
```

Gate em Chrome preparado, não executado. A execução humana deve ocorrer preferencialmente após completar o lote funcional residual, evitando repetir o mesmo gate por subincremento. Preservar evidências anteriores 6C–6F. O novo gate concentra-se no editor e reusa o encerramento cooperativo. Não repetir relatórios/SQLite inalterados por rotina. Testar Inspect nativo de um pacote exportado no gate final e registrar evidências visuais.

## Residuais da própria 7A

Este incremento **não encerra a Onda 7A**. Ainda faltam controles guiados completos de IA (perfis, esforço, prompts, limites, orçamento/cotas), regras semânticas, grupos por vigência, jornada/feriados, importação verificável de evidência nativa, estado nativo/registro/vínculo, cópia dedicada dos comandos e gate completo com Chrome e aceite visual. As áreas correspondentes são explicitamente declarativas ou direcionam ao JSON; não simulam funcionalidades inexistentes. Datas usam seletores nativos cuja apresentação regional depende do navegador, enquanto conversão é explicitamente São Paulo; o formato visual fixo dd/MM/yyyy HH:mm:ss permanece residual. Não fechar issues anteriores nem promover REAL-02. O aceite técnico 6F permanece a referência anterior.
