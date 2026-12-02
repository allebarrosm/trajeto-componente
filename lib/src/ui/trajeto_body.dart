import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mobx/mobx.dart';
import 'package:roteiro/roteiro.dart';

import '../core/trajeto_format.dart';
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
    this.realTimeLabel,
    this.streetViewBuilder,
    this.prefetchRealTime = true,
    this.showSummary = true,
  });

  final TrajetoStore store;

  /// Opcional: o app pode passar o próprio controller (ex.: para enquadrar).
  final RoteiroMapController? mapController;

  /// Agrupa pontos intermediários próximos quando o mapa está afastado.
  final bool clustering;

  final double initialZoom;

  /// Botão "Localização atual dos representantes" no canto superior
  /// esquerdo do mapa.
  final bool showRealTimeButton;

  /// Texto do botão quando [realTimeLabel] não é informado.
  final String realTimeTooltip;

  /// Texto do botão de tempo real (padrão: [realTimeTooltip]).
  final String? realTimeLabel;

  final RoteiroStreetViewBuilder? streetViewBuilder;

  /// Busca a localização atual em segundo plano ao abrir: o botão
  /// "Localização atual" mostra os representantes na hora.
  final bool prefetchRealTime;

  /// Cartão com distância/duração/paradas do trajeto e o selo "Ao vivo".
  final bool showSummary;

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
    _attachStore(widget.store);
  }

  void _attachStore(TrajetoStore store) {
    store.attachView();
    if (widget.prefetchRealTime) store.prefetchRealTime();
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
      oldWidget.store.detachView();
      _attachStore(widget.store);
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
    widget.store.detachView();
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
            ),
            if (widget.showRealTimeButton)
              Positioned(
                top: 12,
                left: 12,
                // Deixa livre o espaço dos botões do canto direito do mapa.
                right: 176,
                child: SafeArea(
                  bottom: false,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _RealTimeButton(
                      label: widget.realTimeLabel ?? widget.realTimeTooltip,
                      active: store.isRealTime,
                      onTap: store.loading ? null : store.toggleRealTime,
                    ),
                  ),
                ),
              ),
            if (store.loading)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(minHeight: 3),
              ),
            if (widget.showSummary)
              Positioned(
                left: 0,
                right: 0,
                bottom: 28,
                child: Center(child: _Summary(store: store)),
              ),
          ],
        );
      },
    );
  }
}

/// Selo do tempo real ou resumo do trajeto, sobre o mapa.
class _Summary extends StatelessWidget {
  const _Summary({required this.store});

  final TrajetoStore store;

  @override
  Widget build(BuildContext context) {
    return Observer(builder: (context) {
      final List<Widget> items;
      if (store.isRealTime) {
        final at = store.atualizadoEm;
        if (at == null) return const SizedBox.shrink();
        items = [
          _LiveDot(active: !store.refreshing),
          Text('Ao vivo', style: _bold(context)),
          Text('${store.pontos.length} representantes'),
          Text(store.refreshing
              ? 'atualizando...'
              : 'atualizado às ${TrajetoFormat.clock(at)}'),
        ];
      } else {
        final resumo = store.resumo;
        if (resumo.isEmpty) return const SizedBox.shrink();
        items = [
          _Item(Icons.route, TrajetoFormat.distance(resumo.distanciaMetros)),
          _Item(Icons.schedule, TrajetoFormat.duration(resumo.duracao)),
          _Item(
            Icons.pause_circle,
            '${resumo.paradas.length} paradas'
            '${resumo.paradas.isEmpty ? '' : ' (${TrajetoFormat.duration(resumo.tempoParado)})'}',
          ),
          Tooltip(
            message: '${resumo.recebidos} recebidos, '
                '${resumo.descartados} descartados (saltos de GPS/duplicados)',
            child: _Item(Icons.place, '${resumo.pontos.length} pontos'),
          ),
        ];
      }

      final theme = Theme.of(context);
      return Material(
        elevation: 3,
        color: theme.colorScheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: DefaultTextStyle.merge(
            style: theme.textTheme.bodySmall,
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: items,
            ),
          ),
        ),
      );
    });
  }

  static TextStyle? _bold(BuildContext context) => Theme.of(context)
      .textTheme
      .bodySmall
      ?.copyWith(fontWeight: FontWeight.w600);
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 4),
        Text(label),
      ],
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? Colors.red : Colors.red.withValues(alpha: 0.35),
      ),
    );
  }
}

/// Botão com texto para ligar/desligar a localização atual, no mesmo estilo
/// dos botões redondos do mapa (fundo primário quando ativo).
class _RealTimeButton extends StatelessWidget {
  const _RealTimeButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background =
        active ? scheme.primary : scheme.surface.withValues(alpha: 0.94);
    final foreground = active ? scheme.onPrimary : scheme.onSurface;

    return Semantics(
      button: true,
      toggled: active,
      child: Material(
        color: background,
        elevation: 2,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
