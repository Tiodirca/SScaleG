part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _LogEscalaMixin on _TelaGerarEscalaBase {
  dynamic _prepararDadoParaLog(Object? valor) {
    if (valor == null || valor is String || valor is num || valor is bool) {
      return valor;
    }
    if (valor is DateTime) return valor.toIso8601String();
    if (valor is Map) {
      return <String, dynamic>{
        for (final entrada in valor.entries)
          entrada.key.toString(): _prepararDadoParaLog(entrada.value),
      };
    }
    if (valor is Iterable) {
      return valor.map(_prepararDadoParaLog).toList();
    }
    return valor.toString();
  }

  // Imprime textos longos em blocos para facilitar a visualização no console.
  // A serialização do log é protegida: falha ao registrar dados nunca deve
  // ser confundida com falha da consulta ao Gemini.
  void _debugGemini(String titulo, Object? dados) {
    debugPrint('\n========== $titulo ==========');

    late final String texto;
    if (dados is String) {
      texto = dados;
    } else {
      try {
        texto = JsonEncoder.withIndent(
          '  ',
        ).convert(_prepararDadoParaLog(dados));
      } catch (erro) {
        texto =
        '$dados\n[AVISO] Não foi possível formatar os dados do log: $erro';
      }
    }

    const int tamanhoBloco = 800;
    for (int inicio = 0; inicio < texto.length; inicio += tamanhoBloco) {
      final int fim =
      (inicio + tamanhoBloco < texto.length)
          ? inicio + tamanhoBloco
          : texto.length;
      debugPrint(texto.substring(inicio, fim));
    }
  }

}
