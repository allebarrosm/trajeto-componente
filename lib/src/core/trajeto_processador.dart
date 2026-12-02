import 'dart:math' as math;

import 'trajeto_ponto.dart';

/// Lugar onde o representante ficou parado (visita, almoço...).
class TrajetoParada {
  const TrajetoParada({
    required this.ponto,
    required this.inicio,
    required this.fim,
    required this.quantidade,
  });

  /// Centro dos pontos capturados durante a parada.
  final TrajetoPonto ponto;
  final DateTime inicio;
  final DateTime fim;

  /// Quantos pontos de GPS foram resumidos nesta parada.
  final int quantidade;

  Duration get duracao => fim.difference(inicio);
}

/// Pedaço contínuo da linha. [semSinal] liga dois pontos separados por um
/// buraco de captura (GPS desligado, sem internet...): o caminho real entre
/// eles é desconhecido, então é desenhado tracejado/cinza.
class TrajetoTrecho {
  const TrajetoTrecho(this.pontos, {this.semSinal = false});

  final List<TrajetoPonto> pontos;
  final bool semSinal;
}

/// Resultado de [TrajetoProcessador.processar].
class TrajetoProcessado {
  const TrajetoProcessado({
    required this.pontos,
    required this.marcadores,
    required this.paradas,
    required this.trechos,
    required this.descartados,
    required this.distanciaMetros,
    required this.recebidos,
  });

  static const vazio = TrajetoProcessado(
    pontos: [],
    marcadores: [],
    paradas: [],
    trechos: [],
    descartados: 0,
    distanciaMetros: 0,
    recebidos: 0,
  );

  /// Pontos limpos, em ordem cronológica (a linha passa por todos).
  final List<TrajetoPonto> pontos;

  /// Pontos intermediários que viram marcador (espaçados; início, fim e
  /// paradas têm marcador próprio).
  final List<TrajetoPonto> marcadores;

  final List<TrajetoParada> paradas;
  final List<TrajetoTrecho> trechos;

  /// Pontos que vieram da API.
  final int recebidos;

  /// Saltos de GPS e duplicados removidos.
  final int descartados;

  final double distanciaMetros;

  TrajetoPonto? get inicio => pontos.isEmpty ? null : pontos.first;
  TrajetoPonto? get fim => pontos.isEmpty ? null : pontos.last;

  Duration get duracao {
    final a = inicio?.dataHoraCaptura;
    final b = fim?.dataHoraCaptura;
    if (a == null || b == null) return Duration.zero;
    return b.difference(a);
  }

  Duration get tempoParado =>
      paradas.fold(Duration.zero, (total, p) => total + p.duracao);

  bool get isEmpty => pontos.isEmpty;
}

/// Limpa e organiza os pontos de GPS para o desenho do trajeto.
///
/// Os apps antigos plotavam cada ponto cru: um representante parado 40 min
/// num cliente virava uma "bola" de 40 marcadores, um salto de GPS de 3 km
/// riscava o mapa e um buraco de sinal virava uma reta como se fosse caminho.
///
/// É Dart puro (sem Flutter) para ser testado isolado.
class TrajetoProcessador {
  const TrajetoProcessador({
    this.raioParadaMetros = 50,
    this.tempoMinimoParada = const Duration(minutes: 5),
    this.velocidadeMaximaKmh = 150,
    this.intervaloSemSinal = const Duration(minutes: 20),
    this.distanciaEntreMarcadores = 150,
    this.distanciaMinimaMetros = 8,
  });

  /// Pontos a até esta distância do primeiro da sequência contam como o
  /// mesmo lugar (o GPS parado "passeia" alguns metros).
  final double raioParadaMetros;

  /// Tempo no mesmo lugar para virar parada.
  final Duration tempoMinimoParada;

  /// Acima disso o ponto é considerado salto de GPS (se o seguinte voltar
  /// para perto do anterior).
  final double velocidadeMaximaKmh;

  /// Intervalo sem captura que separa a linha em trecho "sem sinal".
  final Duration intervaloSemSinal;

  /// Distância mínima entre dois marcadores intermediários. A linha continua
  /// passando por todos os pontos; isso só evita marcadores empilhados.
  final double distanciaEntreMarcadores;

  /// Pontos mais próximos que isso do anterior são ruído e saem.
  final double distanciaMinimaMetros;

  /// [pontos] deve vir em ordem cronológica (o repositório já ordena).
  TrajetoProcessado processar(List<TrajetoPonto> pontos) {
    if (pontos.isEmpty) return TrajetoProcessado.vazio;

    final semSaltos = _removerSaltos(_removerDuplicados(pontos));
    final (limpos, paradas) = _agruparParadas(semSaltos);
    final fimParada = Map<TrajetoPonto, DateTime>.identity()
      ..addEntries(paradas.map((p) => MapEntry(p.ponto, p.fim)));
    final trechos = _trechos(limpos, fimParada);

    var distancia = 0.0;
    for (var i = 1; i < limpos.length; i++) {
      distancia += distanciaMetros(limpos[i - 1], limpos[i]);
    }

    return TrajetoProcessado(
      pontos: limpos,
      marcadores: _marcadores(limpos, paradas),
      paradas: paradas,
      trechos: trechos,
      recebidos: pontos.length,
      descartados: pontos.length - semSaltos.length,
      distanciaMetros: distancia,
    );
  }

  /// Mesmo horário e mesma coordenada (o app reenvia quando a fila falha).
  List<TrajetoPonto> _removerDuplicados(List<TrajetoPonto> pontos) {
    final vistos = <String>{};
    return [
      for (final p in pontos)
        if (vistos.add('${p.dataHoraCaptura}|${p.latitude}|${p.longitude}')) p,
    ];
  }

  /// Ponto isolado longe demais. Duas formas de reconhecer:
  ///
  /// - chegar nele e voltar dele exigiriam velocidade impossível, mas
  ///   anterior -> seguinte é plausível;
  /// - ele está longe dos dois vizinhos (ida e volta de mais de 1 km), que
  ///   estão perto entre si, num "bico" rápido demais para ser real.
  List<TrajetoPonto> _removerSaltos(List<TrajetoPonto> pontos) {
    if (pontos.length < 3) return pontos;
    final result = <TrajetoPonto>[pontos.first];
    for (var i = 1; i < pontos.length; i++) {
      final atual = pontos[i];
      final anterior = result.last;
      final proximo = i + 1 < pontos.length ? pontos[i + 1] : null;
      if (proximo != null && _isSalto(anterior, atual, proximo)) continue;
      result.add(atual);
    }
    return result;
  }

  bool _isSalto(TrajetoPonto a, TrajetoPonto b, TrajetoPonto c) {
    final ida = _velocidadeKmh(a, b);
    final volta = _velocidadeKmh(b, c);
    final direto = _velocidadeKmh(a, c);
    if (ida > velocidadeMaximaKmh &&
        volta > velocidadeMaximaKmh &&
        direto <= velocidadeMaximaKmh) {
      return true;
    }

    final mIda = distanciaMetros(a, b);
    final mVolta = distanciaMetros(b, c);
    final mDireto = distanciaMetros(a, c);
    final menor = math.min(mIda, mVolta);
    return menor > 1000 &&
        mDireto < menor / 3 &&
        math.max(ida, volta) > velocidadeMaximaKmh / 3;
  }

  (List<TrajetoPonto>, List<TrajetoParada>) _agruparParadas(
    List<TrajetoPonto> pontos,
  ) {
    final limpos = <TrajetoPonto>[];
    final paradas = <TrajetoParada>[];

    var i = 0;
    while (i < pontos.length) {
      final ancora = pontos[i];
      var j = i + 1;
      while (j < pontos.length &&
          distanciaMetros(ancora, pontos[j]) <= raioParadaMetros) {
        j++;
      }
      final grupo = pontos.sublist(i, j);
      final inicio = grupo.first.dataHoraCaptura;
      final fim = grupo.last.dataHoraCaptura;

      if (grupo.length > 1 &&
          inicio != null &&
          fim != null &&
          fim.difference(inicio) >= tempoMinimoParada) {
        final centro = _centro(grupo);
        // Entra e sai do mesmo ponto: a linha fica limpa no lugar da "bola".
        limpos.add(centro);
        paradas.add(TrajetoParada(
          ponto: centro,
          inicio: inicio,
          fim: fim,
          quantidade: grupo.length,
        ));
      } else {
        for (final p in grupo) {
          if (limpos.isEmpty ||
              distanciaMetros(limpos.last, p) >= distanciaMinimaMetros) {
            limpos.add(p);
          }
        }
      }
      i = j;
    }

    // O último ponto é onde o representante está: nunca some.
    final ultimo = pontos.last;
    if (limpos.isNotEmpty &&
        paradas.lastOrNull?.ponto != limpos.last &&
        limpos.last != ultimo) {
      limpos.add(ultimo);
    }
    return (limpos, paradas);
  }

  /// [fimParada]: o ponto de uma parada carrega o horário de chegada; o
  /// buraco de sinal conta a partir da saída.
  List<TrajetoTrecho> _trechos(
    List<TrajetoPonto> pontos,
    Map<TrajetoPonto, DateTime> fimParada,
  ) {
    if (pontos.length < 2) return const [];
    final trechos = <TrajetoTrecho>[];
    var atual = <TrajetoPonto>[pontos.first];
    for (var i = 1; i < pontos.length; i++) {
      final a = pontos[i - 1];
      final b = pontos[i];
      final da = fimParada[a] ?? a.dataHoraCaptura;
      final db = b.dataHoraCaptura;
      final buraco = da != null &&
          db != null &&
          db.difference(da) > intervaloSemSinal &&
          distanciaMetros(a, b) > raioParadaMetros;
      if (buraco) {
        if (atual.length > 1) trechos.add(TrajetoTrecho(atual));
        trechos.add(TrajetoTrecho([a, b], semSinal: true));
        atual = <TrajetoPonto>[b];
      } else {
        atual.add(b);
      }
    }
    if (atual.length > 1) trechos.add(TrajetoTrecho(atual));
    return trechos;
  }

  List<TrajetoPonto> _marcadores(
    List<TrajetoPonto> pontos,
    List<TrajetoParada> paradas,
  ) {
    if (pontos.length < 3) return const [];
    final emParada = Set<TrajetoPonto>.identity()
      ..addAll(paradas.map((p) => p.ponto));
    final result = <TrajetoPonto>[];
    var referencia = pontos.first;
    for (var i = 1; i < pontos.length - 1; i++) {
      final p = pontos[i];
      if (emParada.contains(p)) {
        referencia = p;
        continue;
      }
      if (distanciaMetros(referencia, p) >= distanciaEntreMarcadores) {
        result.add(p);
        referencia = p;
      }
    }
    return result;
  }

  TrajetoPonto _centro(List<TrajetoPonto> grupo) {
    var lat = 0.0;
    var lon = 0.0;
    for (final p in grupo) {
      lat += p.latitude;
      lon += p.longitude;
    }
    final base = grupo.first;
    return TrajetoPonto(
      id: base.id,
      codRepres: base.codRepres,
      nome: base.nome,
      dataHoraCaptura: base.dataHoraCaptura,
      dataHoraAtualizacao: base.dataHoraAtualizacao,
      idRegistro: base.idRegistro,
      latitude: lat / grupo.length,
      longitude: lon / grupo.length,
    );
  }

  double _velocidadeKmh(TrajetoPonto a, TrajetoPonto b) {
    final da = a.dataHoraCaptura;
    final db = b.dataHoraCaptura;
    if (da == null || db == null) return 0;
    final segundos = db.difference(da).inSeconds.abs();
    final metros = distanciaMetros(a, b);
    // Mesmo segundo: só é salto se estiver longe.
    if (segundos == 0) return metros > 200 ? double.infinity : 0;
    return metros / segundos * 3.6;
  }

  /// Distância em metros (haversine).
  static double distanciaMetros(TrajetoPonto a, TrajetoPonto b) {
    const raioTerra = 6371000.0;
    final lat1 = a.latitude * math.pi / 180;
    final lat2 = b.latitude * math.pi / 180;
    final dLat = lat2 - lat1;
    final dLon = (b.longitude - a.longitude) * math.pi / 180;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * raioTerra * math.asin(math.min(1, math.sqrt(h)));
  }
}
