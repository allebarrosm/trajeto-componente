import 'package:flutter_test/flutter_test.dart';
import 'package:trajeto/core.dart';

final _base = DateTime(2026, 11, 30, 8);

/// Ponto a [norte]/[leste] metros de um centro fixo, [min] minutos após 08h.
TrajetoPonto p(num min, {double norte = 0, double leste = 0}) => TrajetoPonto(
      codRepres: '1',
      dataHoraCaptura: _base.add(Duration(seconds: (min * 60).round())),
      latitude: -23.5 + norte / 111320,
      longitude: -46.6 + leste / 102000,
    );

void main() {
  const processador = TrajetoProcessador();

  test('deslocamento simples: tudo vira linha, distância somada', () {
    final pontos = [for (var i = 0; i < 6; i++) p(i, leste: i * 500.0)];
    final r = processador.processar(pontos);

    expect(r.pontos, hasLength(6));
    expect(r.paradas, isEmpty);
    expect(r.trechos.single.pontos, hasLength(6));
    expect(r.distanciaMetros, closeTo(2500, 30));
    expect(r.duracao, const Duration(minutes: 5));
  });

  test('salto de GPS isolado é descartado', () {
    final pontos = [
      p(0),
      p(1, leste: 400),
      p(1.5, norte: 3000, leste: 400), // 3 km em 30 s e volta
      p(2, leste: 800),
    ];
    final r = processador.processar(pontos);
    expect(r.descartados, 1);
    expect(r.pontos.map((e) => e.longitude).toList(), [
      pontos[0].longitude,
      pontos[1].longitude,
      pontos[3].longitude,
    ]);
  });

  test('duplicados (reenvio da fila) saem', () {
    final a = p(0);
    final b = p(1, leste: 400);
    final r = processador.processar([a, a, b, b]);
    expect(r.descartados, 2);
    expect(r.pontos, hasLength(2));
  });

  test('vários pontos no mesmo lugar por 20 min viram uma parada', () {
    final pontos = [
      p(0, leste: -1000),
      p(2),
      for (var m = 3; m <= 22; m++)
        p(m, norte: (m % 3) * 10.0, leste: (m % 2) * 8.0),
      p(25, leste: 1000),
    ];
    final r = processador.processar(pontos);

    expect(r.paradas, hasLength(1));
    final parada = r.paradas.single;
    expect(parada.duracao, const Duration(minutes: 20));
    expect(parada.quantidade, 21);
    // ida, parada (1 ponto), volta
    expect(r.pontos, hasLength(3));
    expect(r.pontos[1], same(parada.ponto));
  });

  test('parada curta não vira parada, mas o ruído some', () {
    final pontos = [p(0), p(1, leste: 2), p(2, leste: 3), p(3, leste: 600)];
    final r = processador.processar(pontos);
    expect(r.paradas, isEmpty);
    expect(r.pontos, hasLength(2));
  });

  test('buraco de sinal vira trecho separado', () {
    final pontos = [
      p(0),
      p(1, leste: 500),
      p(40, leste: 9000), // 39 min sem captura
      p(41, leste: 9500),
    ];
    final r = processador.processar(pontos);
    expect(r.trechos.map((t) => t.semSinal), [false, true, false]);
    expect(r.trechos[1].pontos, hasLength(2));
  });

  test('marcadores intermediários espaçados; linha mantém todos os pontos', () {
    // 60 pontos a cada 40 m: um marcador a cada ~150 m.
    final pontos = [for (var i = 0; i < 60; i++) p(i * 0.2, leste: i * 40.0)];
    final r = processador.processar(pontos);
    expect(r.pontos, hasLength(60));
    expect(r.marcadores.length, inInclusiveRange(14, 16));
  });

  test('o último ponto (posição atual) nunca some', () {
    final pontos = [p(0), p(1, leste: 500), p(2, leste: 503)];
    final r = processador.processar(pontos);
    expect(r.fim!.dataHoraCaptura, pontos.last.dataHoraCaptura);
  });

  test('formatos de distância e duração', () {
    expect(TrajetoFormat.distance(850.4), '850 m');
    expect(TrajetoFormat.distance(12430), '12,4 km');
    expect(TrajetoFormat.duration(const Duration(minutes: 45)), '45 min');
    expect(TrajetoFormat.duration(const Duration(minutes: 485)), '8h05');
  });

  test('sair de uma parada longa não vira trecho sem sinal', () {
    // Parada de 40 min; o próximo ponto vem 1 min depois da saída.
    final pontos = [
      p(0, leste: -800),
      for (var m = 1; m <= 41; m++) p(m, norte: (m % 2) * 6.0),
      p(42, leste: 600),
    ];
    final r = processador.processar(pontos);
    expect(r.paradas, hasLength(1));
    expect(r.trechos.where((t) => t.semSinal), isEmpty);
  });

  test('salto de GPS lento (minutos depois) também sai', () {
    // Último ponto 10:00, salto de 3,5 km às 10:02:30, volta às 10:03:30.
    final pontos = [
      p(0),
      p(1, leste: 300),
      p(3.5, norte: 3500, leste: 300),
      p(4.5, leste: 700),
    ];
    final r = processador.processar(pontos);
    expect(r.descartados, 1);
    expect(r.distanciaMetros, lessThan(1000));
  });
}
