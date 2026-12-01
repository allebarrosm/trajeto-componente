import 'trajeto_format.dart';

/// Hora do dia (`HH:mm`) usada no filtro de início/término.
class TrajetoHora {
  const TrajetoHora(this.hour, this.minute)
      : assert(hour >= 0 && hour < 24),
        assert(minute >= 0 && minute < 60);

  final int hour;
  final int minute;

  /// Aceita `"9:5"`, `"09:05"` ou `"9:05:00"`. Devolve `null` se inválida.
  static TrajetoHora? tryParse(String? value) {
    if (value == null) return null;
    final parts = value.trim().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return TrajetoHora(hour, minute);
  }

  int get inMinutes => hour * 60 + minute;

  /// Sempre com dois dígitos (`09:05`). Os apps antigos geravam `9:50` para
  /// 09:05 ao "completar" o zero do lado errado.
  @override
  String toString() => TrajetoFormat.time(hour, minute);

  @override
  bool operator ==(Object other) =>
      other is TrajetoHora && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);
}

/// Filtro do trajeto: representante, dia e faixa de horário.
class TrajetoFiltro {
  const TrajetoFiltro({
    this.agentCode,
    this.agentName,
    this.date,
    this.start,
    this.end,
  });

  final String? agentCode;
  final String? agentName;
  final DateTime? date;
  final TrajetoHora? start;
  final TrajetoHora? end;

  static const _keep = Object();

  TrajetoFiltro copyWith({
    Object? agentCode = _keep,
    Object? agentName = _keep,
    Object? date = _keep,
    Object? start = _keep,
    Object? end = _keep,
  }) {
    return TrajetoFiltro(
      agentCode:
          identical(agentCode, _keep) ? this.agentCode : agentCode as String?,
      agentName:
          identical(agentName, _keep) ? this.agentName : agentName as String?,
      date: identical(date, _keep) ? this.date : date as DateTime?,
      start: identical(start, _keep) ? this.start : start as TrajetoHora?,
      end: identical(end, _keep) ? this.end : end as TrajetoHora?,
    );
  }

  /// Início do intervalo (00:00:00 sem hora de início).
  DateTime? get startDateTime {
    final day = date;
    if (day == null) return null;
    return DateTime(
        day.year, day.month, day.day, start?.hour ?? 0, start?.minute ?? 0, 0);
  }

  /// Fim do intervalo (23:59:59 sem hora de término).
  DateTime? get endDateTime {
    final day = date;
    if (day == null) return null;
    return DateTime(
        day.year, day.month, day.day, end?.hour ?? 23, end?.minute ?? 59, 59);
  }

  /// Mensagem de erro para o usuário, ou `null` se o filtro pode ser usado.
  String? validate() {
    if (agentCode == null || agentCode!.trim().isEmpty) {
      return 'Selecione um representante.';
    }
    if (date == null) return 'Selecione o dia.';
    if (start != null && end != null && start!.inMinutes > end!.inMinutes) {
      return 'O horário de início deve ser anterior ao de término.';
    }
    return null;
  }

  bool get isValid => validate() == null;

  /// Código com 10 dígitos, como a API espera (`0000000849`).
  String? get paddedAgentCode => agentCode?.trim().padLeft(10, '0');

  /// Parâmetros de `GET /api/representanteTrajeto/obterTrajeto`.
  Map<String, String> toParams() {
    final error = validate();
    if (error != null) throw StateError(error);
    return {
      'codRepres': paddedAgentCode!,
      'dataInicial': TrajetoFormat.apiDateTime(startDateTime!),
      'dataFinal': TrajetoFormat.apiDateTime(endDateTime!),
    };
  }

  /// Parâmetros de `GET /api/representanteTrajeto/obterUltimaLocalizacao`.
  static Map<String, String> realTimeParams(DateTime base) =>
      {'dataBase': TrajetoFormat.apiDateTime(base)};
}
