import 'dart:convert';
import 'dart:math' as math;

import '../core/trajeto_format.dart';
import 'trajeto_api.dart';

/// Representante fictício usado pelo [TrajetoSimulador].
class TrajetoSimuladorRepresentante {
  const TrajetoSimuladorRepresentante(
    this.codigo,
    this.nome,
    this.latitude,
    this.longitude, {
    this.semDados = false,
    this.intervaloCaptura,
  });

  final String codigo;
  final String nome;

  /// Base (casa/escritório) de onde o dia começa e termina.
  final double latitude;
  final double longitude;

  /// Sem nenhum ponto (testa o aviso de "sem trajeto").
  final bool semDados;

  /// De quanto em quanto tempo o aparelho manda a posição na localização
  /// atual. `null`: segue os pontos do dia (um por minuto). Com valor, o
  /// representante roda sem parar num circuito de quarteirões em volta da
  /// base e a posição só muda quando vence o intervalo (1 s, 30 s, 1 h...).
  final Duration? intervaloCaptura;
}

/// [TrajetoApi] em memória que gera dados realistas para teste e demonstração.
///
/// Cada representante tem um dia de trabalho determinístico (mesmo
/// representante + mesmo dia = mesmos pontos), com:
///
/// - deslocamentos "pelas ruas" (trechos em L) a 20–45 km/h, um ponto/minuto;
/// - visitas a clientes de 10–50 min até ~17h e almoço de ~1 h (o GPS parado
///   "passeia" alguns metros, como no aparelho real);
/// - um buraco de sinal de ~30 min à tarde;
/// - e, com [ruido] ligado, o que chega da API de verdade: saltos de GPS de
///   alguns km, pontos duplicados, alguns fora de ordem e coordenadas ora em
///   texto com vírgula (`"-23,55"`), ora em número.
///
/// A localização atual ([getUltimaLocalizacao]) segue o mesmo dia no horário
/// do [clock]. Fora do expediente (08h–18h) o dia é repetido em loop, para a
/// demonstração sempre ter gente andando.
class TrajetoSimulador implements TrajetoApi {
  TrajetoSimulador({
    this.seed = 7,
    this.latencia = const Duration(milliseconds: 250),
    this.ruido = true,
    this.falhar = false,
    DateTime Function()? clock,
    List<TrajetoSimuladorRepresentante>? representantes,
  })  : _clock = clock ?? DateTime.now,
        representantes = representantes ?? representantesPadrao;

  /// Cenário de intervalos de captura: [quantidade] representantes (32 por
  /// padrão) espalhados pela Grande SP, cada um mandando a posição num ritmo
  /// diferente — 1 s, 2 s, 5 s, 10 s, 30 s, 1 min, 5 min, 10 min, 1 h... até
  /// 12 h. O nome mostra o intervalo (`R01 · 1 s`). Use com
  /// `TrajetoStore(autoRefresh: Duration(seconds: 1))` para ver o de 1 s
  /// andando.
  factory TrajetoSimulador.intervalos({
    int quantidade = 32,
    int seed = 7,
    Duration latencia = const Duration(milliseconds: 100),
    DateTime Function()? clock,
  }) {
    const centroLat = -23.5505;
    const centroLon = -46.6333;
    const raioMetros = 25000.0;
    final reps = <TrajetoSimuladorRepresentante>[];
    for (var i = 0; i < quantidade; i++) {
      final intervalo = intervalosPadrao[i % intervalosPadrao.length];
      // Espiral (ângulo de ouro): espalha sem sobrepor.
      final r = raioMetros * math.sqrt((i + 0.5) / quantidade);
      final angulo = i * 2.399963;
      final (dLat, dLon) =
          _metros(r * math.cos(angulo), r * math.sin(angulo), centroLat);
      final n = (i + 1).toString().padLeft(2, '0');
      reps.add(TrajetoSimuladorRepresentante(
        '${200 + i + 1}',
        'R$n · ${rotuloIntervalo(intervalo)}',
        centroLat + dLat,
        centroLon + dLon,
        intervaloCaptura: intervalo,
      ));
    }
    return TrajetoSimulador(
      seed: seed,
      latencia: latencia,
      clock: clock,
      representantes: reps,
    );
  }

  /// Ritmos do cenário [TrajetoSimulador.intervalos], do mais rápido ao
  /// mais lento.
  static const List<Duration> intervalosPadrao = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 15),
    Duration(seconds: 20),
    Duration(seconds: 30),
    Duration(seconds: 45),
    Duration(minutes: 1),
    Duration(seconds: 90),
    Duration(minutes: 2),
    Duration(minutes: 3),
    Duration(minutes: 4),
    Duration(minutes: 5),
    Duration(minutes: 7),
    Duration(minutes: 10),
    Duration(minutes: 12),
    Duration(minutes: 15),
    Duration(minutes: 20),
    Duration(minutes: 25),
    Duration(minutes: 30),
    Duration(minutes: 40),
    Duration(minutes: 45),
    Duration(minutes: 50),
    Duration(hours: 1),
    Duration(minutes: 90),
    Duration(hours: 2),
    Duration(hours: 3),
    Duration(hours: 4),
    Duration(hours: 6),
    Duration(hours: 8),
    Duration(hours: 12),
  ];

  /// `1 s`, `90 s`, `5 min`, `1 h`, `1h30`.
  static String rotuloIntervalo(Duration d) {
    if (d.inSeconds < 60 || d.inSeconds % 60 != 0) return '${d.inSeconds} s';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    final m = d.inMinutes % 60;
    return m == 0
        ? '${d.inHours} h'
        : '${d.inHours}h${m.toString().padLeft(2, '0')}';
  }

  final int seed;

  /// Atraso de cada resposta (simula a rede).
  final Duration latencia;

  /// Saltos, duplicados, ordem trocada e formatos mistos de coordenada.
  final bool ruido;

  /// Devolve falha em todas as chamadas.
  bool falhar;

  final DateTime Function() _clock;
  final List<TrajetoSimuladorRepresentante> representantes;

  int chamadasTrajeto = 0;
  int chamadasUltimaLocalizacao = 0;

  final Map<String, List<_Ponto>> _dias = {};

  static const List<TrajetoSimuladorRepresentante> representantesPadrao = [
    TrajetoSimuladorRepresentante('101', 'Ana Souza', -23.5505, -46.6333),
    TrajetoSimuladorRepresentante('102', 'Bruno Lima', -23.6639, -46.5383),
    TrajetoSimuladorRepresentante('103', 'Carla Mendes', -23.5329, -46.7920),
    TrajetoSimuladorRepresentante('104', 'Diego Rocha', -23.4628, -46.5333),
    TrajetoSimuladorRepresentante('105', 'Elisa Prado', -22.9099, -47.0626),
    TrajetoSimuladorRepresentante('106', 'Fábio Nunes', -23.1857, -46.8978),
    TrajetoSimuladorRepresentante('107', 'Gabriela Reis', -23.5015, -47.4526),
    TrajetoSimuladorRepresentante('108', 'Henrique Alves', -23.9608, -46.3336),
    TrajetoSimuladorRepresentante('109', 'Isabela Costa', -23.1896, -45.8841),
    TrajetoSimuladorRepresentante('110', 'João Pedro Melo', -22.7253, -47.6492),
    TrajetoSimuladorRepresentante('111', 'Karina Duarte', -21.1775, -47.8103),
    TrajetoSimuladorRepresentante('112', 'Lucas Teixeira', -23.5874, -46.6576),
    TrajetoSimuladorRepresentante('113', 'Marcos (sem GPS)', -23.5, -46.6,
        semDados: true),
  ];

  static const int _inicioExpediente = 8 * 60;
  static const int _fimExpediente = 18 * 60;

  @override
  Future<TrajetoResponse> getTrajeto(Map<String, String> params) async {
    chamadasTrajeto++;
    await Future<void>.delayed(latencia);
    if (falhar) {
      return const TrajetoResponse.failure('Falha simulada no trajeto.');
    }

    final rep = _representante(params['codRepres']);
    final inicio = DateTime.tryParse(params['dataInicial'] ?? '');
    final fim = DateTime.tryParse(params['dataFinal'] ?? '');
    if (rep == null || rep.semDados || inicio == null || fim == null) {
      return const TrajetoResponse.ok('[]');
    }

    final agora = _clock();
    final dia = _dia(rep, DateTime(inicio.year, inicio.month, inicio.day));
    final pontos = [
      for (final p in dia)
        if (!p.hora.isBefore(inicio) &&
            !p.hora.isAfter(fim) &&
            !p.hora.isAfter(agora))
          p,
    ];

    final json = ruido
        ? _comRuido(rep, pontos)
        : [for (final p in pontos) _json(rep, p, p.hora)];
    return TrajetoResponse.ok(jsonEncode(json));
  }

  @override
  Future<TrajetoResponse> getUltimaLocalizacao(
      Map<String, String> params) async {
    chamadasUltimaLocalizacao++;
    await Future<void>.delayed(latencia);
    if (falhar) {
      return const TrajetoResponse.failure('Falha simulada na localização.');
    }

    final agora = _clock();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final momento = _momentoSimulado(agora);

    final result = <Map<String, dynamic>>[];
    for (final rep in representantes) {
      if (rep.semDados) continue;

      final intervalo = rep.intervaloCaptura;
      if (intervalo != null) {
        // Última captura = último múltiplo do intervalo, com a posição do
        // circuito naquele instante.
        final ms = agora.millisecondsSinceEpoch;
        final captura = DateTime.fromMillisecondsSinceEpoch(
            ms - ms % intervalo.inMilliseconds);
        final ponto = _posicaoCircuito(rep, captura);
        result.add(_json(rep, ponto, captura));
        continue;
      }

      final dia = _dia(rep, hoje);
      _Ponto? atual;
      for (final p in dia) {
        if (p.hora.isAfter(momento)) break;
        atual = p;
      }
      atual ??= dia.first;
      // A captura é "agora menos o atraso desde o último ponto".
      final atraso = momento.difference(atual.hora);
      result.add(_json(rep, atual, agora.subtract(atraso)));
    }
    return TrajetoResponse.ok(jsonEncode(result));
  }

  /// Horário do dia simulado: o próprio horário no expediente; fora dele o
  /// dia roda em loop (sempre tem gente andando na demonstração).
  static DateTime _momentoSimulado(DateTime t) {
    final dia = DateTime(t.year, t.month, t.day);
    final minutos = t.hour * 60 + t.minute;
    const duracao = _fimExpediente - _inicioExpediente;
    final simulado = minutos >= _inicioExpediente && minutos < _fimExpediente
        ? minutos
        : _inicioExpediente + minutos % duracao;
    return dia.add(Duration(
      minutes: simulado,
      seconds: t.second,
      milliseconds: t.millisecond,
    ));
  }

  /// Circuito de quarteirões (2 km x 1,2 km) em volta da base, a 40 km/h
  /// sem parar: ~11 m por segundo, então o de 1 s anda visivelmente na tela
  /// e os de 30 s/1 min/1 h "pulam". Cada representante começa num ponto
  /// diferente e metade roda no sentido contrário.
  static _Ponto _posicaoCircuito(
    TrajetoSimuladorRepresentante rep,
    DateTime t,
  ) {
    const largura = 2000.0;
    const altura = 1200.0;
    const perimetro = 2 * (largura + altura);
    const metrosPorSegundo = 40 / 3.6;
    final codigo = int.tryParse(rep.codigo) ?? 0;
    final fase = (codigo * 977) % perimetro;
    var s =
        (t.millisecondsSinceEpoch / 1000 * metrosPorSegundo + fase) % perimetro;
    if (codigo.isOdd) s = perimetro - s;

    double norte;
    double leste;
    if (s < largura) {
      norte = 0;
      leste = s;
    } else if (s < largura + altura) {
      norte = s - largura;
      leste = largura;
    } else if (s < 2 * largura + altura) {
      norte = altura;
      leste = largura - (s - largura - altura);
    } else {
      norte = altura - (s - 2 * largura - altura);
      leste = 0;
    }
    final (dLat, dLon) = _metros(norte, leste, rep.latitude);
    return _Ponto(t, rep.latitude + dLat, rep.longitude + dLon);
  }

  TrajetoSimuladorRepresentante? _representante(String? codigo) {
    final alvo = int.tryParse(codigo?.trim() ?? '');
    if (alvo == null) return null;
    for (final rep in representantes) {
      if (int.tryParse(rep.codigo) == alvo) return rep;
    }
    return null;
  }

  /// Dia completo (sem ruído), cacheado.
  List<_Ponto> _dia(TrajetoSimuladorRepresentante rep, DateTime dia) {
    final chave = '${rep.codigo}@${TrajetoFormat.date(dia)}';
    return _dias.putIfAbsent(chave, () => _gerarDia(rep, dia));
  }

  List<_Ponto> _gerarDia(TrajetoSimuladorRepresentante rep, DateTime dia) {
    final rnd = math.Random(
      seed * 31 +
          int.parse(rep.codigo) * 7919 +
          dia.year * 372 +
          dia.month * 31 +
          dia.day,
    );
    final pontos = <_Ponto>[];

    var t = dia.add(Duration(minutes: 7 * 60 + 50 + rnd.nextInt(20)));
    var lat = rep.latitude;
    var lon = rep.longitude;

    // Buraco de sinal: começa no primeiro deslocamento depois das 14h e dura
    // ~30 min (pega o fim do caminho e a chegada ao cliente).
    final duracaoBuraco = Duration(minutes: 25 + rnd.nextInt(10));
    DateTime? buracoInicio;
    DateTime? buracoFim;
    var almocou = false;

    void emitir(double la, double lo) {
      final ini = buracoInicio;
      final fimBuraco = buracoFim;
      if (ini != null &&
          fimBuraco != null &&
          !t.isBefore(ini) &&
          t.isBefore(fimBuraco)) {
        return;
      }
      pontos.add(_Ponto(t, la, lo));
    }

    void parar(int minutos, double raio) {
      for (var m = 0; m < minutos; m++) {
        final (dLat, dLon) = _metros(
          (rnd.nextDouble() * 2 - 1) * raio,
          (rnd.nextDouble() * 2 - 1) * raio,
          lat,
        );
        emitir(lat + dLat, lon + dLon);
        t = t.add(Duration(seconds: 50 + rnd.nextInt(20)));
      }
    }

    void irPara(double destLat, double destLon) {
      if (buracoInicio == null && t.hour >= 14) {
        buracoInicio = t.add(const Duration(minutes: 3));
        buracoFim = buracoInicio!.add(duracaoBuraco);
      }
      final kmh = 20 + rnd.nextDouble() * 25;
      final passo = kmh * 1000 / 60; // metros por minuto
      // Trecho em L: primeiro norte/sul, depois leste/oeste (ou o contrário).
      final latPrimeiro = rnd.nextBool();
      final alvos = latPrimeiro
          ? [(destLat, lon), (destLat, destLon)]
          : [(lat, destLon), (destLat, destLon)];
      for (final (aLat, aLon) in alvos) {
        while (true) {
          final (mNorte, mLeste) = _paraMetros(aLat - lat, aLon - lon, lat);
          final restante = math.sqrt(mNorte * mNorte + mLeste * mLeste);
          if (restante < 1) break;
          final fator = math.min(1.0, passo / restante);
          lat += (aLat - lat) * fator;
          lon += (aLon - lon) * fator;
          t = t.add(const Duration(minutes: 1));
          // Pequeno desvio lateral (o GPS nunca é uma reta perfeita).
          final (dLat, dLon) = _metros(
            (rnd.nextDouble() * 2 - 1) * 4,
            (rnd.nextDouble() * 2 - 1) * 4,
            lat,
          );
          emitir(lat + dLat, lon + dLon);
        }
      }
    }

    emitir(lat, lon);
    parar(3 + rnd.nextInt(5), 6);

    // Visitas até ~17h; depois volta para a base.
    final ultimaSaida =
        dia.add(Duration(minutes: 16 * 60 + 30 + rnd.nextInt(45)));
    while (t.isBefore(ultimaSaida)) {
      final angulo = rnd.nextDouble() * 2 * math.pi;
      final distancia = 1500 + rnd.nextDouble() * 5500;
      final (dLat, dLon) = _metros(
        math.cos(angulo) * distancia,
        math.sin(angulo) * distancia,
        rep.latitude,
      );
      irPara(rep.latitude + dLat, rep.longitude + dLon);
      parar(10 + rnd.nextInt(40), 12);
      if (!almocou && t.hour >= 12) {
        almocou = true;
        parar(50 + rnd.nextInt(20), 10);
      }
    }
    irPara(rep.latitude, rep.longitude);
    parar(3, 5);
    return pontos;
  }

  /// O que a API real devolve além do caminho "limpo".
  List<Map<String, dynamic>> _comRuido(
    TrajetoSimuladorRepresentante rep,
    List<_Ponto> pontos,
  ) {
    final rnd = math.Random(seed + pontos.length);
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < pontos.length; i++) {
      final p = pontos[i];
      // Salto de GPS (~3 km) em ~1% dos pontos, nunca nas pontas.
      if (i > 0 && i < pontos.length - 1 && rnd.nextDouble() < 0.01) {
        final (dLat, dLon) = _metros(3000, -2000, p.latitude);
        result.add(_json(
            rep, _Ponto(p.hora, p.latitude + dLat, p.longitude + dLon), p.hora,
            id: i));
        continue;
      }
      final item = _json(rep, p, p.hora, id: i);
      result.add(item);
      // Reenvio da fila: mesmo ponto duas vezes.
      if (rnd.nextDouble() < 0.02) result.add(Map.of(item));
    }
    // Alguns pares fora de ordem (o repositório reordena).
    for (var k = 0; k < result.length ~/ 40; k++) {
      final a = rnd.nextInt(result.length);
      final b = rnd.nextInt(result.length);
      final tmp = result[a];
      result[a] = result[b];
      result[b] = tmp;
    }
    return result;
  }

  Map<String, dynamic> _json(
    TrajetoSimuladorRepresentante rep,
    _Ponto p,
    DateTime captura, {
    int? id,
  }) {
    final texto = ruido && (id ?? 0).isEven;
    Object coord(double v) =>
        texto ? v.toStringAsFixed(6).replaceAll('.', ',') : v;
    return {
      'Id': id ?? int.parse(rep.codigo),
      'CodRepres': rep.codigo.padLeft(10, '0'),
      'Nome': rep.nome,
      'DataHoraCaptura': _iso(captura),
      'Latitude': coord(p.latitude),
      'Longitude': coord(p.longitude),
      'DataHoraAtualizacao': _iso(captura.add(const Duration(seconds: 20))),
      'IdRegistro': null,
    };
  }

  static String _iso(DateTime d) =>
      TrajetoFormat.apiDateTime(d).replaceFirst(' ', 'T');

  /// Metros (norte, leste) -> graus (lat, lon) perto da latitude [lat].
  static (double, double) _metros(double norte, double leste, double lat) {
    const m = 111320.0;
    return (norte / m, leste / (m * math.cos(lat * math.pi / 180)));
  }

  static (double, double) _paraMetros(double dLat, double dLon, double lat) {
    const m = 111320.0;
    return (dLat * m, dLon * m * math.cos(lat * math.pi / 180));
  }
}

class _Ponto {
  const _Ponto(this.hora, this.latitude, this.longitude);
  final DateTime hora;
  final double latitude;
  final double longitude;
}
