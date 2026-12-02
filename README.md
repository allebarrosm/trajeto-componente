# trajeto

Componente compartilhado de **Trajeto** para **Gestão** (Android) e
**BackOffice** (Web): trajeto do representante num dia/faixa de horário e
**localização atual** de todos os representantes.

Mesma ideia dos pacotes [`roteiro`](../roteiro) e [`atendimento`](../atendimento):
o mapa vem do `RoteiroMap` (tipo de mapa, Street View, tela cheia,
agrupamento); o pacote não fala HTTP nem conhece token.

---

## O que foi unificado

| Peça | Antes | Agora |
|---|---|---|
| Modelo `TrackData` (8 chaves) | 2 cópias idênticas (+ `.g.dart`) | `TrajetoPonto.fromJson` |
| Store (`TrajetoMapStore` / `TrackMapStore`) | 2 cópias, ~320 linhas cada | `TrajetoStore` |
| Repositório + use case | `TrackrRepository`/`GetTrakcs` × 2 | `TrajetoRepository` |
| Montagem de datas e `codRepres` | 2 cópias, formatos diferentes | `TrajetoFiltro.toParams()` |
| Dia + horário de início/término | 2 diálogos | `TrajetoFilterFields` |
| Ícones (verde/vermelho/azul/track) | caminhos duplicados | `TrajetoMarkerFactory` (assets do pacote) |
| Tela do mapa (`TrackMap`) | 2 cópias sobre `GoogleMapWidget` de cada app | `TrajetoBody` sobre `RoteiroMap` |

### Bugs corrigidos no caminho (com teste)

1. **Penúltimo ponto sumia** — o laço era `i < tracks.length - 2`; o ponto
   antes do fim não virava marcador nem entrava na linha.
2. **Hora mal formatada** — o Gestão "completava" o zero do lado errado
   (09:05 virava `9:50`). Agora `TrajetoHora` sempre gera `HH:mm`.
3. **"Término" abria com a hora de início** no relógio do Gestão.
4. **Coordenada numérica quebrava** — o modelo antigo só aceitava texto
   (`"-23,5"`); agora aceita número também e descarta `(0,0)`/lixo via
   `GeoPoint.fromNullable` em vez de derrubar a lista inteira.
5. **Pontos fora de ordem** desenhavam a linha em zigue-zague; agora o
   repositório ordena por `DataHoraCaptura`.
6. **Corrida entre consultas** — voltar do tempo real enquanto o trajeto ainda
   carregava podia misturar os dois. O store descarta respostas antigas.
7. **Ids aleatórios** (`Random().nextInt`) nos títulos flutuantes podiam
   colidir; agora são determinísticos.
8. **BackOffice mandava a data sem codificar** na URL
   (`dataInicial=2026-11-30 08:00:00.000`). O adaptador codifica.
9. **Filtro incompleto** fazia a consulta silenciosamente não acontecer; agora
   o diálogo avisa ("Selecione um representante.") e continua aberto.

---

## Tempo real

- Ao abrir, o `TrajetoBody` já busca a localização atual em segundo plano
  (`prefetchRealTime: true`); o botão **Localização atual** desenha na hora.
- Com o mapa na tela, as posições são atualizadas a cada 30 s
  (`TrajetoStore(autoRefresh: ...)`, `null` desliga) sem mexer no zoom. Ao
  sair da tela (`dispose` do `TrajetoBody`), as consultas param.
- Pino apagado = última captura há mais de 30 min (`staleAfter`).

## Plotagem do trajeto

O `TrajetoProcessador` (em `core`, testável sem Flutter) prepara os pontos:

| Problema nos dados | O que aparece |
|---|---|
| Representante parado 40 min num cliente (40 pontos) | 1 ícone de **parada** com chegada/saída |
| Salto de GPS de alguns km | descartado |
| Ponto repetido (reenvio da fila) | descartado |
| Buraco de captura > 20 min | trecho **tracejado cinza** (caminho real desconhecido) |
| Centenas de pontos numa rua | linha por todos; marcador a cada 150 m |

A linha vai do claro (início) ao escuro (fim) para mostrar o sentido. O cartão
embaixo do mapa resume distância, duração, paradas e pontos. Os limites são
parâmetros de `TrajetoProcessador(...)`, passado ao `TrajetoStore`.

## Simulação

`package:trajeto/simulacao.dart` traz o `TrajetoSimulador`, uma `TrajetoApi`
em memória para teste e demonstração (não use em produção):

```dart
final store = TrajetoStore(
  repository: TrajetoRepository(TrajetoSimulador()),
);
```

- 13 representantes (códigos `101`–`113`) em SP e interior; o `113` não tem
  GPS (testa o aviso "sem trajeto").
- Dia de trabalho determinístico (mesmo representante + dia = mesmos pontos):
  deslocamentos a 20–45 km/h, visitas, almoço e um buraco de sinal à tarde.
- Com `ruido: true` (padrão), o que a API real manda: saltos de GPS,
  duplicados, pares fora de ordem e coordenada ora `"-23,55"`, ora número.
- `getUltimaLocalizacao` segue o relógio; fora do expediente o dia roda em
  loop, para sempre haver gente andando.
- `latencia`, `falhar` e `clock` para testar carregamento, erro e horário.

### Cenário de intervalos de captura

`TrajetoSimulador.intervalos()` cria 32 representantes na Grande SP, cada um
mandando a posição num ritmo: **1 s, 2 s, 5 s, 10 s, 15 s, 20 s, 30 s, 45 s,
1 min, 90 s, 2, 3, 4, 5, 7, 10, 12, 15, 20, 25, 30, 40, 45, 50 min, 1 h, 1h30,
2, 3, 4, 6, 8 e 12 h**. O nome mostra o ritmo (`R01 · 1 s`, `R25 · 1 h`).

- Todos rodam sem parar num circuito de quarteirões em volta da base, a
  40 km/h (~11 m/s): o de 1 s anda na tela; os outros "pulam" quando vence o
  intervalo deles.
- `DataHoraCaptura` é o último múltiplo do intervalo, então quem manda de
  hora em hora fica apagado (mais de 30 min sem posição).
- Para ver o de 1 s andando, use `TrajetoStore(autoRefresh:
  Duration(seconds: 1))`. No app de exemplo: menu **⋮ → Intervalos de
  captura (1 s a 12 h)**.

```dart
final store = TrajetoStore(
  repository: TrajetoRepository(TrajetoSimulador.intervalos()),
  autoRefresh: const Duration(seconds: 1),
);
await store.loadRealTime();
```

### App de exemplo

```bash
cd example
flutter pub get
flutter run -d chrome
```

Para o mapa aparecer no Web, troque `sua_chave` em `example/web/index.html`
por uma chave do Maps JavaScript API (não faça commit dela). No Android, ponha
`MAPS_API_KEY=...` em `example/android/local.properties`.

## Estrutura

```
lib/
  core.dart     # TrajetoPonto, TrajetoFiltro, TrajetoHora, TrajetoFormat, TrajetoProcessador (sem Flutter)
  data.dart     # TrajetoApi (contrato de transporte) + TrajetoRepository
  ui.dart       # TrajetoStore, TrajetoMarkerFactory, TrajetoBody, TrajetoFilterFields
  simulacao.dart # TrajetoSimulador (dados de teste)
  trajeto.dart  # barrel completo
assets/images/  # place-green, place-red, place-blue1, track (iguais nos 2 apps)
test/           # núcleo, processador, repositório, simulador e store
example/        # app Web/Android com o simulador
```

## Como rodar

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
```

## Uso nos apps

### 1. Transporte (uma vez por app) — já feito

- `Gestao/lib/src/screens/monitoramento/trajeto/infra/trajeto_api_gestao.dart`
- `BackOffice/lib/infra/repositores/monitoring/trajeto_api_backoffice.dart`

```dart
class GestaoTrajetoApi implements TrajetoApi {
  @override
  Future<TrajetoResponse> getTrajeto(Map<String, String> params) async =>
      _map(await _api.getData(
        api: "/api/representanteTrajeto/obterTrajeto",
        tipoAcesso: TipoAcesso.Integracao,
        parametros: params,
      ));
  // getUltimaLocalizacao: mesmo padrão, endpoint obterUltimaLocalizacao.
}
```

### 2. Store

```dart
final store = TrajetoStore(
  repository: TrajetoRepository(GestaoTrajetoApi()),
  onError: ToastEvent.showError,
  onMessage: ToastEvent.showMessage,
);

await store.load(TrajetoFiltro(
  agentCode: '849',          // vira 0000000849
  agentName: 'Fulano',
  date: DateTime(2026, 11, 30),
  start: TrajetoHora(8, 0),  // opcional (padrão 00:00:00)
  end: TrajetoHora(18, 0),   // opcional (padrão 23:59:59)
));

await store.loadRealTime();   // última localização de todos
await store.toggleRealTime(); // o botão do mapa: liga/desliga
```

### 3. Tela

```dart
TrajetoBody(store: store) // sem Scaffold; o app mantém a aba e o filtro
```

O botão **Localização atual** fica no canto superior esquerdo do mapa
(destacado quando o tempo real está ligado). Tocar de novo volta ao trajeto
filtrado.

### 4. Filtro

O seletor de representante é do app (cada um tem o seu, com a regra de
supervisor do Gestão). O pacote entrega o resto:

```dart
TrajetoFilterFields(
  filtro: filtro,
  onChanged: (value) => setState(() => filtro = value),
  agentField: MeuSeletorDeRepresentante(...),
)
```

## Dependência

Consumido por Git com o commit fixado, no mesmo padrão do `roteiro` e do
`atendimento` (Gestão e BackOffice já estão assim):

```yaml
trajeto:
  git:
    url: https://github.com/allebarrosm/trajeto-componente
    ref: 1b62e4dc153fe0544d3e2b39a8bf17856513fae5
```

Para atualizar, troque o `ref` e rode `flutter pub get`. O pacote usa o
**mesmo ref do `roteiro`** que os apps, então não precisa de
`dependency_overrides`. Para desenvolver junto, use um `pubspec_overrides.yaml`
com `trajeto: {path: ../trajeto}`.

## Decisões

| Tema | Decisão |
|---|---|
| Layout | igual no Android e no Web (o app só define o padding) |
| Mapa | `RoteiroMap` do pacote `roteiro` |
| Popup do ponto | `InfoWindow` nativo do marcador (data/hora + coordenada), como antes; parada mostra chegada/saída |
| Tamanho dos ícones | único: 48 (início/fim), 18 (pontos), 28 (tempo real) — ajustável em `TrajetoMarkerFactory` |
| Grade/Excel do trajeto | não migrado: o `TrackDataSource` do BackOffice não estava ligado a nenhuma tela |
