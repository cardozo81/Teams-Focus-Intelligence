# Onda 6E — configuração operacional governada (06/12/2026)

Base 410d5587ebbb2d3c4c21328b72df1757503741e5. Entrega sintética, candidato não homologado. Escritor único, sem máquina pessoal ou Codex. REAL-02 NO-GO.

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
