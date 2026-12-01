import 'dart:convert';

import '../core/trajeto_filtro.dart';
import '../core/trajeto_ponto.dart';
import 'trajeto_api.dart';

/// Busca e normaliza os pontos de GPS.
///
/// Substitui o `TrackrRepository` (Gestão) e a parte de trajeto do
/// `MonitoringRepository` (BackOffice), que eram iguais.
class TrajetoRepository {
  TrajetoRepository(this._api, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final TrajetoApi _api;
  final DateTime Function() _clock;

  /// Trajeto de um representante no intervalo do filtro, em ordem
  /// cronológica (o desenho da linha depende disso).
  Future<TrajetoResult<List<TrajetoPonto>>> fetchTrajeto(
    TrajetoFiltro filtro,
  ) async {
    final error = filtro.validate();
    if (error != null) return TrajetoResult.error(error);

    final result = _parse(await _api.getTrajeto(filtro.toParams()));
    if (!result.isSuccess) return result;

    final pontos = List.of(result.value!)..sort(_byCaptureDate);
    return TrajetoResult.success(pontos);
  }

  /// Última localização conhecida de cada representante.
  Future<TrajetoResult<List<TrajetoPonto>>> fetchUltimasLocalizacoes() async {
    return _parse(
      await _api.getUltimaLocalizacao(TrajetoFiltro.realTimeParams(_clock())),
    );
  }

  TrajetoResult<List<TrajetoPonto>> _parse(TrajetoResponse response) {
    if (!response.success) {
      final message = response.errorMessage;
      return TrajetoResult.error(
        message == null || message.isEmpty
            ? 'Não foi possível carregar o trajeto.'
            : message,
      );
    }

    final body = response.body;
    if (body == null || body.trim().isEmpty) {
      return const TrajetoResult.success(<TrajetoPonto>[]);
    }

    try {
      final data = json.decode(body);
      if (data == null) return const TrajetoResult.success(<TrajetoPonto>[]);
      if (data is! List) {
        return const TrajetoResult.error('Resposta inesperada do trajeto.');
      }

      final pontos = <TrajetoPonto>[];
      for (final item in data) {
        if (item is! Map) continue;
        final ponto = TrajetoPonto.fromJson(Map<String, dynamic>.from(item));
        if (ponto != null) pontos.add(ponto);
      }
      return TrajetoResult.success(pontos);
    } on FormatException catch (error) {
      return TrajetoResult.error(
          'Resposta inválida do trajeto: ${error.message}');
    }
  }

  static int _byCaptureDate(TrajetoPonto a, TrajetoPonto b) {
    final da = a.dataHoraCaptura;
    final db = b.dataHoraCaptura;
    if (da == null && db == null) return 0;
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  }
}
