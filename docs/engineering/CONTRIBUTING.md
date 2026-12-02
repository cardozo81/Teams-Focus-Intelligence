# Padrões de engenharia e contribuição

## Fluxo aprovado

GitHub é a referência oficial; ChatGPT implementa e revisa atividades autorizadas via integração. Antes de escrever, consultar estado remoto, escopo e referência; se necessário investigar estado local por script, sem afirmar acesso inexistente. Commits com ID de atividade, preferencialmente pequenos e coerentes; exclusivamente `main`, sem novas branches de desenvolvimento ou PRs; um único escritor por vez, revisão de delta, publicação sem força condicionada ao SHA inicial e rollback por revert revisado. Manter distinta a referência homologada e o candidato em main. Não forçar atualização, apagar alterações, reescrever histórico ou publicar release sem aprovação. Caso concorrência altere a referência, parar e reconciliar. Sincronizar workspace Windows por script específico, com validação de origem, branch, estado limpo e avanço somente fast-forward; se houver divergência, relatar sem reset/clean. Não instalar dependências implicitamente. Preferir scripts versionados no Git, sincronização controlada por comandos explícitos e execução no workspace autorizado, evitando downloads avulsos. Se houver bloqueio de execução, respeitar políticas e avaliar assinatura confiável autorizada; não desbloquear automaticamente nem alterar políticas. Antes de importar ou executar módulos, analisar sintaxe com System.Management.Automation.Language.Parser no runtime de destino. Ao gerar código por substituição de texto, usar substituições literais (função de substituição quando aplicável) e verificar integridade do conteúdo final.

## Idioma e encoding

Documentação, interface, comentários e mensagens em pt-BR com acentos e cedilha. Identificadores técnicos internos estáveis em inglês ASCII; preservar APIs, comandos e textos externos obrigatórios. Exceção futura: templates de prompts do produto em en-US por padrão; idioma parametrizável independentemente da apresentação pt-BR. Não traduzir identificadores canônicos.

| Arquivos próprios | Codificação |
|---|---|
| .ps1, .psm1, .psd1 | UTF-8 com BOM |
| .md, .json, .jsonl, .html, .css, .js, arquivos de governança e logs | UTF-8 sem BOM |
| CSV técnico | UTF-8 sem BOM |
| CSV para Excel | BOM quando compatibilidade exigir |
| Diagnose.ps1 histórico / externos | Preservar bytes originais |

LF para novos arquivos; HTML declara charset UTF-8. No PowerShell 5.1, leitura/gravação explícitas: não depender de encoding implícito, redirecionamento, Out-File, Export-Csv, Get-Content ou Set-Content. -Encoding UTF8 não tem o mesmo comportamento de BOM entre 5.1 e 7. Exemplo de APIs .NET para texto próprio, com erro em Unicode inválido:

```powershell
$utf8Strict = [System.Text.UTF8Encoding]::new($false, $true)
$text = [System.IO.File]::ReadAllText($path, $utf8Strict)
[System.IO.File]::WriteAllText($outputPath, $text, $utf8Strict)
```

Para scripts novos, usar a variante com BOM ($true, $true). Para validação de bytes, usar GetString sobre bytes após verificar/tratar BOM, pois ReadAllText pode detectar outras codificações automaticamente. .editorconfig orienta editor; .gitattributes normaliza finais de linha e protege o diagnóstico histórico; nenhum dos dois garante BOM. Não usar working-tree-encoding para fontes UTF-8 próprias. Não alterar página de código do sistema nem remover acentos como correção. Testar caracteres por code points independentes e igualdade ordinal (gestão, atenção, classificação, João, informação, ação, cedilha, euro e travessão). Verificar ausência de U+FFFD e padrões suspeitos de corrupção com revisão contextual. Mojibake bloqueia homologação.

## Módulos

Manifesto .psd1 com RootModule, ModuleVersion, PowerShellVersion = '5.1', exports e dependências explícitos. .psm1 com funções coesas; Public/Private somente quando necessário. Verbos aprovados quando aplicável; imports por caminhos relativos confiáveis a partir do módulo/workspace, não diretório corrente. Sem alteração persistente de PSModulePath; sem wildcard de exports, rede ou monitoramento na importação. Não criar módulos vazios.

Versionar contratos e metodologias separadamente da versão de aplicação; mudanças incompatíveis exigem migração e decisão. Adotar versionamento semântico para releases quando houver produto funcional. Testar componentes afetados e registrar evidências. Revisar dependências, segurança, caracteres, diff e links. Ver [testes](TEST-PLAN.md) e [AGENTS](../../AGENTS.md).
