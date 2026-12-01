part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _IntegracaoGeminiMixin on _TelaComEtapas {
  Future<Map<String, dynamic>?> _chamarGeminiJson(
      String prompt, {
        bool priorizarVelocidade = true,
      }) async {
    if (_geminiApiKey.trim().isEmpty) {
      debugPrint(
        '[GEMINI] API key não configurada. Será usada a interpretação local das observações.',
      );
      return null;
    }

    final modelos =
    priorizarVelocidade ? _modelosGeminiRapidos : _modelosGeminiPrecisos;
    debugPrint(
      '[GEMINI] Estratégia=${priorizarVelocidade ? 'velocidade' : 'interpretação detalhada'}; '
          'ordem de modelos=$modelos.',
    );

    for (int indiceModelo = 0; indiceModelo < modelos.length; indiceModelo++) {
      final modelo = modelos[indiceModelo];
      // No máximo uma repetição rápida no modelo principal em erros HTTP
      // temporários. Timeout troca imediatamente para o modelo alternativo.
      final maxTentativas = indiceModelo == 0 ? 2 : 1;
      final timeoutSegundos = modelo == 'gemini-3.5-flash-lite' ? 10 : 14;
      final thinkingLevel =
      modelo == 'gemini-3.5-flash-lite' ? 'MINIMAL' : 'LOW';

      for (int tentativa = 1; tentativa <= maxTentativas; tentativa++) {
        try {
          final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$modelo:generateContent',
          );

          final response = await http
              .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': _geminiApiKey.trim(),
            },
            body: jsonEncode({
              'systemInstruction': {
                'parts': [
                  {
                    'text':
                    'Você é um classificador rigoroso de regras para escala de voluntários. Extraia todas as restrições explícitas, principalmente turno exclusivo, frequência por mês, dias indisponíveis e locais permitidos/proibidos. Não trate preferência como proibição. Não invente regras. Antes de responder, confira se cada regra do texto foi representada na chave JSON correta. Retorne somente JSON válido.',
                  },
                ],
              },
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
                // O JSON esperado é pequeno. Limitar tokens e esforço de
                // pensamento reduz a latência sem retirar os campos exigidos.
                'maxOutputTokens': 2048,
                'thinkingConfig': {'thinkingLevel': thinkingLevel},
              },
            }),
          )
              .timeout(Duration(seconds: timeoutSegundos));

          if (response.statusCode != 200) {
            _debugGemini('ERRO NA RESPOSTA HTTP DO GEMINI', {
              'modelo': modelo,
              'tentativa': tentativa,
              'statusCode': response.statusCode,
              'body': response.body,
            });

            final erroTemporario = <int>{
              408,
              429,
              500,
              502,
              503,
              504,
            }.contains(response.statusCode);

            if (response.statusCode == 429) {
              debugPrint(
                '[GEMINI] HTTP 429: limite de uso ou cota atingida em $modelo. '
                    'Não haverá repetição nesse modelo; será tentado o modelo alternativo.',
              );
            }

            if (erroTemporario &&
                response.statusCode != 429 &&
                tentativa < maxTentativas) {
              final espera = Duration(
                milliseconds: 1500 + random.nextInt(1000),
              );
              debugPrint(
                '[GEMINI] Erro temporário. Nova tentativa em ${espera.inMilliseconds} ms.',
              );
              await _atualizarEtapaCarregamento(
                'O Gemini está temporariamente ocupado. Tentando novamente...',
              );
              await Future.delayed(espera);
              continue;
            }

            // Falhas de disponibilidade/endpoint do modelo permitem avançar
            // para a próxima opção. Erros de autenticação não serão mascarados.
            if (response.statusCode == 401 || response.statusCode == 403) {
              _adicionarAvisoGemini(
                'A chave do Gemini foi recusada (HTTP ${response.statusCode}). '
                    'Confira a chave e as permissões do projeto. O aplicativo '
                    'continuará com a interpretação local quando possível.',
              );
              return null;
            }
            if (indiceModelo < modelos.length - 1) {
              final proximoModelo = modelos[indiceModelo + 1];
              debugPrint(
                '[GEMINI] Não foi possível usar $modelo. Tentando $proximoModelo.',
              );
              await _atualizarEtapaCarregamento(
                'O modelo $modelo não respondeu corretamente. Tentando $proximoModelo...',
              );
              break;
            }

            return null;
          }

          final dynamic decodedBody = jsonDecode(response.body);
          if (decodedBody is! Map<String, dynamic>) {
            _debugGemini(
              'RESPOSTA DO GEMINI EM FORMATO INESPERADO',
              response.body,
            );
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final candidates = decodedBody['candidates'];
          if (candidates is! List || candidates.isEmpty) {
            _debugGemini('GEMINI NÃO RETORNOU CANDIDATOS', decodedBody);
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final firstCandidate = candidates.first;
          if (firstCandidate is! Map) {
            _debugGemini(
              'CANDIDATO DO GEMINI EM FORMATO INVÁLIDO',
              firstCandidate,
            );
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final content = firstCandidate['content'];
          final parts = content is Map ? content['parts'] : null;
          if (parts is! List || parts.isEmpty || parts.first is! Map) {
            _debugGemini('RESPOSTA DO GEMINI SEM TEXTO', decodedBody);
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final rawText = (parts.first as Map)['text']?.toString().trim() ?? '';
          if (rawText.isEmpty) {
            _debugGemini('GEMINI RETORNOU TEXTO VAZIO', decodedBody);
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          _debugGemini('TEXTO BRUTO RETORNADO PELO GEMINI ($modelo)', rawText);

          final cleanJson =
          rawText
              .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'^```\s*'), '')
              .replaceAll(RegExp(r'\s*```$'), '')
              .trim();

          final dynamic parsed = jsonDecode(cleanJson);
          if (parsed is Map<String, dynamic>) {
            return parsed;
          }

          _debugGemini('JSON DO GEMINI NÃO É UM OBJETO', parsed);
          if (indiceModelo < modelos.length - 1) break;
          return null;
        } on TimeoutException catch (e, stackTrace) {
          debugPrint(
            '[GEMINI] Timeout no modelo $modelo (tentativa $tentativa): $e',
          );
          debugPrintStack(stackTrace: stackTrace);

          // Não repete uma solicitação que já demorou demais. Vai direto
          // para o modelo alternativo, quando ainda houver um disponível.
          if (indiceModelo < modelos.length - 1) {
            debugPrint(
              '[GEMINI] Timeout em $modelo. Próxima opção: ${modelos[indiceModelo + 1]}.',
            );
            await _atualizarEtapaCarregamento(
              'A consulta ao $modelo demorou demais. Tentando ${modelos[indiceModelo + 1]}...',
            );
            break;
          }
          return null;
        } on FormatException catch (e, stackTrace) {
          debugPrint('[GEMINI] Resposta não contém JSON válido em $modelo: $e');
          debugPrintStack(stackTrace: stackTrace);
          if (indiceModelo < modelos.length - 1) break;
          return null;
        } catch (e, stackTrace) {
          debugPrint('[GEMINI] Falha na chamada HTTP com $modelo: $e');
          debugPrintStack(stackTrace: stackTrace);
          if (indiceModelo < modelos.length - 1) break;
          return null;
        }
      }
    }

    debugPrint(
      '[GEMINI] Todos os modelos falharam. As regras serão extraídas localmente quando possível.',
    );
    return null;
  }

}
