import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart' show Color, Offset;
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
    this.highlightColor = const Color(0xFF1A73E8),
    this.highlightFrames = 10,
    double? pixelRatio,
  }) : pixelRatio = pixelRatio ?? (kIsWeb ? 1 : mobileScale);

  /// No celular os ícones saem com o dobro do tamanho em pixels: o Android
  /// mostra o bitmap em pixels físicos e, com o mesmo tamanho do Web, os
  /// pinos ficavam pequenos demais na tela.
  static const double mobileScale = 3;

  /// Multiplicador do tamanho dos ícones (1 no Web, [mobileScale] no
  /// celular).
  final double pixelRatio;

  /// Tamanho lógico -> pixels do bitmap.
  int _px(num logical) => (logical * pixelRatio).round();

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

  /// Onda que pulsa em volta do pino que acabou de mudar de posição.
  final Color highlightColor;

  /// Quadros da animação da onda (um ciclo de pulso).
  final int highlightFrames;

  /// Âncora dos ícones de [realTimeHighlight]: a ponta do pino fica no
  /// centro da onda, que é o centro da imagem.
  static const Offset highlightAnchor = Offset(0.5, 0.5);

  final Map<String, Future<BitmapDescriptor>> _cache = {};
  Future<List<BitmapDescriptor>>? _highlight;

  Future<BitmapDescriptor> get start => _load(startAsset, endpointSize);
  Future<BitmapDescriptor> get end => _load(endAsset, endpointSize);
  Future<BitmapDescriptor> get point => _load(pointAsset, pointSize);
  Future<BitmapDescriptor> get realTime => _load(realTimeAsset, realTimeSize);

  /// Pino da localização atual com uma onda em volta, em [highlightFrames]
  /// quadros (da onda pequena e forte à grande e apagada). Usado por alguns
  /// segundos quando o representante muda de lugar: com o mapa longe o
  /// deslocamento é de poucos pixels e só a onda chama a atenção.
  Future<List<BitmapDescriptor>> get realTimeHighlight =>
      _highlight ??= _drawHighlight();

  /// Decodifica todos os ícones antes da primeira consulta: a primeira
  /// plotagem (principalmente do tempo real) não espera mais por isso.
  Future<void> preload() async {
    try {
      await Future.wait([start, end, point, realTime]);
      await realTimeHighlight;
    } catch (_) {
      // Sem asset (ex.: teste): cada getter tenta de novo quando for usado.
      _cache.clear();
      _highlight = null;
    }
  }

  Future<BitmapDescriptor> _load(String asset, int size) {
    return _cache.putIfAbsent('$asset@$size', () => _loadIcon(asset, size));
  }

  Future<BitmapDescriptor> _loadIcon(String asset, int size) async {
    final image = await _decode(asset, _px(size));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    if (bytes == null) {
      throw StateError('Falha ao converter o ícone $asset');
    }

    return _descriptor(bytes, size);
  }

  Future<ui.Image> _decode(String asset, int size) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: size,
      targetHeight: size,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  Future<List<BitmapDescriptor>> _drawHighlight() async {
    final r = pixelRatio;
    final pinPx = _px(realTimeSize);
    final pin = await _decode(realTimeAsset, pinPx);
    try {
      // A onda cresce até o tamanho do pino em volta da ponta dele.
      final logical = realTimeSize * 2 + 8;
      final size = _px(logical);
      final s = size.toDouble();
      final center = ui.Offset(s / 2, s / 2);
      final minRadius = 5.0 * r;
      final maxRadius = s / 2 - r;
      final frames = <BitmapDescriptor>[];
      for (var i = 0; i < highlightFrames; i++) {
        final t = i / highlightFrames;
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        // Base fixa: mantém o ponto marcado entre um pulso e outro.
        canvas.drawCircle(center, 7 * r,
            ui.Paint()..color = highlightColor.withValues(alpha: 0.35));
        final radius = minRadius + (maxRadius - minRadius) * t;
        final alpha = 0.6 * (1 - t);
        canvas.drawCircle(center, radius,
            ui.Paint()..color = highlightColor.withValues(alpha: alpha * 0.45));
        canvas.drawCircle(
          center,
          radius,
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = 2.5 * r
            ..color = highlightColor.withValues(alpha: alpha),
        );
        // Pino com a ponta no centro (mesmo lugar do mapa que o pino normal).
        canvas.drawImage(
            pin, ui.Offset((s - pinPx) / 2, s / 2 - pinPx), ui.Paint());
        final image = await recorder.endRecording().toImage(size, size);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (bytes == null) {
          throw StateError('Falha ao desenhar o destaque do pino');
        }
        frames.add(_descriptor(bytes, logical));
      }
      return frames;
    } finally {
      pin.dispose();
    }
  }

  BitmapDescriptor _descriptor(ByteData bytes, int size) {
    final data = bytes.buffer.asUint8List();
    if (kIsWeb) {
      // No Web o `fromBytes` vira um blob novo a cada atualização do
      // marcador e ignora a âncora; o `bytes` com tamanho fixo é cacheado
      // pelo plugin e respeita a âncora (o pino que desliza/pulsa depende
      // disso). Tamanho em px CSS, igual ao que o `fromBytes` mostrava.
      return BitmapDescriptor.bytes(
        data,
        width: size.toDouble(),
        height: size.toDouble(),
      );
    }
    // No Android o `fromBytes` mostra o bitmap no tamanho em pixels físicos;
    // os ícones já vêm desenhados com [pixelRatio] ([size] em pt).
    // ignore: deprecated_member_use
    return BitmapDescriptor.fromBytes(data);
  }
}
