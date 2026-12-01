part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _EtapasCarregamentoMixin on _TelaComLog {
  /// Atualiza a mensagem visível durante a geração da escala.
  /// A pequena pausa permite que o Flutter pinte a nova etapa antes
  /// de iniciar a próxima operação assíncrona ou processamento.
  Future<void> _atualizarEtapaCarregamento(String etapa) async {
    if (!mounted) return;

    setState(() {
      etapaCarregamento = etapa;
    });
    debugPrint('[ESCALA][ETAPA] $etapa');

    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  void _adicionarAvisoGemini(String mensagem) {
    final texto = mensagem.trim();
    if (texto.isEmpty) return;

    final avisosAtuais =
    avisoGeminiCarregamento
        .split('\n\n')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    if (avisosAtuais.contains(texto)) return;

    avisosAtuais.add(texto);
    if (mounted) {
      setState(() {
        avisoGeminiCarregamento = avisosAtuais.join('\n\n');
      });
    }
    debugPrint('[GEMINI][AVISO] $texto');
  }

  void _registrarConsultaGemini(Map<String, dynamic>? resultado) {
    if (_geminiApiKey.trim().isEmpty) return;
    if (resultado != null) {
      _consultasGeminiConcluidas++;
    } else {
      _consultasGeminiComFallback++;
      _adicionarAvisoGemini(
        'O Gemini não conseguiu analisar uma ou mais observações. '
            'Para esses casos, o aplicativo está utilizando a interpretação local.',
      );
    }
  }

  void _atualizarResumoUsoGemini() {
    // Quando não há observações úteis, as próprias etapas de voluntários e
    // locais exibem avisos específicos informando que a consulta foi pulada.
    // Quando a API falha, _registrarConsultaGemini já mostra o aviso durante
    // o processamento, sem aguardar o fim do sorteio.
    if (_geminiApiKey.trim().isEmpty) return;
    if (_consultasGeminiConcluidas == 0 && _consultasGeminiComFallback == 0) {
      debugPrint('[GEMINI] Nenhuma consulta foi necessária nesta geração.');
    }
  }

}
