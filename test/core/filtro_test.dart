import 'package:flutter_test/flutter_test.dart';
import 'package:trajeto/core.dart';

void main() {
  group('TrajetoHora', () {
    test('aceita formatos antigos dos apps e formata com dois dígitos', () {
      expect(TrajetoHora.tryParse('9:5').toString(), '09:05');
      expect(TrajetoHora.tryParse('09:05:00').toString(), '09:05');
      expect(TrajetoHora.tryParse('24:00'), isNull);
      expect(TrajetoHora.tryParse('abc'), isNull);
      expect(TrajetoHora.tryParse(null), isNull);
    });
  });

  group('TrajetoFiltro', () {
    final dia = DateTime(2026, 11, 30, 15, 42);

    test('sem horário cobre o dia inteiro', () {
      final filtro = TrajetoFiltro(agentCode: '849', date: dia);
      expect(filtro.toParams(), {
        'codRepres': '0000000849',
        'dataInicial': '2026-11-30 00:00:00',
        'dataFinal': '2026-11-30 23:59:59',
      });
    });

    test('usa a faixa de horário escolhida', () {
      final filtro = TrajetoFiltro(
        agentCode: '849',
        date: dia,
        start: const TrajetoHora(8, 5),
        end: const TrajetoHora(17, 30),
      );
      expect(filtro.toParams()['dataInicial'], '2026-11-30 08:05:00');
      expect(filtro.toParams()['dataFinal'], '2026-11-30 17:30:59');
    });

    test('valida representante, dia e ordem dos horários', () {
      expect(TrajetoFiltro(date: dia).validate(), contains('representante'));
      expect(const TrajetoFiltro(agentCode: '1').validate(), contains('dia'));
      expect(
        TrajetoFiltro(
          agentCode: '1',
          date: dia,
          start: const TrajetoHora(18, 0),
          end: const TrajetoHora(8, 0),
        ).validate(),
        contains('início'),
      );
      expect(TrajetoFiltro(agentCode: '1', date: dia).isValid, isTrue);
    });

    test('copyWith permite limpar campos', () {
      final filtro = TrajetoFiltro(
        agentCode: '1',
        date: dia,
        start: const TrajetoHora(8, 0),
      );
      expect(filtro.copyWith(start: null).start, isNull);
      expect(filtro.copyWith(agentName: 'Ana').start, const TrajetoHora(8, 0));
    });
  });

  group('TrajetoPonto', () {
    test('lê coordenada com vírgula ou número', () {
      final a = TrajetoPonto.fromJson(
          {'CodRepres': '1', 'Latitude': '-23,5', 'Longitude': '-46,6'});
      final b = TrajetoPonto.fromJson(
          {'CodRepres': '1', 'Latitude': -23.5, 'Longitude': -46.6});
      expect(a!.latitude, -23.5);
      expect(b!.longitude, -46.6);
    });

    test('descarta coordenada inválida e corrige sem separador', () {
      expect(
        TrajetoPonto.fromJson(
            {'CodRepres': '1', 'Latitude': '0', 'Longitude': '0'}),
        isNull,
      );
      expect(TrajetoPonto.fromJson({'CodRepres': '1'}), isNull);
      final fixed = TrajetoPonto.fromJson(
          {'CodRepres': '1', 'Latitude': -235489337.0, 'Longitude': -46.6});
      expect(fixed!.latitude, closeTo(-23.5489337, 1e-9));
    });
  });

  test('TrajetoFormat', () {
    final d = DateTime(2026, 1, 2, 3, 4, 5);
    expect(TrajetoFormat.dateTime(d), '02/01/2026 03:04:05');
    expect(TrajetoFormat.apiDateTime(d), '2026-01-02 03:04:05');
  });
}
