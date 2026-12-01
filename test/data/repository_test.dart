import 'package:flutter_test/flutter_test.dart';
import 'package:trajeto/trajeto.dart';

import '../support/fake_api.dart';

void main() {
  final filtro = TrajetoFiltro(agentCode: '849', date: DateTime(2026, 11, 30));

  test('ordena por captura e ignora pontos inválidos', () async {
    final api = FakeTrajetoApi(trajeto: [
      ponto(2, '10:00:00'),
      ponto(1, '08:00:00'),
      ponto(3, '09:00:00', lat: '0', lon: '0'),
    ]);
    final result = await TrajetoRepository(api).fetchTrajeto(filtro);

    expect(result.isSuccess, isTrue);
    expect(result.value!.map((p) => p.id), [1, 2]);
    expect(api.lastTrajetoParams!['codRepres'], '0000000849');
  });

  test('filtro inválido não chama a API', () async {
    final api = FakeTrajetoApi();
    final result =
        await TrajetoRepository(api).fetchTrajeto(const TrajetoFiltro());
    expect(result.isSuccess, isFalse);
    expect(api.trajetoCalls, 0);
  });

  test('erro da API e corpo inválido viram erro, não exceção', () async {
    final failing = await TrajetoRepository(FakeTrajetoApi(failTrajeto: true))
        .fetchTrajeto(filtro);
    expect(failing.errorMessage, 'falhou');

    final invalid = await TrajetoRepository(FakeTrajetoApi(rawTrajeto: '{x'))
        .fetchTrajeto(filtro);
    expect(invalid.isSuccess, isFalse);

    final empty = await TrajetoRepository(FakeTrajetoApi(rawTrajeto: 'null'))
        .fetchTrajeto(filtro);
    expect(empty.value, isEmpty);
  });

  test('tempo real manda a data base formatada', () async {
    final api = FakeTrajetoApi(ultimas: [ponto(1, '08:00:00')]);
    final repo =
        TrajetoRepository(api, clock: () => DateTime(2026, 12, 1, 9, 30));
    final result = await repo.fetchUltimasLocalizacoes();
    expect(result.value, hasLength(1));
    expect(api.lastUltimaParams, {'dataBase': '2026-12-01 09:30:00'});
  });
}
