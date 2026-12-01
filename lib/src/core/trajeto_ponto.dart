import 'package:roteiro/core.dart' show GeoPoint;

/// Um ponto de GPS capturado do representante.
///
/// É o mesmo JSON de `/api/representanteTrajeto/obterTrajeto` e
/// `/api/representanteTrajeto/obterUltimaLocalizacao` (antes `TrackData`, com
/// uma cópia em cada app).
class TrajetoPonto {
  const TrajetoPonto({
    required this.codRepres,
    required this.latitude,
    required this.longitude,
    this.id,
    this.nome,
    this.dataHoraCaptura,
    this.dataHoraAtualizacao,
    this.idRegistro,
  });

  final int? id;
  final String codRepres;
  final String? nome;
  final DateTime? dataHoraCaptura;
  final double latitude;
  final double longitude;
  final DateTime? dataHoraAtualizacao;
  final String? idRegistro;

  GeoPoint get point => GeoPoint(latitude, longitude);

  /// Identificador estável para o marcador.
  String get key => id?.toString() ?? '$codRepres@${dataHoraCaptura ?? ''}';

  /// Lê o JSON da API. Devolve `null` quando a coordenada é inválida
  /// (ausente, `(0, 0)` ou lixo) — antes isso derrubava o laço inteiro.
  ///
  /// A coordenada aceita número ou texto com vírgula (`"-23,5"`); os modelos
  /// antigos só aceitavam texto e quebravam com número.
  static TrajetoPonto? fromJson(Map<String, dynamic> json) {
    final point = GeoPoint.fromNullable(
      _toDouble(json['Latitude']),
      _toDouble(json['Longitude']),
    );
    if (point == null) return null;

    return TrajetoPonto(
      id: _toInt(json['Id']),
      codRepres: json['CodRepres']?.toString() ?? '',
      nome: json['Nome']?.toString(),
      dataHoraCaptura: _toDate(json['DataHoraCaptura']),
      latitude: point.latitude,
      longitude: point.longitude,
      dataHoraAtualizacao: _toDate(json['DataHoraAtualizacao']),
      idRegistro: json['IdRegistro']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'Id': id,
        'CodRepres': codRepres,
        'Nome': nome,
        'DataHoraCaptura': dataHoraCaptura?.toIso8601String(),
        'Latitude': latitude,
        'Longitude': longitude,
        'DataHoraAtualizacao': dataHoraAtualizacao?.toIso8601String(),
        'IdRegistro': idRegistro,
      };

  static double? _toDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim().replaceAll(',', '.'));
  }

  static int? _toInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static DateTime? _toDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  @override
  String toString() =>
      'TrajetoPonto($codRepres, $dataHoraCaptura, $latitude, $longitude)';
}
