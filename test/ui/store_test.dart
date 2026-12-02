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
  Future<BitmapDescriptor> get realTime async => BitmapDescriptor.defaultMarker;
  @override
  Future<BitmapDescriptor> get stop async => BitmapDescriptor.defaultMarker;
  @override
  Future<List<BitmapDescriptor>> get realTimeHighlight async => [
        for (var i = 0; i < 4; i++)
          BitmapDescriptor.defaultMarkerWithHue(i * 30.0),
      ];
}

/// Ponto [i] numa reta para leste, 500 m e 1 min de distância entre eles.
Map<String, dynamic> andando(int i, {String cod = '849'}) => ponto(
      i,
      '08:${i.toString().padLeft(2, '0')}:00',
      lat: -23.5,
      lon: -46.6 + i * 0.005,
      cod: cod,
    );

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
      preloadIcons: false,
    );
  });

  tearDown(() => store.dispose());

  List<LatLng> linha() {
    final partes = store.polylines
        .where((p) => p.polylineId.value.startsWith('trajeto_linha_'))
        .toList()
      ..sort((a, b) => int.parse(a.polylineId.value.split('_').last)
          .compareTo(int.parse(b.polylineId.value.split('_').last)));
    final result = <LatLng>[];
    for (final parte in partes) {
      result.addAll(result.isEmpty ? parte.points : parte.points.skip(1));
    }
    return result;
  }

  test('a linha passa por todos os pontos; início e fim têm marcador',
      () async {
    // Os apps antigos pulavam o penúltimo ponto (`i < length - 2`).
    api.trajeto = [for (var i = 0; i < 5; i++) andando(i)];

    expect(await store.load(filtro), isTrue);

    expect(store.modo, TrajetoModo.trajeto);
    expect(linha(), hasLength(5));
    final ids = store.markers.map((m) => m.markerId.value).toSet();
    expect(ids, containsAll(['trajeto_inicio', 'trajeto_fim']));
    // Pontos a 500 m: todos os intermediários ganham marcador.
    expect(store.markers, hasLength(5));
    expect(store.fitVersion, 1);
    expect(store.loading, isFalse);
  });

  test('linha em degradê: escurece do início para o fim', () async {
    api.trajeto = [for (var i = 0; i < 40; i++) andando(i)];
    await store.load(filtro);
    final partes = store.polylines
        .where((p) => p.polylineId.value.startsWith('trajeto_linha_'))
        .toList();
    expect(partes.length, greaterThan(5));
    expect(partes.map((p) => p.color).toSet().length, greaterThan(5));
    expect(linha(), hasLength(40));
    expect(store.polylines.any((p) => p.polylineId.value.contains('contorno')),
        isTrue);
  });

  test('representante parado vira um marcador de parada, não uma bola',
      () async {
    api.trajeto = [
      andando(0),
      for (var m = 1; m <= 30; m++)
        ponto(100 + m, '08:${m.toString().padLeft(2, '0')}:00',
            lat: -23.5 + (m % 3) * 0.0001, lon: -46.595),
      ponto(200, '08:40:00', lat: -23.5, lon: -46.58),
    ];
    await store.load(filtro);

    expect(store.resumo.paradas, hasLength(1));
    expect(
      store.markers.where((m) => m.markerId.value.startsWith('trajeto_parada')),
      hasLength(1),
    );
    expect(store.markers.length, lessThan(6));
  });

  test('sem sinal: trecho tracejado separado', () async {
    api.trajeto = [
      andando(0),
      andando(1),
      ponto(9, '09:30:00', lat: -23.5, lon: -46.5),
      ponto(10, '09:31:00', lat: -23.5, lon: -46.495),
    ];
    await store.load(filtro);
    final gap = store.polylines
        .where((p) => p.polylineId.value.startsWith('trajeto_sem_sinal'));
    // Tracejado em pedaços (funciona também no Web).
    expect(gap.length, greaterThanOrEqualTo(6));
    expect(gap.every((p) => p.points.length == 2), isTrue);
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
    api.trajeto = [andando(1), andando(2)];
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
    api.trajeto = [andando(1), andando(2)];
    api.ultimas = [ponto(9, '08:00:00', cod: '9', nome: 'Cris')];
    await store.load(filtro);
    await store.toggleRealTime();
    await store.toggleRealTime();

    expect(store.modo, TrajetoModo.trajeto);
    expect(store.titles, isEmpty);
    expect(store.markers, hasLength(2));
  });

  test('resposta antiga não sobrescreve a mais nova', () async {
    api.trajeto = [andando(1), andando(2)];
    api.gate = Completer<void>();
    final slow = store.load(filtro);

    api.ultimas = [ponto(9, '08:00:00', cod: '9', nome: 'Cris')];
    await store.loadRealTime();
    api.gate!.complete();
    expect(await slow, isFalse);

    expect(store.isRealTime, isTrue);
    expect(store.markers, hasLength(1));
  });

  group('tempo real', () {
    test('um pino por representante (fica a captura mais recente)', () async {
      api.ultimas = [
        ponto(1, '08:00:00', cod: '0000000001', nome: 'Ana'),
        ponto(2, '09:00:00', cod: '1', nome: 'Ana', lon: '-46,7'),
      ];
      await store.loadRealTime();
      expect(store.markers, hasLength(1));
      expect(store.markers.single.position.longitude, -46.7);
    });

    test('prefetch: abrir o tempo real desenha na hora, sem esperar a API',
        () async {
      api.ultimas = [ponto(1, '08:00:00', cod: '1', nome: 'Ana')];
      await store.prefetchRealTime();
      expect(api.ultimaCalls, 1);
      expect(store.markers, isEmpty); // prefetch não mexe no mapa

      api.ultimaGate = Completer<void>();
      final abrindo = store.loadRealTime();
      await Future<void>.delayed(Duration.zero);
      expect(store.markers, hasLength(1)); // do cache
      expect(store.fitVersion, 1);

      api.ultimaGate!.complete();
      await abrindo;
      expect(store.fitVersion, 1); // não reenquadra ao chegar a resposta
    });

    test('consultas simultâneas viram uma só', () async {
      api.ultimas = [ponto(1, '08:00:00', cod: '1')];
      api.ultimaGate = Completer<void>();
      final a = store.prefetchRealTime();
      final b = store.loadRealTime();
      api.ultimaGate!.complete();
      await Future.wait([a, b]);
      expect(api.ultimaCalls, 1);
      expect(store.markers, hasLength(1));
    });

    test('atualização move o pino (mesmo id) sem reenquadrar', () async {
      api.ultimas = [ponto(1, '08:00:00', cod: '1', nome: 'Ana')];
      await store.loadRealTime();
      final id = store.markers.single.markerId;
      final titleId = store.titles.single.id;

      api.ultimas = [
        ponto(1, '08:01:00', cod: '1', nome: 'Ana', lat: '-23,6'),
      ];
      await store.refreshRealTime();

      expect(store.markers.single.markerId, id);
      expect(store.titles.single.id, titleId);
      expect(store.fitVersion, 1);
      expect(store.refreshing, isFalse);

      // Desliza até a posição nova.
      await Future<void>.delayed(
          store.slideDuration + const Duration(milliseconds: 150));
      expect(store.markers.single.position.latitude, closeTo(-23.6, 1e-9));
      expect(store.titles.single.latLng.latitude, closeTo(-23.6, 1e-9));
    });

    group('mudança de posição', () {
      setUp(() {
        store = TrajetoStore(
          repository: TrajetoRepository(api),
          markerFactory: _FakeIcons(),
          preloadIcons: false,
          slideDuration: const Duration(milliseconds: 400),
          highlightDuration: const Duration(milliseconds: 900),
        );
      });

      Marker pino() => store.markers.single;

      test('o pino desliza (não pula) e termina na posição nova', () async {
        api.ultimas = [ponto(1, '08:00:00', cod: '1', lat: '-23,5')];
        await store.loadRealTime();
        api.ultimas = [ponto(1, '08:01:00', cod: '1', lat: '-23,6')];
        await store.refreshRealTime();

        expect(pino().position.latitude, closeTo(-23.5, 1e-6));
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final meio = pino().position.latitude;
        expect(meio, lessThan(-23.5));
        expect(meio, greaterThan(-23.6));

        await Future<void>.delayed(const Duration(milliseconds: 350));
        expect(pino().position.latitude, closeTo(-23.6, 1e-9));
      });

      test('quem mudou de lugar pulsa por um tempo e depois volta ao normal',
          () async {
        api.ultimas = [
          ponto(1, '08:00:00', cod: '1', lat: '-23,5'),
          ponto(2, '08:00:00', cod: '2', lat: '-23,7'),
        ];
        await store.loadRealTime();
        // Primeira plotagem: ninguém pulsa.
        expect(store.markers.map((m) => m.zIndexInt), everyElement(isNot(3)));

        api.ultimas = [
          ponto(1, '08:01:00', cod: '1', lat: '-23,6'),
          ponto(2, '08:01:00', cod: '2', lat: '-23,7'), // parado
        ];
        await store.refreshRealTime();
        Marker de(String cod) =>
            store.markers.singleWhere((m) => m.markerId.value == 'agora_$cod');
        expect(de('1').zIndexInt, 3);
        expect(de('1').anchor, TrajetoMarkerFactory.highlightAnchor);
        expect(de('2').zIndexInt, isNot(3));
        expect(de('2').anchor, const Offset(0.5, 1));

        await Future<void>.delayed(const Duration(milliseconds: 1100));
        expect(de('1').zIndexInt, isNot(3));
        expect(de('1').anchor, const Offset(0.5, 1));
      });

      test('ruído de poucos metros não anima', () async {
        api.ultimas = [ponto(1, '08:00:00', cod: '1', lat: '-23,5')];
        await store.loadRealTime();
        api.ultimas = [ponto(1, '08:01:00', cod: '1', lat: '-23,50001')];
        await store.refreshRealTime();
        expect(pino().zIndexInt, isNot(3));
        expect(pino().anchor, const Offset(0.5, 1));
        expect(pino().position.latitude, closeTo(-23.50001, 1e-9));
      });

      test('sair do tempo real para a animação', () async {
        api.ultimas = [ponto(1, '08:00:00', cod: '1', lat: '-23,5')];
        await store.loadRealTime();
        api.ultimas = [ponto(1, '08:01:00', cod: '1', lat: '-23,6')];
        await store.refreshRealTime();
        api.trajeto = [andando(0), andando(1)];
        store.setFiltro(filtro);
        await store.load();
        final antes = store.markers;
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(store.markers, same(antes));
        expect(
            store.markers.any((m) => m.markerId.value.startsWith('agora_')),
            isFalse);
      });
    });

    test('falha na atualização mantém as posições na tela', () async {
      api.ultimas = [ponto(1, '08:00:00', cod: '1')];
      await store.loadRealTime();
      api.failUltima = true;
      await store.refreshRealTime();
      expect(store.markers, hasLength(1));
      expect(errors, isEmpty);
    });

    test('localização antiga fica apagada', () async {
      final relogio = DateTime(2026, 11, 30, 12);
      store = TrajetoStore(
        repository: TrajetoRepository(api),
        markerFactory: _FakeIcons(),
        preloadIcons: false,
        clock: () => relogio,
      );
      api.ultimas = [
        ponto(1, '11:55:00', cod: '1'),
        ponto(2, '09:00:00', cod: '2'),
      ];
      await store.loadRealTime();
      final alpha = {
        for (final m in store.markers) m.markerId.value: m.alpha,
      };
      expect(alpha, {'agora_1': 1.0, 'agora_2': 0.5});
    });

    test('timer só roda com o mapa na tela e no tempo real', () async {
      store = TrajetoStore(
        repository: TrajetoRepository(api),
        markerFactory: _FakeIcons(),
        preloadIcons: false,
        autoRefresh: const Duration(milliseconds: 20),
      );
      api.ultimas = [ponto(1, '08:00:00', cod: '1')];
      await store.loadRealTime();
      final calls = api.ultimaCalls;

      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(api.ultimaCalls, calls); // sem tela: não consulta

      store.attachView();
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(api.ultimaCalls, greaterThan(calls));

      store.detachView();
      final parado = api.ultimaCalls;
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(api.ultimaCalls, parado);
    });
  });
}
