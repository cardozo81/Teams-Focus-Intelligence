# Onda 3A — candidato de engenharia integrado

## Onda 2 — aceite do responsável e início da Onda 3A (05/12/2026)

O responsável respondeu “tudo aprovado” e determinou continuidade em grandes lotes. Aceite de produto da inspeção visual e dos encaminhamentos apresentados; não foi discriminada execução do comando audível, portanto não registrar emissão física nem ensaio ponta a ponta. A ausência de prova física foi aceita como ressalva não bloqueante nesta fase. Encaminhar foco externo dinâmico, áudio ponta a ponta, auditoria automatizada de preferências e backup conjunto de sidecars como evoluções posteriores; episódios e identidades transversais #9/#18/#19, contexto de IA #1, cobertura real #20/#12. Encerrar #7/#8 no perímetro sintético comprovado. Sem repetir o gate aprovado. REAL-02 NO-GO.

## Onda 3A — candidato integrado de engenharia (#9) (05/12/2026)

Implementação candidata opt-in: cadastro 1–4 fontes Teams/Synthetic, identidade/cursor/configuração por origem, supervisor sequencial ou aquisição limitada por runspaces, escritor SQLite único, créditos e backpressure, retentativa/quarentena, saída de parada e relatório HTML por origem com incorporação do renderer individual em sandbox. Sem alterar motores, adaptador, migrations ou relatório monocanal. Configuração exemplo segunda fonte desligada. Gate focal inicial Test-TfiWave03A.ps1: parser, cadastro, colisão literal, equivalência intermodos, sobreposição temporal, limites, retomada, integridade e geração HTML. Não executado em PS5.1 nesta integração. Não é homologação da matriz de 24 cenários: faltam contrastes de falhas, justiça/barreiras, saturação, timeout, baseline isolado, benchmark estatístico, validação browser/CSP e outros residuais do contrato. #9 aberta; modo sequencial padrão, áudio/IA desabilitados; REAL-02 NO-GO.

## Uso pessoal sintético

```powershell
$cfg=Get-Content -LiteralPath .\config\supervisor.synthetic.example.json -Raw -Encoding UTF8 | ConvertFrom-Json
$cfg.Sources[1].Enabled=$true
$cfg.Mode='Concurrent'
.\Start-TFI.ps1 -Multisource -Name wave03-demo -SupervisorConfiguration $cfg -MaxPolls 200
```

O modo legado permanece o default. Cada nome wave03 identifica laboratório separado; não reutilizar um laboratório legado. Fonte com lacuna permanece sem avanço automático; nova execução retoma cursor confirmado. MaxPolls limita rodadas, não mensagens; lotes pendentes na parada não são confirmados. O relatório é publicado ao final da execução, de forma atômica; ainda não há atualização periódica multifonte. O frame usa CSP e sandbox com scripts e sem same-origin; a renderização precisa ser confirmada no navegador Windows. Preferências e som não são compartilhados; som multifonte desabilitado. Sem coleta real.

## Gate e limites

`Test-TfiWave03A.ps1 -ExpectedSha <sha> -ExpectedTree <tree>` em Windows PS5.1 x64 pessoal, checkout limpo. Gate de checkpoint integrado, não gate final de homologação. Não repetir suítes inalteradas. A decisão de promoção de concorrência depende de prova de equivalência, falhas e benchmark conforme matriz. Retorno a modo legado: executar Start-TFI sem -Multisource, sem remover bancos ou histórico. Não há promessa de cancelamento de I/O bloqueante: o encerramento espera trabalhadores sintéticos finitos; timeout invalida retorno e reserva slot até saída. Relatório não soma mensagens ou indicadores interorigens. Último executável homologado permanece 5d56cdb5b85c519feb2a42c1f4bb2c21f5afa329.
