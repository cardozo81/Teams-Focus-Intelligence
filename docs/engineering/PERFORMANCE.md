# Desempenho e orçamento computacional

Metas preliminares, não medições comprovadas. Hardware do diagnóstico histórico não constitui requisito mínimo; memória disponível pontual não prova pressão permanente.

| Métrica | Meta | Atenção |
|---|---:|---:|
| CPU média ociosa | ≤0,2% | 0,5% |
| CPU média normal | ≤0,5% | 1% |
| RAM núcleo | ≤100 MB | 150 MB |
| Processos persistentes | 1 | 2 |
| Processos auxiliares IA ociosos | 0 | 0 |
| Classificação por regras | ≤100 ms | 500 ms |
| Detecção até alerta | ≤2 s | 5 s |
| Logs técnicos | ≤1 MB/dia | 5 MB/dia |
| Indicadores próprios | ≤5 MB/dia | 20 MB/dia |
| Rede externa sem IA | 0 | 0 |

Metodologia candidata: identificar hardware, OS/PS, versão, perfil e carga sintética reproduzível; medir baseline, ociosidade após aquecimento, carga normal e rajadas, reinício e crescimento prolongado. Registrar duração, eventos/s, percentis de latência (p50/p95/p99), perdas, CPU normalizada por capacidade lógica do host, working set e private bytes, I/O, crescimento de disco, processos e rede. Definir duração/volume amostral antes da homologação; não comparar resultados com métodos diferentes. Isolar latência de observação e classificação; não inferir latência de origem desconhecida.

Perfis candidatos: Econômico padrão, Equilibrado e Diagnóstico temporário. Cenários H1 8 GB/4 lógicos, H2 16 GB/8, H3 ≥32 GB/≥12; não requisitos mínimos. Preferir eventos, polling adaptativo, debounce, filas limitadas, backoff, consolidação incremental, rotação e histórico sob demanda. Não sacrificar integridade por consumo; medir em processo integrado, não criar processo por motor. IA seletiva, sem modelos permanentemente carregados.
