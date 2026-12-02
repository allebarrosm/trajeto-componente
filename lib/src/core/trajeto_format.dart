/// Formatação de data/hora sem `intl` (o pacote não depende de locale).
class TrajetoFormat {
  const TrajetoFormat._();

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// `dd/MM/yyyy`.
  static String date(DateTime value) =>
      '${_two(value.day)}/${_two(value.month)}/${value.year}';

  /// `dd/MM/yyyy HH:mm:ss` — título do popup do marcador.
  static String dateTime(DateTime value) =>
      '${date(value)} ${_two(value.hour)}:${_two(value.minute)}:${_two(value.second)}';

  /// `yyyy-MM-dd HH:mm:ss` — formato que a API `representanteTrajeto` aceita.
  static String apiDateTime(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${_two(value.month)}-${_two(value.day)} '
      '${_two(value.hour)}:${_two(value.minute)}:${_two(value.second)}';

  /// `HH:mm`.
  static String time(int hour, int minute) => '${_two(hour)}:${_two(minute)}';

  /// `HH:mm:ss`.
  static String clock(DateTime value) =>
      '${_two(value.hour)}:${_two(value.minute)}:${_two(value.second)}';

  /// `850 m` / `12,4 km`.
  static String distance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    final km = meters / 1000;
    return '${km.toStringAsFixed(km < 100 ? 1 : 0).replaceAll('.', ',')} km';
  }

  /// `45 min` / `8h05`.
  static String duration(Duration value) {
    final minutes = value.inMinutes;
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60}h${_two(minutes % 60)}';
  }
}
