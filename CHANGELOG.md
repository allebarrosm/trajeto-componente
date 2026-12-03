## Não publicado

- Celular: ícones do mapa (início/fim, pontos, localização atual e a onda)
  com o **dobro do tamanho** (`TrajetoMarkerFactory.mobileScale`). No Web
  não muda.
- Texto do botão de tempo real centralizado quando quebra em duas linhas.
- Removidas as **paradas**: sem ícone laranja, popup de chegada/saída nem
  contagem no cartão de resumo. Saem `TrajetoParada`,
  `TrajetoProcessado.paradas`/`tempoParado` e `TrajetoMarkerFactory.stop`
  (`stopSize`/`stopColor`). Pontos parados no mesmo lugar continuam
  virando um ponto só na linha.
- O botão de tempo real do `TrajetoBody` agora mostra o texto
  "Localização atual dos representantes" em vez do ícone (fica com a cor
  primária quando ativo e quebra em duas linhas em telas estreitas). O texto
  pode ser trocado com `realTimeLabel`.
- Tempo real: quando um representante muda de lugar o pino **desliza** até a
  posição nova (`slideDuration`, 1,2 s) e **pulsa** com uma onda em volta por
  alguns segundos (`highlightDuration`, 5 s). Com o mapa longe o deslocamento
  é de poucos pixels; a onda mostra quem andou. Mudanças abaixo de 5 m
  (ruído do GPS) não animam. `Duration.zero` desliga cada efeito.
- Web: ícones criados com `BitmapDescriptor.bytes` com tamanho fixo (antes
  `fromBytes`, que o plugin transformava num blob novo a cada atualização e
  sem respeitar a âncora). No Android continua `fromBytes`.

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
