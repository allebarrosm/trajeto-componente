import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:trajeto/trajeto.dart';

/// Demonstração do componente de Trajeto com o [TrajetoSimulador]: nenhuma
/// chamada sai para a API real.
void main() => runApp(const TrajetoExampleApp());

/// O que o simulador mostra.
enum Cenario {
  /// 13 representantes com um dia de trabalho completo (trajeto + ao vivo).
  diaDeTrabalho('Dia de trabalho'),

  /// 32 representantes mandando a posição de 1 s em 1 s até 12 h em 12 h.
  intervalos('Intervalos de captura (1 s a 12 h)');

  const Cenario(this.titulo);
  final String titulo;
}

class TrajetoExampleApp extends StatefulWidget {
  const TrajetoExampleApp({super.key});

  @override
  State<TrajetoExampleApp> createState() => _TrajetoExampleAppState();
}

class _TrajetoExampleAppState extends State<TrajetoExampleApp> {
  Cenario _cenario = Cenario.diaDeTrabalho;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Trajeto (simulação)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF07429A),
        useMaterial3: true,
      ),
      // Trocar de cenário recria a página (simulador e store novos).
      home: TrajetoExamplePage(
        key: ValueKey(_cenario),
        cenario: _cenario,
        onCenario: (c) => setState(() => _cenario = c),
      ),
    );
  }
}

class TrajetoExamplePage extends StatefulWidget {
  const TrajetoExamplePage({
    super.key,
    required this.cenario,
    required this.onCenario,
  });

  final Cenario cenario;
  final ValueChanged<Cenario> onCenario;

  @override
  State<TrajetoExamplePage> createState() => _TrajetoExamplePageState();
}

class _TrajetoExamplePageState extends State<TrajetoExamplePage> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  bool get _intervalos => widget.cenario == Cenario.intervalos;

  late final TrajetoSimulador _simulador = _intervalos
      ? TrajetoSimulador.intervalos()
      : TrajetoSimulador(latencia: const Duration(milliseconds: 700));

  late final TrajetoStore _store = TrajetoStore(
    repository: TrajetoRepository(_simulador),
    onError: (m) => _snack(m, error: true),
    onMessage: _snack,
    // Mais curto que o padrão (30 s): no cenário de intervalos consulta a
    // cada 1 s para o representante de 1 s andar na tela.
    autoRefresh: Duration(seconds: _intervalos ? 1 : 10),
  );

  @override
  void initState() {
    super.initState();
    if (_intervalos) {
      _store.loadRealTime();
      return;
    }
    final ontem = DateTime.now().subtract(const Duration(days: 1));
    final rep = _simulador.representantes.first;
    _store.load(TrajetoFiltro(
      agentCode: rep.codigo,
      agentName: rep.nome,
      date: DateTime(ontem.year, ontem.month, ontem.day),
    ));
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  void _snack(String message, {bool error = false}) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red.shade700 : null,
      ));
  }

  Future<void> _openFilter() async {
    var filtro = _store.filtro;
    final aplicado = await showDialog<TrajetoFiltro>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Filtro do trajeto'),
          content: SizedBox(
            width: 380,
            child: TrajetoFilterFields(
              filtro: filtro,
              onChanged: (value) => setDialogState(() => filtro = value),
              agentField: DropdownButtonFormField<String>(
                initialValue: filtro.agentCode,
                decoration: const InputDecoration(labelText: 'Representante'),
                items: [
                  for (final rep in _simulador.representantes)
                    DropdownMenuItem(
                      value: rep.codigo,
                      child: Text('${rep.codigo} - ${rep.nome}'),
                    ),
                ],
                onChanged: (codigo) {
                  final rep = _simulador.representantes
                      .firstWhere((r) => r.codigo == codigo);
                  setDialogState(() => filtro = filtro.copyWith(
                        agentCode: rep.codigo,
                        agentName: rep.nome,
                      ));
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final error = filtro.validate();
                if (error != null) {
                  _snack(error, error: true);
                  return;
                }
                Navigator.pop(context, filtro);
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (aplicado != null) await _store.load(aplicado);
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        appBar: AppBar(
          title: Observer(builder: (_) {
            final filtro = _store.filtro;
            final subtitle = _store.isRealTime
                ? _intervalos
                    ? 'Ao vivo • 32 representantes, de 1 s a 12 h'
                    : 'Localização atual (simulada)'
                : filtro.date == null
                    ? 'Sem filtro'
                    : '${filtro.agentName} • ${TrajetoFormat.date(filtro.date!)}';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Trajeto'),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            );
          }),
          actions: [
            IconButton(
              tooltip: 'Filtro',
              icon: const Icon(Icons.filter_alt),
              onPressed: _openFilter,
            ),
            PopupMenuButton<String>(
              tooltip: 'Simulação',
              onSelected: (value) {
                if (value == 'falha') {
                  setState(() => _simulador.falhar = !_simulador.falhar);
                  return;
                }
                final cenario = Cenario.values.byName(value);
                if (cenario != widget.cenario) widget.onCenario(cenario);
              },
              itemBuilder: (_) => [
                for (final c in Cenario.values)
                  CheckedPopupMenuItem(
                    value: c.name,
                    checked: c == widget.cenario,
                    child: Text(c.titulo),
                  ),
                const PopupMenuDivider(),
                CheckedPopupMenuItem(
                  value: 'falha',
                  checked: _simulador.falhar,
                  child: const Text('Simular falha da API'),
                ),
              ],
            ),
          ],
        ),
        // Sem agrupamento nos intervalos: cada pino com o nome à vista.
        body: TrajetoBody(store: _store, clustering: !_intervalos),
      ),
    );
  }
}
