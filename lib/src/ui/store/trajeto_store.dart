import 'package:flutter/material.dart' show Color, Colors, Offset;
import 'package:flutter_floating_map_marker_titles_core/model/floating_marker_title_info.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:mobx/mobx.dart';

import '../../core/trajeto_filtro.dart';
import '../../core/trajeto_format.dart';
import '../../core/trajeto_ponto.dart';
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
    void Function(String message)? onError,
    void Function(String message)? onMessage,
    this.lineColor = Colors.blue,
    this.titleColor = const Color.fromARGB(255, 7, 66, 154),
  })  : _repository = repository,
        markerFactory = markerFactory ?? TrajetoMarkerFactory(),
        _onError = onError ?? ((_) {}),
        _onMessage = onMessage ?? ((_) {});

  final TrajetoRepository _repository;
  final TrajetoMarkerFactory markerFactory;
  final void Function(String message) _onError;
  final void Function(String message) _onMessage;
  final Color lineColor;
  final Color titleColor;

  static const PolylineId polylineId = PolylineId('trajeto');

  /// Mensagens mostradas ao usuário (públicas para teste e para o app).
  static const String semTrajeto =
      'Representante sem trajeto nesse intervalo...';
  static const String semLocalizacao =
      'Nenhuma localização atual de representantes encontrada...';

  int _request = 0;

  @observable
  TrajetoFiltro filtro = const TrajetoFiltro();

  @observable
  TrajetoModo modo = TrajetoModo.vazio;

  @observable
  bool loading = false;

  @observable
  ObservableList<TrajetoPonto> pontos = ObservableList<TrajetoPonto>();

  @observable
  Set<Marker> markers = <Marker>{};

  @observable
  Set<Polyline> polylines = <Polyline>{};

  @observable
  List<FloatingMarkerTitleInfo> titles = const [];

  @observable
  TrajetoPonto? selected;

  /// Incrementa sempre que um novo conjunto é plotado: o widget enquadra o
  /// mapa ao ver a mudança (antes eram `toZoom`/`isChange`/`updateLocalization`).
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

  /// Mostra a última localização de todos os representantes.
  @action
  Future<bool> loadRealTime() async {
    final request = ++_request;
    _reset(TrajetoModo.tempoReal);
    loading = true;

    try {
      final result = await _repository.fetchUltimasLocalizacoes();
      if (request != _request) return false;

      if (!result.isSuccess) {
        _onError(result.errorMessage!);
        return false;
      }

      final values = result.value!;
      if (values.isEmpty) {
        _onMessage(semLocalizacao);
        return true;
      }

      await _plotRealTime(values, request);
      return true;
    } finally {
      if (request == _request) loading = false;
    }
  }

  /// Botão "Localização atual": liga o tempo real ou volta ao trajeto filtrado.
  @action
  Future<void> toggleRealTime() async {
    // Tempo real ligado e sem filtro de trajeto: recarrega as posições.
    if (isRealTime && filtro.isValid) {
      await load();
    } else {
      await loadRealTime();
    }
  }

  void _reset(TrajetoModo value) {
    modo = value;
    selected = null;
    pontos.clear();
    markers = <Marker>{};
    polylines = <Polyline>{};
    titles = const [];
  }

  Future<void> _plotTrajeto(List<TrajetoPonto> values, int request) async {
    final startIcon = await markerFactory.start;
    final endIcon = await markerFactory.end;
    final pointIcon = await markerFactory.point;
    if (request != _request) return;

    final result = <Marker>{};
    final last = values.length - 1;
    for (var i = 0; i < values.length; i++) {
      final ponto = values[i];
      // Com um ponto só ele é o "fim" (onde o representante está).
      final icon = i == last ? endIcon : (i == 0 ? startIcon : pointIcon);
      final isEndpoint = i == 0 || i == last;
      result.add(_marker(
        ponto,
        id: 'trajeto_${i}_${ponto.key}',
        icon: icon,
        zIndex: isEndpoint ? 2 : 1,
        anchor: isEndpoint ? const Offset(0.5, 1) : const Offset(0.5, 0.5),
      ));
    }

    runInAction(() {
      pontos.addAll(values);
      markers = result;
      polylines = values.length < 2
          ? <Polyline>{}
          : {
              Polyline(
                polylineId: polylineId,
                color: lineColor,
                width: 5,
                points: [
                  for (final ponto in values)
                    LatLng(ponto.latitude, ponto.longitude),
                ],
              ),
            };
      fitVersion++;
    });
  }

  Future<void> _plotRealTime(List<TrajetoPonto> values, int request) async {
    final icon = await markerFactory.realTime;
    if (request != _request) return;

    final result = <Marker>{};
    final newTitles = <FloatingMarkerTitleInfo>[];
    for (var i = 0; i < values.length; i++) {
      final ponto = values[i];
      result.add(_marker(
        ponto,
        id: 'agora_${ponto.codRepres}_$i',
        icon: icon,
        zIndex: 1,
        anchor: const Offset(0.5, 1),
        withCoordinates: false,
      ));
      final name = ponto.nome?.trim();
      newTitles.add(FloatingMarkerTitleInfo(
        // Determinístico (antes `Random().nextInt`, que podia colidir).
        id: i,
        title: name == null || name.isEmpty ? ponto.codRepres : name,
        color: titleColor,
        latLng: ll.LatLng(ponto.latitude, ponto.longitude),
      ));
    }

    runInAction(() {
      pontos.addAll(values);
      markers = result;
      titles = newTitles;
      fitVersion++;
    });
  }

  Marker _marker(
    TrajetoPonto ponto, {
    required String id,
    required BitmapDescriptor icon,
    required int zIndex,
    required Offset anchor,
    bool withCoordinates = true,
  }) {
    final date = ponto.dataHoraCaptura;
    final title = [
      if (!withCoordinates && (ponto.nome?.isNotEmpty ?? false)) ponto.nome!,
      if (date != null) TrajetoFormat.dateTime(date),
    ].join(' • ');
    return Marker(
      markerId: MarkerId(id),
      position: LatLng(ponto.latitude, ponto.longitude),
      icon: icon,
      anchor: anchor,
      zIndexInt: zIndex,
      infoWindow: InfoWindow(
        title: title.isEmpty ? null : title,
        snippet: withCoordinates
            ? 'Latitude: ${ponto.latitude}, Longitude: ${ponto.longitude}'
            : null,
      ),
      onTap: () => select(ponto),
    );
  }
}
