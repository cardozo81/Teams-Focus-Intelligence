# TFI.Operational.Bundle/1.0

Schema, Revision (identificador declarativo), Configuration (TFI.Multichannel/1.4), PromptCatalog (TFI.Ai.Prompts/1.0), Runtime (MaxDiskMiB 32–1024, MaxPolls 0–10000). UTF-8 sem BOM, até 262144 bytes. SHA-256 dos bytes identifica o arquivo, não constitui assinatura/autorização institucional.

Inspect devolve TFI.Operational.Plan/1.0 após validação nativa, sem banco. Inclui hash, revisão, modo e trabalhadores efetivos, contagem de fontes físicas configuradas, quatro canais lógicos, janela e fronteiras declaradas, rotas públicas, limites, avisos e fingerprints por seção. Não exporta aliases, regras textuais, prompt bruto ou referência de credencial. Disponibilidade declarada não equivale à disponibilidade observada. Sound=Disabled; RealSources=Prohibited.

Compare devolve TFI.Operational.Delta/1.0: Previous, Next, ChangedSections, ExactBytesChanged, RequiresNewLab, Policy, Rollback. Comparação conservadora, não semântica. Run valida novamente, exige hash igual ao fornecido e cria laboratório novo. Nenhuma aplicação em execução, migração ou reversão de dados. Preservação dos arquivos exportados é responsabilidade do usuário; selecionar versão anterior é rollback apenas de configuração em laboratório novo.
