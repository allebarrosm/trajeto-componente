import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trajeto/core.dart';
import 'package:trajeto/data.dart';
import 'package:trajeto/simulacao.dart';

void main() {
  final agora = DateTime(2026, 12, 1, 20); // depois do expediente
  final dia = DateTime(2026, 11, 30);

  TrajetoSimulador simulador({bool ruido = true, DateTime? clock}) =>
      TrajetoSimulador(
        latencia: Duration.zero,
        ruido: ruido,
        clock: () => clock ?? agora,
      );

  TrajetoFiltro filtro(String cod, {TrajetoHora? start, TrajetoHora? end}) =>
      TrajetoFiltro(agentCode: cod, date: dia, start: start, end: end);

  test('dia completo: centenas de pontos, determinístico', () async {
    final a = await simulador().getTrajeto(filtro('101').toParams());
    final b = await simulador().getTrajeto(filtro('101').toParams());
    final lista = jsonDecode(a.body!) as List;
    expect(lista.length, greaterThan(300));
    expect(a.body, b.body);
  });

  test('passa pelo repositório e pelo processador com ruído realista',
      () async {
    final repo = TrajetoRepository(simulador());
    final result = await repo.fetchTrajeto(filtro('0000000105'));
    expect(result.isSuccess, isTrue);

    final r = const TrajetoProcessador().processar(result.value!);
    expect(r.pontos.length, lessThan(r.recebidos)); // visitas viram 1 ponto
    expect(r.trechos.where((t) => t.semSinal), isNotEmpty);
    expect(r.descartados, greaterThan(0)); // saltos/duplicados
    expect(r.distanciaMetros, greaterThan(10000));
    // Ordenado mesmo com pares trocados na resposta.
    for (var i = 1; i < r.pontos.length; i++) {
      expect(
        r.pontos[i].dataHoraCaptura!.isBefore(r.pontos[i - 1].dataHoraCaptura!),
        isFalse,
      );
    }
  });

  test('respeita a faixa de horário do filtro', () async {
    final repo = TrajetoRepository(simulador(ruido: false));
    final result = await repo.fetchTrajeto(filtro('102',
        start: const TrajetoHora(10, 0), end: const TrajetoHora(11, 0)));
    final horas = result.value!.map((p) => p.dataHoraCaptura!).toList();
    expect(horas, isNotEmpty);
    expect(horas.every((h) => h.hour == 10 || (h.hour == 11 && h.minute == 0)),
        isTrue);
  });

  test('representante sem GPS e desconhecido voltam vazios', () async {
    final sim = simulador();
    for (final cod in ['113', '999']) {
      final r = await sim.getTrajeto(filtro(cod).toParams());
      expect(r.body, '[]');
    }
  });

  test('localização atual: um por representante com GPS e eles andam',
      () async {
    var relogio = DateTime(2026, 12, 1, 10);
    final sim = TrajetoSimulador(latencia: Duration.zero, clock: () => relogio);
    final repo = TrajetoRepository(sim);

    final antes = (await repo.fetchUltimasLocalizacoes()).value!;
    relogio = relogio.add(const Duration(minutes: 20));
    final depois = (await repo.fetchUltimasLocalizacoes()).value!;

    expect(antes, hasLength(12));
    final mudou = [
      for (var i = 0; i < antes.length; i++)
        if (antes[i].latitude != depois[i].latitude) i,
    ];
    expect(mudou, isNotEmpty);
  });

  test('falha simulada', () async {
    final sim = simulador()..falhar = true;
    final r = await TrajetoRepository(sim).fetchTrajeto(filtro('101'));
    expect(r.isSuccess, isFalse);
  });

  group('cenário de intervalos de captura', () {
    late DateTime relogio;
    late TrajetoRepository repo;

    setUp(() {
      relogio = DateTime(2026, 12, 1, 10);
      repo = TrajetoRepository(TrajetoSimulador.intervalos(
        latencia: Duration.zero,
        clock: () => relogio,
      ));
    });

    Future<Map<String, TrajetoPonto>> agora() async => {
          for (final p in (await repo.fetchUltimasLocalizacoes()).value!)
            p.nome!: p,
        };

    test('32 representantes, de 1 s a 12 h', () async {
      final pontos = await agora();
      expect(pontos, hasLength(32));
      expect(
          pontos.keys,
          containsAll([
            'R01 · 1 s',
            'R07 · 30 s',
            'R09 · 1 min',
            'R14 · 5 min',
            'R16 · 10 min',
            'R25 · 1 h',
            'R32 · 12 h'
          ]));
    });

    test('cada um só muda quando vence o próprio intervalo', () async {
      final antes = await agora();
      relogio = relogio.add(const Duration(seconds: 59));
      final depois = await agora();

      bool moveu(String nome) =>
          antes[nome]!.latitude != depois[nome]!.latitude ||
          antes[nome]!.longitude != depois[nome]!.longitude;

      expect(moveu('R01 · 1 s'), isTrue);
      expect(moveu('R07 · 30 s'), isTrue);
      expect(moveu('R09 · 1 min'), isFalse);
      expect(moveu('R25 · 1 h'), isFalse);

      // A captura é o último múltiplo do intervalo.
      expect(depois['R01 · 1 s']!.dataHoraCaptura,
          DateTime(2026, 12, 1, 10, 0, 59));
      expect(depois['R07 · 30 s']!.dataHoraCaptura,
          DateTime(2026, 12, 1, 10, 0, 30));
      expect(depois['R09 · 1 min']!.dataHoraCaptura, DateTime(2026, 12, 1, 10));

      relogio = relogio.add(const Duration(seconds: 1)); // 10:01:00
      final minuto = await agora();
      expect(minuto['R09 · 1 min']!.latitude,
          isNot(antes['R09 · 1 min']!.latitude));
    });

    test('rótulos dos intervalos', () {
      expect(
          TrajetoSimulador.rotuloIntervalo(const Duration(seconds: 1)), '1 s');
      expect(TrajetoSimulador.rotuloIntervalo(const Duration(seconds: 90)),
          '90 s');
      expect(TrajetoSimulador.rotuloIntervalo(const Duration(minutes: 5)),
          '5 min');
      expect(TrajetoSimulador.rotuloIntervalo(const Duration(minutes: 90)),
          '1h30');
      expect(
          TrajetoSimulador.rotuloIntervalo(const Duration(hours: 12)), '12 h');
    });
  });
}
