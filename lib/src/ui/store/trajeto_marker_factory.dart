import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show Color;
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Ícones do trajeto, redimensionados uma vez e cacheados.
///
/// Os PNGs vivem no pacote (eram iguais nos dois apps). O tamanho é o mesmo
/// no Android e no Web — antes o Gestão usava 50/25 e o BackOffice 45/10.
class TrajetoMarkerFactory {
  TrajetoMarkerFactory({
    this.endpointSize = 48,
    this.pointSize = 18,
    this.realTimeSize = 28,
    this.stopSize = 30,
    this.stopColor = const Color(0xFFF57C00),
  });

  static const String startAsset =
      'packages/trajeto/assets/images/place-green.png';
  static const String endAsset = 'packages/trajeto/assets/images/place-red.png';
  static const String pointAsset = 'packages/trajeto/assets/images/track.png';
  static const String realTimeAsset =
      'packages/trajeto/assets/images/place-blue1.png';

  /// Pino de início/fim do trajeto.
  final int endpointSize;

  /// Pontos intermediários (pequenos, a linha é que mostra o caminho).
  final int pointSize;

  /// Localização atual de cada representante.
  final int realTimeSize;

  /// Parada (cliente, almoço): círculo laranja com o símbolo de pausa.
  final int stopSize;
  final Color stopColor;

  final Map<String, Future<BitmapDescriptor>> _cache = {};

  Future<BitmapDescriptor> get start => _load(startAsset, endpointSize);
  Future<BitmapDescriptor> get end => _load(endAsset, endpointSize);
  Future<BitmapDescriptor> get point => _load(pointAsset, pointSize);
  Future<BitmapDescriptor> get realTime => _load(realTimeAsset, realTimeSize);
  Future<BitmapDescriptor> get stop =>
      _cache.putIfAbsent('stop@$stopSize', () => _drawStop(stopSize));

  /// Decodifica todos os ícones antes da primeira consulta: a primeira
  /// plotagem (principalmente do tempo real) não espera mais por isso.
  Future<void> preload() async {
    try {
      await Future.wait([start, end, point, realTime, stop]);
    } catch (_) {
      // Sem asset (ex.: teste): cada getter tenta de novo quando for usado.
      _cache.clear();
    }
  }

  Future<BitmapDescriptor> _load(String asset, int size) {
    return _cache.putIfAbsent('$asset@$size', () => _loadIcon(asset, size));
  }

  Future<BitmapDescriptor> _loadIcon(String asset, int size) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: size,
      targetHeight: size,
    );
    final frame = await codec.getNextFrame();
    final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();

    if (bytes == null) {
      throw StateError('Falha ao converter o ícone $asset');
    }

    return _descriptor(bytes);
  }

  Future<BitmapDescriptor> _drawStop(int size) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final s = size.toDouble();
    final center = ui.Offset(s / 2, s / 2);
    canvas.drawCircle(
        center, s / 2, ui.Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(center, s / 2 - 2.5, ui.Paint()..color = stopColor);
    final bar = ui.Paint()..color = const Color(0xFFFFFFFF);
    final w = s * 0.12;
    final h = s * 0.38;
    canvas.drawRect(
        ui.Rect.fromLTWH(s / 2 - w * 1.6, s / 2 - h / 2, w, h), bar);
    canvas.drawRect(
        ui.Rect.fromLTWH(s / 2 + w * 0.6, s / 2 - h / 2, w, h), bar);
    final image = await recorder.endRecording().toImage(size, size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) throw StateError('Falha ao desenhar o ícone de parada');
    return _descriptor(bytes);
  }

  BitmapDescriptor _descriptor(ByteData bytes) {
    // `BitmapDescriptor.bytes` só existe nas versões novas; `fromBytes` mantém
    // compatibilidade com google_maps_flutter 2.14 (mesma escolha do roteiro).
    // ignore: deprecated_member_use
    return BitmapDescriptor.fromBytes(bytes.buffer.asUint8List());
  }
}
