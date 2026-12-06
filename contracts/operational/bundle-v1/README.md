# TFI.Operational.Bundle/1.0

Schema, Revision (identificador declarativo), Configuration (TFI.Multichannel/1.4), PromptCatalog (TFI.Ai.Prompts/1.0), Runtime (MaxDiskMiB 32–1024, MaxPolls 0–10000). UTF-8 sem BOM, até 262144 bytes. SHA-256 dos bytes identifica o arquivo, não constitui assinatura/autorização institucional.

Inspect devolve TFI.Operational.Plan/1.0 após validação nativa, sem banco. Inclui hash, revisão, modo e trabalhadores efetivos, contagem de fontes físicas configuradas, quatro canais lógicos, janela e fronteiras declaradas, rotas públicas, limites, avisos e fingerprints por seção. Não exporta aliases, regras textuais, prompt bruto ou referência de credencial. Disponibilidade declarada não equivale à disponibilidade observada. Sound=Disabled; RealSources=Prohibited.

Compare devolve TFI.Operational.Delta/1.0 com os hashes anterior e novo, seções alteradas, mudança dos bytes, indicação de laboratório novo e política de reversão. A comparação é estrutural. Run valida, fixa o SHA-256 e cria um laboratório novo.

## Extensões da Onda 6F

`TFI.Operational.Bundle/1.1` acrescenta `Preferences`. Os demais campos e validadores continuam iguais. `Channels` contém exatamente TeamsMessage, OutlookEmail, TeamsAgenda e OutlookAgenda, cada um com Observe, Prioritize ou Mute. `Priorities` lista zero a duas prioridades distintas entre P1 e P2. `Groups` segue as regras de vigência de TFI.Followup/1.0, com identidades sintéticas e sem sobreposição no mesmo grupo. `QuietHours` é nulo ou contém StartMinute e EndMinute distintos, entre 0 e 1439, na hora civil de São Paulo. O intervalo inclui o início, exclui o fim e pode atravessar a meia-noite.

`Plan/1.1` acrescenta resumo de preferências, sem lista de identidades de grupos. `Delta/1.1` usa a seção Preferences quando comparações envolvem versões 1.1. A simulação observa o estoque materializado e aplica as preferências sem emissão, redes ou áudio. O registro também aceita bundles 1.0, que não aplicam preferências pessoais novas.

`TFI.Operational.Binding/1.0` tem Schema, Name, DatabaseId e Fingerprint. Em laboratórios governados, Resume exige correspondência exata com o registro e a identidade interna do banco. Register arquiva os bytes privados. History mostra revisão, hash e data de registro. Status verifica o vínculo e retorna a configuração ativa. Escolher outra revisão abre outro laboratório. Restauração do SQLite atribui outra identidade.

`TFI.Operational.Health/1.0` expõe fronteiras e tamanho SQLite, estado por fonte, presença de backlog, disponibilidade, cobertura, recursos e latências da sessão. Outlook e agenda confirmam e processam no mesmo fluxo transacional. Valores sem medição ficam nulos, incluindo percentis abaixo da população de referência. A conclusão significa fim do corpus sintético finito.

[Procedimento e limites operacionais](../../../docs/engineering/TFI-WAVE-06F.md).

## Central de Configurações — Onda 7A (candidato)

Nenhuma alteração normativa dos contratos 1.0/1.1. O editor guiado cobre coleções e parâmetros do bundle, mas sua pré-validação não substitui Inspect. Evidência importada de plano, histórico ou status é declaração local associada ao SHA-256 dos bytes do pacote, sem autenticação. O HTML não registra, executa, retoma ou abre bancos. [Manual e gate seletivo](../../../docs/engineering/TFI-WAVE-07A-CENTRAL.md).
