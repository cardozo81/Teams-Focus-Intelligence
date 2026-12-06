# Onda 6E — configuração operacional governada (06/12/2026)

Base 410d5587ebbb2d3c4c21328b72df1757503741e5. Entrega sintética publicada antes do encerramento técnico registrado ao fim deste documento. Escritor único na publicação inicial. REAL-02 NO-GO.

## Entregáveis

1. Editor offline autocontido em src/operational/editor.html: configuração guiada, importação/exportação explícita de JSON, rascunho avançado para regras, jornada, feriados, perfis, modelos, prompts e limites. Sem armazenamento no navegador, rede ou execução automática. CSP com hashes de script e estilo; build reproduzível via Node. A interface não substitui o validador nativo.
2. TFI.Operational.Bundle/1.0: configurações 1.4, catálogo de prompts e limites de execução, em um único arquivo versionável. Modelo inicial preserva Teams habilitado, Outlook/agenda/IA desligados e execução sequencial. Preferências pessoais e áudio não estão integrados ao supervisor multicanal.
3. Inspect: leitura local limitada a 256 KiB, sem abrir banco; SHA-256 dos bytes exatos; validação por funções existentes; plano sanitizado com fontes físicas, quatro canais lógicos, rotas, limites, avisos e fronteiras declaradas.
4. Compare: diferenças por domínio (supervisor, Teams, Outlook, captura e análise de agenda, IA, prompts, runtime); hash exato separado das diferenças de seções. Ordem de propriedades e representação JSON podem gerar diferenças conservadoras; não é equivalência semântica.
5. Run: exige SHA-256 de Inspect e valida novamente o mesmo pacote antes de iniciar. Novo laboratório wave05-ai-<guid>, sem alteração ou migração de laboratório existente. O monitor original recebe os mesmos objetos já lidos; relatório apresenta revisão, hash e plano declarado. Nenhum auto-apply, edição do banco em uso ou hot reload. Não equivale a homologação.
6. Rollback operacional: selecionar pacote anterior preservado pelo usuário, reinspecionar, executar em laboratório novo. Não restaura banco, cursores, decisões, orçamento de IA ou histórico; não há armazenamento automático de versões nem retomada de laboratório pelo novo lançador. O lançador histórico permanece inalterado quando usado sem o parâmetro opcional de apresentação.

## Uso (somente após gate nativo)

Abrir src/operational/editor.html no navegador, editar, exportar arquivo local. Preservar revisões exportadas. Em PowerShell Desktop 5.1, na raiz do repositório:

```powershell
$path = 'C:\caminho\TFI-synthetic-001.json'
$plan = .\src\Invoke-TfiOperationalConfiguration.ps1 -Action Inspect -Path $path
$plan | ConvertTo-Json -Depth 10
.\src\Invoke-TfiOperationalConfiguration.ps1 -Action Compare -PreviousPath 'C:\caminho\anterior.json' -Path $path
.\src\Invoke-TfiOperationalConfiguration.ps1 -Action Run -Path $path -ExpectedFingerprint $plan.Fingerprint
```

MaxPolls=0 exige console interativo; para teste limitado escolher valor positivo. Não executar em ambiente corporativo ou com dados reais. A configuração da agenda opera por fontes físicas: a fonte compartilhada habilita superfícies Teams/Outlook; a independente habilita Teams. Não há quatro conectores independentes.

## Evidência e limites

25/25 contrastes do modelo JS executados em V8, com bundle sintético real: estado inicial, fontes compartilhadas, imutabilidade, limites, política de rede/credenciais, datas, rotas, JSON inválido. Análise sintática dos scripts JS. Página montada com SHA-256 de script/estilo; cálculo de hash conferido com vetor conhecido. Verificação de build pelo Node, interação real de Chrome, parser/execução PowerShell 5.1, leitura local, lançamento e publicação WindowsNative ainda não executados.

Gate acumulado Test-TfiWave06C.ps1 abrange 6C/6D/6E desde c8a1d9440d2760c2abcee06436d15fd01f27f754. Não repetir os gates homologados 5/6B. O gate cria laboratório sintético novo para uma execução limitada a um ciclo do lançador, preserva os anteriores e verifica o editor no Chrome. O novo laboratório permanece como evidência. Testes nativos preparados, sem alegação de aprovação.

Pendências: retomada governada de configuração idêntica e armazenamento privado de revisões; UI guiada detalhada para rotas e regras, preferências e áudio; correlação transversal e tema da 6C/6D; testes de carga e qualidade 6F. #9/#18/#19/#1 continuam abertas. Não alterar autorização de acesso real.

## Encerramento técnico acumulado 6C/6D/6E

No candidato `d71d3a8fe3d8fbcf20b1d392903f15fe19bc4c92`, árvore `a568aa235f35865ff42aa9558986f8928f42b258`, o responsável reportou DOM 14, cadência 11, editor 25, build aprovado e verificação nativa 17 antes do timeout. Nenhum desses contrastes foi repetido. A execução nativa deixou o laboratório `wave05-ai-9db64e335695442981c99af8630d383d`, com pacote SHA-256 `4ceb9ebcb8ccef85ff66d853144004c9bc6fe0e62ebc40bb97cb0d8a2a084710`.

O único `multichannel-6cd-*.html` do laboratório de origem, produzido em 06/12/2026 18:15:51 (SP), foi `%LOCALAPPDATA%\TFI-PERSIST-02\wave05-ai-8e923aec63ac498a97349c0eb7f7d23d\reports\multichannel-6cd-f3379fb82a06.html`, SHA-256 `0d0f933e956ebe62a48fe2138e271db8e5ac7058e7314282e827722de3cf1acb`. O residual comparou o script e estilo incorporados aos blobs Git do candidato e usou o editor do mesmo commit. O HTML do novo laboratório é `reports\multichannel.html`, SHA-256 `99e663ae07b819d354cf006bda3f8b53d39f29b9e950f6ccfee3199162fe524b`. Ambos os arquivos foram preservados.

Com Chrome 158.0.8127.108 e Node 24.17.0, o diagnóstico reproduziu o timeout na primeira navegação do relatório após conexão local e antes do carregamento. Outra tentativa chegou às asserções Outlook e expôs a serialização de `DOMStringMap` pelo CDP. O verificador passou a extrair as propriedades como objeto simples, registrar fases distintas, exigir painel de cadência com valores materializados e isolar o perfil de teste da configuração de proxy. Os prazos e o mecanismo de encerramento foram preservados. A demora foi localizada na navegação inicial do perfil padrão, sem atribuição conclusiva a um serviço do Windows ou processo interno do Chrome.

Resultado residual `TFI_6C_BROWSER_OK checks=37 CSP=ok JS_ERRORS=0 HTTP=0` e `TFI_6C_TEARDOWN_OK`. O navegador confirmou relatório, recarga, editor e encerramento do processo com remoção do perfil temporário. Gate técnico acumulado concluído no perímetro sintético. Aceite visual humano permanece aberto. REAL-02 NO-GO.
