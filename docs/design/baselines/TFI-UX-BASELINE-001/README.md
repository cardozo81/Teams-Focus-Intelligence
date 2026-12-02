# TFI-UX-BASELINE-001

Baseline visual e funcional conceitual v0.1 do Teams Focus Intelligence, aprovada pelo responsável em 02/12/2026. Referência obrigatória para M7A/M7B (ENG-13), não implementação operacional. [Issue #10](https://github.com/cardozo81/Teams-Focus-Intelligence/issues/10).

## Inventário e integridade

| Arquivo | Finalidade | Situação |
|---|---|---|
| [TFI_Prototipo_Interativo.html](TFI_Prototipo_Interativo.html) | Original aprovado, imutável | Integridade SHA-256 conferida |
| [TFI-Diretriz-UX-Reporting.txt](TFI-Diretriz-UX-Reporting.txt) | Requisitos de produto, UX e reporting | Presente e revisado |
| [TFI-Diretriz-Multicanal.txt](TFI-Diretriz-Multicanal.txt) | Diretriz de arquitetura e sequenciamento | Presente e revisado |
| [SHA256SUMS.txt](SHA256SUMS.txt) | Manifesto do HTML original | Conferido |
| README.md | Inventário, governança e rastreabilidade | Atualizado |

Evidência de verificação remota em 02/12/2026: commit `7896b5626f6141ee6dea43efef279b0c7fb463fb`, blob Git `13e9e9d49a7471438a576bf955bfc63c21998c88`; HTML recuperado em base64, decodificado e submetido a SHA-256. Tamanho efetivo: **268.305 bytes**; hash calculado e esperado: `af8344135b80ac3e64ecb7e954e64b0343c28bd2585bfb1add3c22901f421938`. Correspondência integral. O manifesto cobre apenas o HTML. Não confundir hash Git do blob com SHA-256 do arquivo.

Verificação local opcional: na pasta da baseline, executar `Get-FileHash -LiteralPath .\TFI_Prototipo_Interativo.html -Algorithm SHA256` e comparar com o manifesto.

## Escopo e pendências

As diretrizes originais em TXT são a referência de requisitos; não duplicá-las em um UX-REQUIREMENTS.md sem necessidade. A matriz TRACEABILITY-MATRIX.md será elaborada em M7A, vinculando cada componente, requisito, contrato, motor, teste e evidência. As dez visões são previstas, incluindo a área de aceite rotulada "Validar protótipo" no HTML.

Inspeção estática: HTML pt-BR com estilos e scripts incorporados, CSP com connect-src none, sem referências externas em script src ou link href identificadas. Isso não substitui teste em navegador, segurança, acessibilidade, reconciliação de dados ou homologação humana operacional. Dados e limiares fictícios não são indicadores oficiais.

## Governança

Preservar o HTML original byte a byte. A referência está versionada no repositório; não é necessário anexar novamente o ZIP à issue para garantir acesso ao original. Vincular #5, #8, #9 e #12. Monitoramento contínuo é a finalidade primária; filtros do relatório não alteram coleta. IA opcional; fontes reais, persistência operacional e paralelismo dependem de autorização própria.

M5-PERF-01: Contracts 58/58 aprovado no SHA `083153dc969f9af30bcbf7d815dfc38cb9e18664`; Consolidation 48 ainda sem evidência de execução concluída. Preservar esse checkout até concluir o gate; o executor atual rejeita deltas não Markdown fora da lista permitida. A inclusão documental de HTML/TXT não modifica motores, contratos, configurações, fixtures ou testes, mas exige revisão do delta antes da próxima sincronização. Não iniciar entrega C antes da homologação B e autorização correspondente.
