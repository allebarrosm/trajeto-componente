import 'dart:ui' as ui;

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

  final Map<String, Future<BitmapDescriptor>> _cache = {};

  Future<BitmapDescriptor> get start => _load(startAsset, endpointSize);
  Future<BitmapDescriptor> get end => _load(endAsset, endpointSize);
  Future<BitmapDescriptor> get point => _load(pointAsset, pointSize);
  Future<BitmapDescriptor> get realTime => _load(realTimeAsset, realTimeSize);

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

    // `BitmapDescriptor.bytes` só existe nas versões novas; `fromBytes` mantém
    // compatibilidade com google_maps_flutter 2.14 (mesma escolha do roteiro).
    // ignore: deprecated_member_use
    return BitmapDescriptor.fromBytes(bytes.buffer.asUint8List());
  }
}
