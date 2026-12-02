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
    this.stopSize = 30,
    this.stopColor = const Color(0xFFF57C00),
    this.highlightColor = const Color(0xFF1A73E8),
    this.highlightFrames = 10,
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
  Future<BitmapDescriptor> get stop =>
      _cache.putIfAbsent('stop@$stopSize', () => _drawStop(stopSize));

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
      await Future.wait([start, end, point, realTime, stop]);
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
    final image = await _decode(asset, size);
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
    final pin = await _decode(realTimeAsset, realTimeSize);
    try {
      // A onda cresce até o tamanho do pino em volta da ponta dele.
      final size = realTimeSize * 2 + 8;
      final s = size.toDouble();
      final center = ui.Offset(s / 2, s / 2);
      const minRadius = 5.0;
      final maxRadius = s / 2 - 1;
      final frames = <BitmapDescriptor>[];
      for (var i = 0; i < highlightFrames; i++) {
        final t = i / highlightFrames;
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        // Base fixa: mantém o ponto marcado entre um pulso e outro.
        canvas.drawCircle(center, 7,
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
            ..strokeWidth = 2.5
            ..color = highlightColor.withValues(alpha: alpha),
        );
        // Pino com a ponta no centro (mesmo lugar do mapa que o pino normal).
        canvas.drawImage(
            pin, ui.Offset((s - realTimeSize) / 2, s / 2 - realTimeSize),
            ui.Paint());
        final image = await recorder.endRecording().toImage(size, size);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (bytes == null) {
          throw StateError('Falha ao desenhar o destaque do pino');
        }
        frames.add(_descriptor(bytes, size));
      }
      return frames;
    } finally {
      pin.dispose();
    }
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
    return _descriptor(bytes, size);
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
    // No Android o `fromBytes` mostra o bitmap no tamanho em pixels, como
    // sempre foi no Gestão.
    // ignore: deprecated_member_use
    return BitmapDescriptor.fromBytes(data);
  }
}
