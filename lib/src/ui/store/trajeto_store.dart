import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Color, Colors, Offset;
import 'package:flutter_floating_map_marker_titles_core/model/floating_marker_title_info.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:mobx/mobx.dart';

import '../../core/trajeto_filtro.dart';
import '../../core/trajeto_format.dart';
import '../../core/trajeto_ponto.dart';
import '../../core/trajeto_processador.dart';
import '../../data/trajeto_api.dart';
import '../../data/trajeto_repository.dart';
import 'trajeto_marker_factory.dart';

part 'trajeto_store.g.dart';

/// O que o mapa está mostrando.
enum TrajetoModo {
  /// Nada carregado ainda.
  vazio,

  /// Trajeto de um representante (linha + início/fim).
  trajeto,

  /// Última localização de todos os representantes.
  tempoReal,
}

/// Estado do Trajeto, compartilhado entre Gestão (Android) e BackOffice (Web).
///
/// Substitui o `TrajetoMapStore` (Gestão) e o `TrackMapStore` (BackOffice),
/// que eram cópias com pequenas divergências.
class TrajetoStore = TrajetoStoreBase with _$TrajetoStore;

abstract class TrajetoStoreBase with Store {
  TrajetoStoreBase({
    required TrajetoRepository repository,
    TrajetoMarkerFactory? markerFactory,
    this.processador = const TrajetoProcessador(),
    void Function(String message)? onError,
    void Function(String message)? onMessage,
    this.lineColor = Colors.blue,
    this.titleColor = const Color.fromARGB(255, 7, 66, 154),
    this.autoRefresh = const Duration(seconds: 30),
    this.staleAfter = const Duration(minutes: 30),
    this.slideDuration = const Duration(milliseconds: 1200),
    this.highlightDuration = const Duration(seconds: 5),
    bool preloadIcons = true,
    DateTime Function()? clock,
  })  : _repository = repository,
        markerFactory = markerFactory ?? TrajetoMarkerFactory(),
        _onError = onError ?? ((_) {}),
        _onMessage = onMessage ?? ((_) {}),
        _clock = clock ?? DateTime.now {
    if (preloadIcons) unawaited(this.markerFactory.preload());
  }

  final TrajetoRepository _repository;
  final TrajetoMarkerFactory markerFactory;
  final TrajetoProcessador processador;
  final void Function(String message) _onError;
  final void Function(String message) _onMessage;
  final DateTime Function() _clock;

  /// Cor base da linha: o começo é mais claro e o fim mais escuro (a linha
  /// escurece no sentido do deslocamento).
  final Color lineColor;
  final Color titleColor;

  /// Intervalo da atualização automática do tempo real enquanto o mapa está
  /// na tela. `null` desliga.
  final Duration? autoRefresh;

  /// Localização mais antiga que isso aparece apagada (sem sinal recente).
  final Duration staleAfter;

  /// Tempo real: quando um representante muda de lugar o pino desliza até a
  /// posição nova neste tempo (em vez de pular). [Duration.zero] desliga.
  final Duration slideDuration;

  /// Tempo real: por quanto tempo o pino que mudou de lugar pulsa (onda em
  /// volta). Com o mapa longe o deslocamento é de poucos pixels; é o
  /// destaque que mostra quem andou. [Duration.zero] desliga.
  final Duration highlightDuration;

  /// Abaixo disso (metros) a nova posição é ruído do GPS: não anima.
  static const double movedThreshold = 5;
  static const Duration _frame = Duration(milliseconds: 50);
  static const Duration _pulse = Duration(milliseconds: 1000);

  /// Mensagens mostradas ao usuário (públicas para teste e para o app).
  static const String semTrajeto =
      'Representante sem trajeto nesse intervalo...';
  static const String semLocalizacao =
      'Nenhuma localização atual de representantes encontrada...';

  int _request = 0;

  /// Última resposta do tempo real: reabrir o modo mostra na hora e atualiza
  /// por trás.
  List<TrajetoPonto>? _realTimeCache;
  DateTime? _realTimeCacheAt;
  Future<TrajetoResult<List<TrajetoPonto>>>? _realTimeInFlight;

  Timer? _timer;
  int _viewers = 0;
  final Map<String, int> _titleIds = {};

  /// Pinos do tempo real (por representante) com o estado da animação.
  final Map<String, _RealTimePin> _pins = {};
  final Stopwatch _animationClock = Stopwatch()..start();
  Timer? _animation;
  String? _lastFrameKey;
  BitmapDescriptor? _realTimeIcon;
  List<BitmapDescriptor>? _highlightIcons;

  @observable
  TrajetoFiltro filtro = const TrajetoFiltro();

  @observable
  TrajetoModo modo = TrajetoModo.vazio;

  @observable
  bool loading = false;

  /// Atualização automática do tempo real em andamento (sem barra de
  /// carregamento: o mapa já está mostrando dados).
  @observable
  bool refreshing = false;

  /// Pontos limpos do trajeto, ou a posição de cada representante.
  @observable
  ObservableList<TrajetoPonto> pontos = ObservableList<TrajetoPonto>();

  /// Paradas, trechos, distância e duração do trajeto carregado.
  @observable
  TrajetoProcessado resumo = TrajetoProcessado.vazio;

  /// Quando a localização atual foi recebida.
  @observable
  DateTime? atualizadoEm;

  @observable
  Set<Marker> markers = <Marker>{};

  @observable
  Set<Polyline> polylines = <Polyline>{};

  @observable
  List<FloatingMarkerTitleInfo> titles = const [];

  @observable
  TrajetoPonto? selected;

  /// Incrementa quando o mapa deve ser enquadrado no conjunto novo (não muda
  /// nas atualizações automáticas, para não tirar o zoom do usuário).
  @observable
  int fitVersion = 0;

  @computed
  bool get isRealTime => modo == TrajetoModo.tempoReal;

  @computed
  LatLng? get streetViewCoord {
    final ponto = selected;
    return ponto == null ? null : LatLng(ponto.latitude, ponto.longitude);
  }

  @action
  void setFiltro(TrajetoFiltro value) => filtro = value;

  @action
  void select(TrajetoPonto? ponto) => selected = ponto;

  @action
  void clearSelection() => selected = null;

  // ---------------------------------------------------------------- trajeto

  /// Carrega o trajeto do filtro (o informado ou o atual).
  ///
  /// Devolve `true` quando a consulta foi feita (mesmo vazia) — o diálogo do
  /// app usa isso para decidir se fecha.
  @action
  Future<bool> load([TrajetoFiltro? value]) async {
    if (value != null) filtro = value;

    final error = filtro.validate();
    if (error != null) {
      _onError(error);
      return false;
    }

    final request = ++_request;
    _reset(TrajetoModo.trajeto);
    loading = true;

    try {
      final result = await _repository.fetchTrajeto(filtro);
      if (request != _request) return false;

      if (!result.isSuccess) {
        _onError(result.errorMessage!);
        return false;
      }

      final values = result.value!;
      if (values.isEmpty) {
        _onMessage(semTrajeto);
        return true;
      }

      await _plotTrajeto(values, request);
      return true;
    } finally {
      if (request == _request) loading = false;
    }
  }

  // ------------------------------------------------------------- tempo real

  /// Busca a localização atual em segundo plano, sem mexer no mapa. O app
  /// chama ao abrir a tela: o botão "Localização atual" abre na hora.
  Future<void> prefetchRealTime() async {
    if (_realTimeCache != null) return;
    final result = await _fetchRealTime();
    if (result.isSuccess) _cacheRealTime(result.value!);
  }

  /// Mostra a última localização de todos os representantes.
  ///
  /// Com cache (prefetch ou visita anterior) o mapa é desenhado na hora e
  /// atualizado quando a resposta nova chega.
  @action
  Future<bool> loadRealTime() async {
    final request = ++_request;
    _reset(TrajetoModo.tempoReal);

    final cached = _realTimeCache;
    final showedCache = cached != null && cached.isNotEmpty;
    if (showedCache) {
      atualizadoEm = _realTimeCacheAt;
      await _plotRealTime(cached, request, fit: true);
      if (request != _request) return false;
    }
    loading = true;

    try {
      final result = await _fetchRealTime();
      if (request != _request) return false;

      if (!result.isSuccess) {
        _onError(result.errorMessage!);
        return false;
      }

      final values = _cacheRealTime(result.value!);
      atualizadoEm = _realTimeCacheAt;
      if (values.isEmpty) {
        _stopAnimation();
        _pins.clear();
        runInAction(() {
          pontos.clear();
          markers = <Marker>{};
          titles = const [];
        });
        _onMessage(semLocalizacao);
        return true;
      }

      await _plotRealTime(values, request, fit: !showedCache);
      _syncTimer();
      return true;
    } finally {
      if (request == _request) loading = false;
    }
  }

  /// Atualiza as posições sem limpar o mapa nem mudar o zoom. Chamado pelo
  /// timer de [autoRefresh]; o app também pode chamar (ex.: puxar p/ baixo).
  @action
  Future<void> refreshRealTime() async {
    if (!isRealTime || loading || _realTimeInFlight != null) return;
    final request = _request;
    refreshing = true;
    try {
      final result = await _fetchRealTime();
      if (request != _request || !isRealTime) return;
      // Falha silenciosa: o mapa continua com a última posição conhecida.
      if (!result.isSuccess) return;
      final values = _cacheRealTime(result.value!);
      atualizadoEm = _realTimeCacheAt;
      await _plotRealTime(values, request, fit: false);
    } finally {
      refreshing = false;
    }
  }

  /// Botão "Localização atual": liga o tempo real ou volta ao trajeto filtrado.
  @action
  Future<void> toggleRealTime() async {
    if (isRealTime && filtro.isValid) {
      await load();
    } else {
      await loadRealTime();
    }
  }

  /// O mapa entrou na tela: liga a atualização automática (se no tempo real).
  void attachView() {
    _viewers++;
    _syncTimer();
  }

  /// O mapa saiu da tela: para de consultar a API.
  void detachView() {
    _viewers = math.max(0, _viewers - 1);
    _syncTimer();
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _stopAnimation();
  }

  void _syncTimer() {
    final interval = autoRefresh;
    final shouldRun = interval != null && _viewers > 0 && isRealTime;
    if (!shouldRun) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(interval, (_) => refreshRealTime());
  }

  /// Uma consulta por vez: prefetch, abertura e timer reaproveitam a mesma.
  Future<TrajetoResult<List<TrajetoPonto>>> _fetchRealTime() {
    final inFlight = _realTimeInFlight;
    if (inFlight != null) return inFlight;
    final future = _repository.fetchUltimasLocalizacoes();
    _realTimeInFlight = future;
    return future.whenComplete(() {
      if (identical(_realTimeInFlight, future)) _realTimeInFlight = null;
    });
  }

  /// Fica só a captura mais recente de cada representante.
  List<TrajetoPonto> _cacheRealTime(List<TrajetoPonto> values) {
    final latest = <String, TrajetoPonto>{};
    for (final ponto in values) {
      final key = _agentKey(ponto.codRepres);
      final current = latest[key];
      final a = current?.dataHoraCaptura;
      final b = ponto.dataHoraCaptura;
      if (current == null || (a != null && b != null && b.isAfter(a))) {
        latest[key] = ponto;
      }
    }
    _realTimeCache = latest.values.toList(growable: false);
    _realTimeCacheAt = _clock();
    return _realTimeCache!;
  }

  static String _agentKey(String code) {
    final trimmed = code.trim().replaceFirst(RegExp(r'^0+(?=.)'), '');
    return trimmed.isEmpty ? code : trimmed;
  }

  void _reset(TrajetoModo value) {
    _stopAnimation();
    _pins.clear();
    modo = value;
    selected = null;
    pontos.clear();
    resumo = TrajetoProcessado.vazio;
    markers = <Marker>{};
    polylines = <Polyline>{};
    titles = const [];
    _syncTimer();
  }

  // ---------------------------------------------------------------- desenho

  Future<void> _plotTrajeto(List<TrajetoPonto> values, int request) async {
    final processado = processador.processar(values);
    final icons = await Future.wait([
      markerFactory.start,
      markerFactory.end,
      markerFactory.point,
      markerFactory.stop,
    ]);
    if (request != _request) return;
    final startIcon = icons[0];
    final endIcon = icons[1];
    final pointIcon = icons[2];
    final stopIcon = icons[3];

    final limpos = processado.pontos;
    final inicio = processado.inicio!;
    final fim = processado.fim!;
    final total = limpos.length;
    final ordem = Map<TrajetoPonto, int>.identity();
    for (var i = 0; i < total; i++) {
      ordem[limpos[i]] = i + 1;
    }
    final paradaEm = Map<TrajetoPonto, TrajetoParada>.identity();
    for (final parada in processado.paradas) {
      paradaEm[parada.ponto] = parada;
    }

    final result = <Marker>{};

    if (total > 1) {
      result.add(_marker(
        inicio,
        id: 'trajeto_inicio',
        icon: startIcon,
        zIndex: 4,
        anchor: const Offset(0.5, 1),
        title: 'Início • ${_dateTime(inicio)}',
        snippet: _paradaSnippet(paradaEm[inicio]) ?? _coords(inicio),
      ));
    }
    result.add(_marker(
      fim,
      id: 'trajeto_fim',
      icon: endIcon,
      zIndex: 4,
      anchor: const Offset(0.5, 1),
      title: '${total > 1 ? 'Fim' : 'Posição'} • ${_dateTime(fim)}',
      snippet: _paradaSnippet(paradaEm[fim]) ?? _coords(fim),
    ));

    for (var i = 0; i < processado.paradas.length; i++) {
      final parada = processado.paradas[i];
      if (identical(parada.ponto, inicio) || identical(parada.ponto, fim)) {
        continue;
      }
      result.add(_marker(
        parada.ponto,
        id: 'trajeto_parada_$i',
        icon: stopIcon,
        zIndex: 3,
        anchor: const Offset(0.5, 0.5),
        title: 'Parada de ${TrajetoFormat.duration(parada.duracao)}',
        snippet:
            '${TrajetoFormat.clock(parada.inicio)} – ${TrajetoFormat.clock(parada.fim)}',
      ));
    }

    for (final ponto in processado.marcadores) {
      result.add(_marker(
        ponto,
        id: 'trajeto_ponto_${ordem[ponto]}',
        icon: pointIcon,
        zIndex: 1,
        anchor: const Offset(0.5, 0.5),
        title: _dateTime(ponto),
        snippet: 'Ponto ${ordem[ponto]} de $total • ${_coords(ponto)}',
      ));
    }

    runInAction(() {
      pontos.addAll(limpos);
      resumo = processado;
      markers = result;
      polylines = _polylines(processado);
      fitVersion++;
    });
  }

  /// Contorno branco + linha em degradê (clara no início, escura no fim) e
  /// trechos sem sinal tracejados em cinza.
  Set<Polyline> _polylines(TrajetoProcessado processado) {
    final total = processado.pontos.length;
    if (total < 2) return <Polyline>{};

    final ordem = Map<TrajetoPonto, int>.identity();
    for (var i = 0; i < total; i++) {
      ordem[processado.pontos[i]] = i;
    }
    final startColor = Color.lerp(Colors.white, lineColor, 0.55)!;
    final endColor = Color.lerp(lineColor, Colors.black, 0.45)!;
    const segmentos = 12;
    final porSegmento = math.max(2, (total / segmentos).ceil());

    final result = <Polyline>{};
    var n = 0;
    for (final trecho in processado.trechos) {
      final latLngs = [for (final p in trecho.pontos) _latLng(p)];
      if (trecho.semSinal) {
        // Tracejado montado com pedaços: `patterns` não funciona no Web.
        for (final dash in _dashes(latLngs.first, latLngs.last)) {
          result.add(Polyline(
            polylineId: PolylineId('trajeto_sem_sinal_${n++}'),
            points: dash,
            color: Colors.grey.shade600,
            width: 4,
            zIndex: 1,
          ));
        }
        continue;
      }

      result.add(Polyline(
        polylineId: PolylineId('trajeto_contorno_${n++}'),
        points: latLngs,
        color: Colors.white.withValues(alpha: 0.85),
        width: 8,
        zIndex: 0,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ));

      // Pedaços consecutivos compartilham o ponto da emenda (sem falhas).
      for (var a = 0; a < trecho.pontos.length - 1; a += porSegmento - 1) {
        final b = math.min(a + porSegmento, trecho.pontos.length);
        final meio = trecho.pontos[(a + b - 1) ~/ 2];
        final t = (ordem[meio] ?? 0) / (total - 1);
        result.add(Polyline(
          polylineId: PolylineId('trajeto_linha_${n++}'),
          points: latLngs.sublist(a, b),
          color: Color.lerp(startColor, endColor, t)!,
          width: 5,
          zIndex: 2,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ));
      }
    }
    return result;
  }

  /// Reta [a] -> [b] em traços (um a cada ~150 m, entre 6 e 40).
  static List<List<LatLng>> _dashes(LatLng a, LatLng b) {
    final metros = TrajetoProcessador.distanciaMetros(
      TrajetoPonto(codRepres: '', latitude: a.latitude, longitude: a.longitude),
      TrajetoPonto(codRepres: '', latitude: b.latitude, longitude: b.longitude),
    );
    final partes = (metros / 150).round().clamp(6, 40);
    LatLng at(double t) => LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
    return [
      for (var i = 0; i < partes; i++) [at(i / partes), at((i + 0.6) / partes)],
    ];
  }

  Future<void> _plotRealTime(
    List<TrajetoPonto> values,
    int request, {
    required bool fit,
  }) async {
    final icon = await markerFactory.realTime;
    List<BitmapDescriptor>? highlight;
    if (highlightDuration > Duration.zero) {
      try {
        highlight = await markerFactory.realTimeHighlight;
        if (highlight.isEmpty) highlight = null;
      } catch (_) {
        highlight = null; // sem destaque, o resto funciona
      }
    }
    if (request != _request) return;
    _realTimeIcon = icon;
    _highlightIcons = highlight;

    final now = _clock();
    final ms = _animationClock.elapsedMilliseconds;
    final pins = <String, _RealTimePin>{};
    for (final ponto in values) {
      final key = _agentKey(ponto.codRepres);
      final captured = ponto.dataHoraCaptura;
      final age = captured == null ? null : now.difference(captured);
      final name = ponto.nome?.trim();
      final label = name == null || name.isEmpty ? ponto.codRepres : name;
      final to = _latLng(ponto);

      final pin = _RealTimePin(
        key: key,
        ponto: ponto,
        label: label,
        title: captured == null ? label : '$label • ${_dateTime(ponto)}',
        snippet: age == null ? null : _age(age),
        stale: age != null && age > staleAfter,
        titleId: _titleIds.putIfAbsent(key, () => _titleIds.length),
        from: to,
        to: to,
      );
      final old = _pins[key];
      if (old != null) {
        // Continua de onde o pino está agora (pode estar no meio do deslize).
        final current = old.positionAt(ms, slideDuration);
        if (_distance(current, to) >= movedThreshold) {
          pin
            ..from = current
            ..startMs = ms
            ..highlightUntilMs = ms + highlightDuration.inMilliseconds;
        } else {
          pin
            ..from = old.from
            ..startMs = old.startMs
            ..highlightUntilMs = old.highlightUntilMs;
        }
      }
      pins[key] = pin;
    }
    _pins
      ..clear()
      ..addAll(pins);

    runInAction(() {
      pontos
        ..clear()
        ..addAll(values);
      _drawPins(ms);
      if (fit) fitVersion++;
    });
    _syncAnimation();
  }

  /// Monta pinos e títulos no instante [ms] da animação.
  void _drawPins(int ms) {
    final icon = _realTimeIcon;
    if (icon == null) return;
    final highlight = _highlightIcons;
    final result = <Marker>{};
    final newTitles = <FloatingMarkerTitleInfo>[];
    for (final pin in _pins.values) {
      final position = pin.positionAt(ms, slideDuration);
      final frame = highlight == null ? null : pin.frameAt(ms, highlight.length);
      result.add(_marker(
        pin.ponto,
        id: 'agora_${pin.key}',
        position: position,
        icon: frame == null ? icon : highlight![frame],
        // Quem acabou de andar fica por cima dos outros.
        zIndex: frame != null ? 3 : (pin.stale ? 1 : 2),
        anchor: frame == null
            ? const Offset(0.5, 1)
            : TrajetoMarkerFactory.highlightAnchor,
        alpha: pin.stale && frame == null ? 0.5 : 1,
        title: pin.title,
        snippet: pin.snippet,
      ));
      newTitles.add(FloatingMarkerTitleInfo(
        id: pin.titleId,
        title: pin.label,
        color: titleColor,
        latLng: ll.LatLng(position.latitude, position.longitude),
      ));
    }
    markers = result;
    titles = newTitles;
    _lastFrameKey = _frameKey(ms);
  }

  /// Muda só quando algum pino mudou de quadro (evita redesenhar à toa
  /// enquanto o destaque pulsa).
  String _frameKey(int ms) {
    final n = _highlightIcons?.length ?? 0;
    final b = StringBuffer();
    for (final pin in _pins.values) {
      if (pin.slidingAt(ms, slideDuration)) return 'slide@$ms';
      b
        ..write(pin.frameAt(ms, n) ?? '-')
        ..write(',');
    }
    return b.toString();
  }

  bool _animatingAt(int ms) => _pins.values.any((p) =>
      p.slidingAt(ms, slideDuration) || p.highlightUntilMs > ms);

  void _syncAnimation() {
    final ms = _animationClock.elapsedMilliseconds;
    if (!_animatingAt(ms)) {
      _stopAnimation();
      return;
    }
    _animation ??= Timer.periodic(_frame, (_) => _tick());
  }

  void _tick() {
    final ms = _animationClock.elapsedMilliseconds;
    final animating = _animatingAt(ms);
    // Último quadro (pino no destino, sem onda) é sempre desenhado.
    if (_frameKey(ms) != _lastFrameKey) runInAction(() => _drawPins(ms));
    if (!animating) _stopAnimation();
  }

  void _stopAnimation() {
    _animation?.cancel();
    _animation = null;
  }

  static double _distance(LatLng a, LatLng b) => const ll.Distance()
      .as(ll.LengthUnit.Meter, ll.LatLng(a.latitude, a.longitude),
          ll.LatLng(b.latitude, b.longitude));

  Marker _marker(
    TrajetoPonto ponto, {
    required String id,
    required BitmapDescriptor icon,
    required int zIndex,
    required Offset anchor,
    required String title,
    String? snippet,
    double alpha = 1,
    LatLng? position,
  }) {
    return Marker(
      markerId: MarkerId(id),
      position: position ?? _latLng(ponto),
      icon: icon,
      anchor: anchor,
      alpha: alpha,
      zIndexInt: zIndex,
      infoWindow: InfoWindow(title: title, snippet: snippet),
      onTap: () => select(ponto),
    );
  }

  static LatLng _latLng(TrajetoPonto p) => LatLng(p.latitude, p.longitude);

  static String _dateTime(TrajetoPonto p) {
    final date = p.dataHoraCaptura;
    return date == null ? '' : TrajetoFormat.dateTime(date);
  }

  static String _coords(TrajetoPonto p) =>
      'Lat ${p.latitude.toStringAsFixed(6)}, Lon ${p.longitude.toStringAsFixed(6)}';

  static String? _paradaSnippet(TrajetoParada? parada) {
    if (parada == null) return null;
    return 'Parado ${TrajetoFormat.duration(parada.duracao)} '
        '(${TrajetoFormat.clock(parada.inicio)} – ${TrajetoFormat.clock(parada.fim)})';
  }

  static String _age(Duration age) {
    if (age.inMinutes < 1) return 'Atualizado agora';
    return 'Atualizado há ${TrajetoFormat.duration(age)}';
  }
}

/// Pino de um representante no tempo real, com o deslize e o destaque.
class _RealTimePin {
  _RealTimePin({
    required this.key,
    required this.ponto,
    required this.label,
    required this.title,
    required this.snippet,
    required this.stale,
    required this.titleId,
    required this.from,
    required this.to,
  });

  final String key;
  final TrajetoPonto ponto;
  final String label;
  final String title;
  final String? snippet;
  final bool stale;
  final int titleId;

  LatLng from;
  final LatLng to;

  /// Início do deslize/destaque no relógio da animação (ms). "Nunca" é um
  /// literal negativo: `-1 << 30` vira positivo no Web (shift de 32 bits
  /// sem sinal no JS) e deixava todos os pinos pulsando.
  static const int _never = -1000000000;
  int startMs = _never;
  int highlightUntilMs = _never;

  bool slidingAt(int ms, Duration slide) =>
      slide > Duration.zero && ms - startMs < slide.inMilliseconds;

  LatLng positionAt(int ms, Duration slide) {
    if (!slidingAt(ms, slide)) return to;
    final t = ((ms - startMs) / slide.inMilliseconds).clamp(0.0, 1.0);
    final e = 1 - math.pow(1 - t, 3).toDouble(); // desacelera no fim
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * e,
      from.longitude + (to.longitude - from.longitude) * e,
    );
  }

  /// Quadro da onda no instante [ms], ou `null` sem destaque.
  int? frameAt(int ms, int frames) {
    if (frames == 0 || ms >= highlightUntilMs) return null;
    final elapsed = ms - startMs;
    final pulse = TrajetoStoreBase._pulse.inMilliseconds;
    return (elapsed % pulse) * frames ~/ pulse;
  }
}
