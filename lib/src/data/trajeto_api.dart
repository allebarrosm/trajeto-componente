/// Resposta crua da API, independente do cliente HTTP de cada app.
class TrajetoResponse {
  const TrajetoResponse.ok(this.body)
      : success = true,
        errorMessage = null;

  const TrajetoResponse.failure(this.errorMessage)
      : success = false,
        body = null;

  final bool success;

  /// Corpo JSON como texto.
  final String? body;

  final String? errorMessage;
}

/// Transporte usado pelo `TrajetoRepository`.
///
/// Cada app implementa em poucas linhas em cima do seu `ApiHelper`/`Api`. O
/// pacote não conhece token nem base URL: só entrega os parâmetros prontos.
abstract class TrajetoApi {
  /// `GET /api/representanteTrajeto/obterTrajeto`
  /// (`codRepres`, `dataInicial`, `dataFinal`).
  Future<TrajetoResponse> getTrajeto(Map<String, String> params);

  /// `GET /api/representanteTrajeto/obterUltimaLocalizacao` (`dataBase`).
  Future<TrajetoResponse> getUltimaLocalizacao(Map<String, String> params);
}

/// Resultado simples com mensagem de erro, no formato que os apps já usam.
class TrajetoResult<T> {
  const TrajetoResult.success(this.value) : errorMessage = null;

  const TrajetoResult.error(this.errorMessage) : value = null;

  final T? value;
  final String? errorMessage;

  bool get isSuccess => errorMessage == null;
}
