import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;

/// Tipo de tarefa executada pelo backend Gemini.
enum GeminiBackendTipo { observacoes, pdf }

class GeminiBackendResposta {
  final Map<String, dynamic> resultado;
  final String textoBruto;
  final String modelo;
  final int tentativas;

  const GeminiBackendResposta({
    required this.resultado,
    required this.textoBruto,
    required this.modelo,
    required this.tentativas,
  });
}

class GeminiBackendException implements Exception {
  final String mensagem;
  final int? statusCode;
  final String? codigo;

  const GeminiBackendException(
    this.mensagem, {
    this.statusCode,
    this.codigo,
  });

  @override
  String toString() => mensagem;
}

/// Faz a ponte autenticada entre o app e a Cloud Function.
/// A chave da API Gemini nunca é lida nem armazenada neste serviço.
class GeminiBackendService {
  const GeminiBackendService();

  static const String _regiao = 'southamerica-east1';
  static const String _nomeFuncao = 'consultarGemini';

  Uri _obterEndpoint() {
    final projectId = Firebase.app().options.projectId.trim();
    if (projectId.isEmpty) {
      throw const GeminiBackendException(
        'O Firebase não informou o ID do projeto. Confira firebase_options.dart.',
      );
    }

    return Uri.https(
      '$_regiao-$projectId.cloudfunctions.net',
      '/$_nomeFuncao',
    );
  }

  Future<GeminiBackendResposta> gerarJson({
    required String prompt,
    required bool priorizarVelocidade,
    required GeminiBackendTipo tipo,
    List<int>? bytesPdf,
  }) async {
    if (prompt.trim().isEmpty) {
      throw const GeminiBackendException('O prompt enviado ao Gemini está vazio.');
    }
    if (tipo == GeminiBackendTipo.pdf && (bytesPdf == null || bytesPdf.isEmpty)) {
      throw const GeminiBackendException('O PDF enviado para análise está vazio.');
    }

    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      throw const GeminiBackendException(
        'Não há usuário autenticado no Firebase. Entre novamente no aplicativo para consultar o Gemini.',
        codigo: 'USUARIO_NAO_AUTENTICADO',
      );
    }

    final endpoint = _obterEndpoint();
    final payload = <String, dynamic>{
      'tipo': tipo == GeminiBackendTipo.pdf ? 'pdf' : 'observacoes',
      'estrategia': priorizarVelocidade ? 'rapida' : 'precisa',
      'prompt': prompt,
      if (bytesPdf != null) 'pdfBase64': base64Encode(bytesPdf),
    };

    Future<http.Response> enviar({required bool atualizarToken}) async {
      final token = await usuario.getIdToken(atualizarToken);
      if (token == null || token.trim().isEmpty) {
        throw const GeminiBackendException(
          'Não foi possível obter o token de autenticação do Firebase. Faça login novamente.',
          codigo: 'TOKEN_AUSENTE',
        );
      }

      return http
          .post(
            endpoint,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(
            tipo == GeminiBackendTipo.pdf
                ? const Duration(seconds: 240)
                : const Duration(seconds: 90),
          );
    }

    try {
      var response = await enviar(atualizarToken: false);
      // Um token expirado pode ser renovado automaticamente e reenviado uma vez.
      if (response.statusCode == 401) {
        response = await enviar(atualizarToken: true);
      }

      Map<String, dynamic>? corpo;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) corpo = decoded;
      } on FormatException {
        corpo = null;
      }

      if (response.statusCode != 200) {
        final codigo = corpo?['codigo']?.toString();
        final mensagemServidor = corpo?['mensagem']?.toString();
        final mensagem =
            mensagemServidor?.trim().isNotEmpty == true
                ? mensagemServidor!.trim()
                : 'O serviço seguro do Gemini respondeu com HTTP ${response.statusCode}.';
        throw GeminiBackendException(
          mensagem,
          statusCode: response.statusCode,
          codigo: codigo,
        );
      }

      final resultado = corpo?['resultado'];
      if (resultado is! Map) {
        throw const GeminiBackendException(
          'O servidor respondeu, mas não retornou um objeto JSON válido do Gemini.',
          codigo: 'RESPOSTA_INVALIDA',
        );
      }

      return GeminiBackendResposta(
        resultado: Map<String, dynamic>.from(resultado),
        textoBruto: corpo?['textoBruto']?.toString() ?? '',
        modelo: corpo?['modelo']?.toString() ?? 'modelo não informado',
        tentativas: (corpo?['tentativas'] as num?)?.toInt() ?? 1,
      );
    } on TimeoutException {
      throw const GeminiBackendException(
        'A consulta ao serviço seguro do Gemini excedeu o tempo limite. O aplicativo usará a interpretação local quando possível.',
        codigo: 'TIMEOUT_CLIENTE',
      );
    } on GeminiBackendException {
      rethrow;
    } catch (erro) {
      throw GeminiBackendException(
        'Não foi possível acessar o serviço seguro do Gemini: $erro',
        codigo: 'FALHA_COMUNICACAO',
      );
    }
  }
}
