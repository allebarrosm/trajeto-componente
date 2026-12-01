import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:trajeto/trajeto.dart';

import '../support/fake_api.dart';

/// Ícones sem ler asset (o teste não tem `rootBundle` do pacote carregado).
class _FakeIcons extends TrajetoMarkerFactory {
  @override
  Future<BitmapDescriptor> get start async => BitmapDescriptor.defaultMarker;
  @override
  Future<BitmapDescriptor> get end async => BitmapDescriptor.defaultMarker;
  @override
  Future<BitmapDescriptor> get point async => BitmapDescriptor.defaultMarker;
  @override
  Future<BitmapDescriptor> get realTime async =>
      BitmapDescriptor.defaultMarker;
}

void main() {
  late FakeTrajetoApi api;
  late List<String> errors;
  late List<String> messages;
  late TrajetoStore store;

  final filtro = TrajetoFiltro(agentCode: '849', date: DateTime(2026, 11, 30));

  setUp(() {
    api = FakeTrajetoApi();
    errors = [];
    messages = [];
    store = TrajetoStore(
      repository: TrajetoRepository(api),
      markerFactory: _FakeIcons(),
      onError: errors.add,
      onMessage: messages.add,
    );
  });

  test('plota todos os pontos e a linha passa por todos', () async {
    // Os apps antigos pulavam o penúltimo ponto (`i < length - 2`).
    api.trajeto = [for (var i = 0; i < 5; i++) ponto(i, '0$i:00:00')];

    expect(await store.load(filtro), isTrue);

    expect(store.modo, TrajetoModo.trajeto);
    expect(store.markers, hasLength(5));
    expect(store.polylines.single.points, hasLength(5));
    expect(store.fitVersion, 1);
    expect(store.loading, isFalse);
  });

  test('um ponto só: um marcador e nenhuma linha', () async {
    api.trajeto = [ponto(1, '08:00:00')];
    await store.load(filtro);
    expect(store.markers, hasLength(1));
    expect(store.polylines, isEmpty);
  });

  test('sem pontos avisa o usuário', () async {
    await store.load(filtro);
    expect(messages, [TrajetoStoreBase.semTrajeto]);
    expect(store.markers, isEmpty);
  });

  test('filtro incompleto mostra erro e não consulta', () async {
    expect(await store.load(const TrajetoFiltro(agentCode: '1')), isFalse);
    expect(errors, isNotEmpty);
    expect(api.trajetoCalls, 0);
  });

  test('tocar no marcador seleciona o ponto para o Street View', () async {
    api.trajeto = [ponto(1, '08:00:00'), ponto(2, '09:00:00')];
    await store.load(filtro);
    store.markers.first.onTap!();
    expect(store.streetViewCoord, isNotNull);
  });

  test('tempo real: um pino e um título por representante', () async {
    api.ultimas = [
      ponto(1, '08:00:00', cod: '1', nome: 'Ana'),
      ponto(2, '08:00:00', cod: '2', nome: 'Bia'),
    ];
    await store.toggleRealTime();

    expect(store.isRealTime, isTrue);
    expect(store.markers, hasLength(2));
    expect(store.polylines, isEmpty);
    expect(store.titles.map((t) => t.title), ['Ana', 'Bia']);
    expect(store.titles.map((t) => t.id).toSet(), hasLength(2));
  });

  test('desligar tempo real volta ao trajeto filtrado', () async {
    api.trajeto = [ponto(1, '08:00:00'), ponto(2, '09:00:00')];
    api.ultimas = [ponto(9, '08:00:00', cod: '9', nome: 'Cris')];
    await store.load(filtro);
    await store.toggleRealTime();
    await store.toggleRealTime();

    expect(store.modo, TrajetoModo.trajeto);
    expect(store.titles, isEmpty);
    expect(store.markers, hasLength(2));
  });

  test('resposta antiga não sobrescreve a mais nova', () async {
    api.trajeto = [ponto(1, '08:00:00'), ponto(2, '09:00:00')];
    api.gate = Completer<void>();
    final slow = store.load(filtro);

    api.ultimas = [ponto(9, '08:00:00', cod: '9', nome: 'Cris')];
    await store.loadRealTime();
    api.gate!.complete();
    expect(await slow, isFalse);

    expect(store.isRealTime, isTrue);
    expect(store.markers, hasLength(1));
  });
}
