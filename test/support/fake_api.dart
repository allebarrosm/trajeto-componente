import 'dart:async';
import 'dart:convert';

import 'package:trajeto/data.dart';

/// API em memória para os testes de repositório e de store.
class FakeTrajetoApi implements TrajetoApi {
  FakeTrajetoApi({
    this.trajeto = const [],
    this.ultimas = const [],
    this.failTrajeto = false,
    this.rawTrajeto,
    this.gate,
  });

  List<Map<String, dynamic>> trajeto;
  List<Map<String, dynamic>> ultimas;
  bool failTrajeto;
  String? rawTrajeto;

  /// Segura a resposta do trajeto até ser completado.
  Completer<void>? gate;

  bool failUltima = false;

  /// Segura a resposta da localização atual até ser completado.
  Completer<void>? ultimaGate;

  Map<String, String>? lastTrajetoParams;
  Map<String, String>? lastUltimaParams;
  int trajetoCalls = 0;
  int ultimaCalls = 0;

  @override
  Future<TrajetoResponse> getTrajeto(Map<String, String> params) async {
    trajetoCalls++;
    lastTrajetoParams = params;
    final waitFor = gate;
    if (waitFor != null) await waitFor.future;
    if (failTrajeto) return const TrajetoResponse.failure('falhou');
    return TrajetoResponse.ok(rawTrajeto ?? json.encode(trajeto));
  }

  @override
  Future<TrajetoResponse> getUltimaLocalizacao(
      Map<String, String> params) async {
    ultimaCalls++;
    lastUltimaParams = params;
    final waitFor = ultimaGate;
    if (waitFor != null) await waitFor.future;
    if (failUltima) return const TrajetoResponse.failure('falhou');
    return TrajetoResponse.ok(json.encode(ultimas));
  }
}

Map<String, dynamic> ponto(
  int id,
  String hora, {
  Object lat = '-23,5',
  Object lon = '-46,6',
  String cod = '849',
  String? nome,
}) =>
    {
      'Id': id,
      'CodRepres': cod,
      'Nome': nome,
      'DataHoraCaptura': '2026-11-30T$hora',
      'Latitude': lat,
      'Longitude': lon,
    };
