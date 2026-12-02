## Não publicado

- O botão de tempo real do `TrajetoBody` agora mostra o texto
  "Localização atual dos representantes" em vez do ícone (fica com a cor
  primária quando ativo e quebra em duas linhas em telas estreitas). O texto
  pode ser trocado com `realTimeLabel`.

## 0.2.0

### Tempo real mais rápido
- Ícones decodificados ao criar o store (`preload`), não na primeira consulta.
- `TrajetoBody` busca a localização atual em segundo plano ao abrir
  (`prefetchRealTime`): o botão "Localização atual" desenha na hora.
- Reabrir o tempo real mostra a última resposta e atualiza por trás.
- Consultas simultâneas (prefetch, botão, timer) viram uma só.
- Atualização automática a cada 30 s (`autoRefresh`) só com o mapa na tela;
  move os pinos (id estável por representante) sem reenquadrar o zoom.
- Um pino por representante (a captura mais recente); posição com mais de
  30 min (`staleAfter`) aparece apagada; selo "Ao vivo · atualizado às".

### Plotagem do trajeto
- `TrajetoProcessador` (Dart puro): descarta saltos de GPS e duplicados,
  agrupa pontos parados em **paradas** (cliente, almoço), separa trechos
  **sem sinal** e calcula distância/duração.
- Linha em degradê (clara no início, escura no fim) com contorno branco.
- Trecho sem sinal tracejado em cinza (montado em pedaços: funciona no Web).
- Marcadores intermediários espaçados (150 m); a linha passa por todos os
  pontos. Paradas com ícone próprio e popup com chegada/saída.
- Cartão de resumo: distância, duração, paradas e pontos.

### Simulação
- `package:trajeto/simulacao.dart`: `TrajetoSimulador`, uma `TrajetoApi`
  com 13 representantes fictícios, dia completo determinístico e ruído da
  API real (saltos, duplicados, ordem trocada, coordenadas texto/número).
- `TrajetoSimulador.intervalos()`: 32 representantes mandando a posição de
  1 s em 1 s até 12 h em 12 h (`intervaloCaptura`), sempre em movimento.
- `example/`: app Web/Android usando o simulador, com troca de cenário.

## 0.1.0

- Primeira versão: trajeto e localização atual unificados de Gestão e BackOffice.
