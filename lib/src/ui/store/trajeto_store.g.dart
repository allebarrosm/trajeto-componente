// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trajeto_store.dart';

// **************************************************************************
// StoreGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names, unnecessary_brace_in_string_interps, unnecessary_lambdas, prefer_expression_function_bodies, lines_longer_than_80_chars, avoid_as, avoid_annotating_with_dynamic, no_leading_underscores_for_local_identifiers

mixin _$TrajetoStore on TrajetoStoreBase, Store {
  Computed<bool>? _$isRealTimeComputed;

  @override
  bool get isRealTime =>
      (_$isRealTimeComputed ??= Computed<bool>(() => super.isRealTime,
              name: 'TrajetoStoreBase.isRealTime'))
          .value;
  Computed<LatLng?>? _$streetViewCoordComputed;

  @override
  LatLng? get streetViewCoord => (_$streetViewCoordComputed ??=
          Computed<LatLng?>(() => super.streetViewCoord,
              name: 'TrajetoStoreBase.streetViewCoord'))
      .value;

  late final _$filtroAtom =
      Atom(name: 'TrajetoStoreBase.filtro', context: context);

  @override
  TrajetoFiltro get filtro {
    _$filtroAtom.reportRead();
    return super.filtro;
  }

  @override
  set filtro(TrajetoFiltro value) {
    _$filtroAtom.reportWrite(value, super.filtro, () {
      super.filtro = value;
    });
  }

  late final _$modoAtom = Atom(name: 'TrajetoStoreBase.modo', context: context);

  @override
  TrajetoModo get modo {
    _$modoAtom.reportRead();
    return super.modo;
  }

  @override
  set modo(TrajetoModo value) {
    _$modoAtom.reportWrite(value, super.modo, () {
      super.modo = value;
    });
  }

  late final _$loadingAtom =
      Atom(name: 'TrajetoStoreBase.loading', context: context);

  @override
  bool get loading {
    _$loadingAtom.reportRead();
    return super.loading;
  }

  @override
  set loading(bool value) {
    _$loadingAtom.reportWrite(value, super.loading, () {
      super.loading = value;
    });
  }

  late final _$refreshingAtom =
      Atom(name: 'TrajetoStoreBase.refreshing', context: context);

  @override
  bool get refreshing {
    _$refreshingAtom.reportRead();
    return super.refreshing;
  }

  @override
  set refreshing(bool value) {
    _$refreshingAtom.reportWrite(value, super.refreshing, () {
      super.refreshing = value;
    });
  }

  late final _$pontosAtom =
      Atom(name: 'TrajetoStoreBase.pontos', context: context);

  @override
  ObservableList<TrajetoPonto> get pontos {
    _$pontosAtom.reportRead();
    return super.pontos;
  }

  @override
  set pontos(ObservableList<TrajetoPonto> value) {
    _$pontosAtom.reportWrite(value, super.pontos, () {
      super.pontos = value;
    });
  }

  late final _$resumoAtom =
      Atom(name: 'TrajetoStoreBase.resumo', context: context);

  @override
  TrajetoProcessado get resumo {
    _$resumoAtom.reportRead();
    return super.resumo;
  }

  @override
  set resumo(TrajetoProcessado value) {
    _$resumoAtom.reportWrite(value, super.resumo, () {
      super.resumo = value;
    });
  }

  late final _$atualizadoEmAtom =
      Atom(name: 'TrajetoStoreBase.atualizadoEm', context: context);

  @override
  DateTime? get atualizadoEm {
    _$atualizadoEmAtom.reportRead();
    return super.atualizadoEm;
  }

  @override
  set atualizadoEm(DateTime? value) {
    _$atualizadoEmAtom.reportWrite(value, super.atualizadoEm, () {
      super.atualizadoEm = value;
    });
  }

  late final _$markersAtom =
      Atom(name: 'TrajetoStoreBase.markers', context: context);

  @override
  Set<Marker> get markers {
    _$markersAtom.reportRead();
    return super.markers;
  }

  @override
  set markers(Set<Marker> value) {
    _$markersAtom.reportWrite(value, super.markers, () {
      super.markers = value;
    });
  }

  late final _$polylinesAtom =
      Atom(name: 'TrajetoStoreBase.polylines', context: context);

  @override
  Set<Polyline> get polylines {
    _$polylinesAtom.reportRead();
    return super.polylines;
  }

  @override
  set polylines(Set<Polyline> value) {
    _$polylinesAtom.reportWrite(value, super.polylines, () {
      super.polylines = value;
    });
  }

  late final _$titlesAtom =
      Atom(name: 'TrajetoStoreBase.titles', context: context);

  @override
  List<FloatingMarkerTitleInfo> get titles {
    _$titlesAtom.reportRead();
    return super.titles;
  }

  @override
  set titles(List<FloatingMarkerTitleInfo> value) {
    _$titlesAtom.reportWrite(value, super.titles, () {
      super.titles = value;
    });
  }

  late final _$selectedAtom =
      Atom(name: 'TrajetoStoreBase.selected', context: context);

  @override
  TrajetoPonto? get selected {
    _$selectedAtom.reportRead();
    return super.selected;
  }

  @override
  set selected(TrajetoPonto? value) {
    _$selectedAtom.reportWrite(value, super.selected, () {
      super.selected = value;
    });
  }

  late final _$fitVersionAtom =
      Atom(name: 'TrajetoStoreBase.fitVersion', context: context);

  @override
  int get fitVersion {
    _$fitVersionAtom.reportRead();
    return super.fitVersion;
  }

  @override
  set fitVersion(int value) {
    _$fitVersionAtom.reportWrite(value, super.fitVersion, () {
      super.fitVersion = value;
    });
  }

  late final _$loadAsyncAction =
      AsyncAction('TrajetoStoreBase.load', context: context);

  @override
  Future<bool> load([TrajetoFiltro? value]) {
    return _$loadAsyncAction.run(() => super.load(value));
  }

  late final _$loadRealTimeAsyncAction =
      AsyncAction('TrajetoStoreBase.loadRealTime', context: context);

  @override
  Future<bool> loadRealTime() {
    return _$loadRealTimeAsyncAction.run(() => super.loadRealTime());
  }

  late final _$refreshRealTimeAsyncAction =
      AsyncAction('TrajetoStoreBase.refreshRealTime', context: context);

  @override
  Future<void> refreshRealTime() {
    return _$refreshRealTimeAsyncAction.run(() => super.refreshRealTime());
  }

  late final _$toggleRealTimeAsyncAction =
      AsyncAction('TrajetoStoreBase.toggleRealTime', context: context);

  @override
  Future<void> toggleRealTime() {
    return _$toggleRealTimeAsyncAction.run(() => super.toggleRealTime());
  }

  late final _$TrajetoStoreBaseActionController =
      ActionController(name: 'TrajetoStoreBase', context: context);

  @override
  void setFiltro(TrajetoFiltro value) {
    final _$actionInfo = _$TrajetoStoreBaseActionController.startAction(
        name: 'TrajetoStoreBase.setFiltro');
    try {
      return super.setFiltro(value);
    } finally {
      _$TrajetoStoreBaseActionController.endAction(_$actionInfo);
    }
  }

  @override
  void select(TrajetoPonto? ponto) {
    final _$actionInfo = _$TrajetoStoreBaseActionController.startAction(
        name: 'TrajetoStoreBase.select');
    try {
      return super.select(ponto);
    } finally {
      _$TrajetoStoreBaseActionController.endAction(_$actionInfo);
    }
  }

  @override
  void clearSelection() {
    final _$actionInfo = _$TrajetoStoreBaseActionController.startAction(
        name: 'TrajetoStoreBase.clearSelection');
    try {
      return super.clearSelection();
    } finally {
      _$TrajetoStoreBaseActionController.endAction(_$actionInfo);
    }
  }

  @override
  String toString() {
    return '''
filtro: ${filtro},
modo: ${modo},
loading: ${loading},
refreshing: ${refreshing},
pontos: ${pontos},
resumo: ${resumo},
atualizadoEm: ${atualizadoEm},
markers: ${markers},
polylines: ${polylines},
titles: ${titles},
selected: ${selected},
fitVersion: ${fitVersion},
isRealTime: ${isRealTime},
streetViewCoord: ${streetViewCoord}
    ''';
  }
}
