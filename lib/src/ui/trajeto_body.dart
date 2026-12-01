import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mobx/mobx.dart';
import 'package:roteiro/roteiro.dart';

import 'store/trajeto_store.dart';

/// Mapa do Trajeto, igual no Android (Gestão) e no Web (BackOffice).
///
/// Não tem `Scaffold` nem diálogo de filtro: o app mantém a aba, o botão de
/// filtro e o seletor de representante, e chama `store.load(...)`.
///
/// A camada de mapa é o `RoteiroMap` do pacote `roteiro` (tipo de mapa,
/// Street View, tela cheia e agrupamento de pontos).
class TrajetoBody extends StatefulWidget {
  const TrajetoBody({
    super.key,
    required this.store,
    this.mapController,
    this.clustering = true,
    this.initialZoom = 5,
    this.showRealTimeButton = true,
    this.realTimeTooltip = 'Localização atual dos representantes',
    this.streetViewBuilder,
  });

  final TrajetoStore store;

  /// Opcional: o app pode passar o próprio controller (ex.: para enquadrar).
  final RoteiroMapController? mapController;

  /// Agrupa pontos intermediários próximos quando o mapa está afastado.
  final bool clustering;

  final double initialZoom;

  /// Botão "Localização atual" no canto superior esquerdo do mapa.
  final bool showRealTimeButton;
  final String realTimeTooltip;

  final RoteiroStreetViewBuilder? streetViewBuilder;

  @override
  State<TrajetoBody> createState() => _TrajetoBodyState();
}

class _TrajetoBodyState extends State<TrajetoBody> {
  late RoteiroMapController _controller;
  bool _ownsController = false;
  ReactionDisposer? _fitReaction;

  @override
  void initState() {
    super.initState();
    _attachController();
    _listenFit();
  }

  @override
  void didUpdateWidget(covariant TrajetoBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mapController != widget.mapController) {
      if (_ownsController) _controller.dispose();
      _attachController();
    }
    if (oldWidget.store != widget.store) {
      _fitReaction?.call();
      _listenFit();
    }
  }

  void _attachController() {
    _ownsController = widget.mapController == null;
    _controller = widget.mapController ??
        RoteiroMapController(initialZoom: widget.initialZoom);
  }

  /// Enquadra o mapa sempre que o store plota um novo conjunto. Espera o
  /// próximo quadro para o `RoteiroMap` já ter recebido os marcadores novos.
  void _listenFit() {
    _fitReaction = reaction<int>(
      (_) => widget.store.fitVersion,
      (_) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final store = widget.store;
        if (store.markers.length == 1) {
          _controller.focusOn(store.markers.first.position, zoom: 16);
        } else {
          _controller.zoomToFit(padding: 60);
        }
      }),
    );
  }

  @override
  void dispose() {
    _fitReaction?.call();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Observer(
      builder: (context) {
        final store = widget.store;
        return Stack(
          fit: StackFit.expand,
          children: [
            RoteiroMap(
              controller: _controller,
              markers: store.markers,
              polylines: store.polylines,
              titles: store.titles,
              initialZoom: widget.initialZoom,
              clustering: widget.clustering,
              streetViewTarget: store.streetViewCoord,
              streetViewBuilder: widget.streetViewBuilder,
              customButton: widget.showRealTimeButton
                  ? RoteiroMapButton(
                      icon: Icons.my_location,
                      tooltip: widget.realTimeTooltip,
                      active: store.isRealTime,
                      onTap: store.loading ? null : store.toggleRealTime,
                    )
                  : null,
            ),
            if (store.loading)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(minHeight: 3),
              ),
          ],
        );
      },
    );
  }
}
