part of '../telas/geracao_escalas/tela_gerar_escala.dart';

class _RegraVagasCondicionaisLocal {
  final List<String> locaisCondicao;
  final int vagasQuandoAtendida;
  final int vagasQuandoNaoAtendida;

  const _RegraVagasCondicionaisLocal({
    required this.locaisCondicao,
    required this.vagasQuandoAtendida,
    required this.vagasQuandoNaoAtendida,
  });
}

class _RegraObservacaoIA {
  final List<String> locaisExclusivos;
  final List<String> locaisProibidos;
  final List<String> diasProibidos;
  final List<String> turnosProibidos;

  // Limite máximo de datas distintas em
  // que o voluntário pode ser escalado
  // em cada mês. Ex.: "uma vez por mês" => 1.
  final int? maximoEscalasPorMes;

  const _RegraObservacaoIA({
    this.locaisExclusivos = const [],
    this.locaisProibidos = const [],
    this.diasProibidos = const [],
    this.turnosProibidos = const [],
    this.maximoEscalasPorMes,
  });

  factory _RegraObservacaoIA.fromJson(Map<String, dynamic> json) {
    List<String> parseLista(dynamic valor) {
      if (valor is List) {
        return valor
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      // Alguns retornos do modelo vêm como "primeiro" em vez de ["primeiro"].
      // Não descartar a regra por diferença de formato.
      if (valor is String && valor.trim().isNotEmpty) {
        return valor
            .split(RegExp(r'[,;|]'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      return const [];
    }

    int? parseLimiteMensal(dynamic valor) {
      if (valor is int && valor > 0) return valor;
      if (valor is num && valor > 0) return valor.toInt();
      if (valor is String) {
        final numero = int.tryParse(valor.trim());
        if (numero != null && numero > 0) return numero;
      }
      return null;
    }

    return _RegraObservacaoIA(
      locaisExclusivos: parseLista(json['locaisExclusivos']),
      locaisProibidos: parseLista(json['locaisProibidos']),
      diasProibidos: parseLista(json['diasProibidos']),
      turnosProibidos: parseLista(json['turnosProibidos']),
      maximoEscalasPorMes: parseLimiteMensal(
        json['maximoEscalasPorMes'] ?? json['limiteEscalasPorMes'],
      ),
    );
  }
}

class _RegraLocalIA {
  final int? vagas;
  final List<String> diasPermitidos;
  final List<String> diasProibidos;
  final List<String> turnosProibidos;
  final List<String> termosExigidosPerfil;
  final List<String> termosProibidosPerfil;

  // Dependência REAL: o voluntário precisa já estar escalado em um destes
  // locais no mesmo dia para poder ser reutilizado no local atual.
  final List<String> locaisOrigemPermitidos;

  // Atividades explicitamente proibidas como origem para reutilização.
  // Ex.: não escolher quem ficará responsável pela gravação da entrevista.
  final List<String> locaisOrigemProibidos;

  // Regra condicional de quantidade de vagas, separada da reutilização.
  // Ex.: se alguma recepção estiver entre os locais selecionados, 1 vaga;
  // caso contrário, 2 vagas. Isso NÃO autoriza repetir voluntários.
  final List<String> locaisCondicaoVagas;
  final int? vagasQuandoCondicaoAtendida;
  final int? vagasQuandoCondicaoNaoAtendida;

  // Autoriza reutilização apenas como plano B, depois de esgotar voluntários
  // livres. A observação pode pedir alguém da reserva e outra pessoa de
  // qualquer local já escalado. Isso é diferente de uma dependência rígida.
  final bool permiteReutilizacaoSeNecessario;

  const _RegraLocalIA({
    this.vagas,
    this.diasPermitidos = const [],
    this.diasProibidos = const [],
    this.turnosProibidos = const [],
    this.termosExigidosPerfil = const [],
    this.termosProibidosPerfil = const [],
    this.locaisOrigemPermitidos = const [],
    this.locaisOrigemProibidos = const [],
    this.locaisCondicaoVagas = const [],
    this.vagasQuandoCondicaoAtendida,
    this.vagasQuandoCondicaoNaoAtendida,
    this.permiteReutilizacaoSeNecessario = false,
  });

  factory _RegraLocalIA.fromJson(Map<String, dynamic> json) {
    List<String> parseLista(dynamic valor) {
      if (valor is List) {
        return valor
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      // Alguns retornos do modelo vêm como "primeiro" em vez de ["primeiro"].
      // Não descartar a regra por diferença de formato.
      if (valor is String && valor.trim().isNotEmpty) {
        return valor
            .split(RegExp(r'[,;|]'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      return const [];
    }

    int? parseQuantidade(dynamic valor) {
      if (valor is int && valor > 0) return valor;
      if (valor is num && valor > 0) return valor.toInt();
      if (valor is String) {
        final n = int.tryParse(valor.trim());
        if (n != null && n > 0) return n;
      }
      return null;
    }

    final vagasParsed = parseQuantidade(json['vagas']);

    return _RegraLocalIA(
      vagas: vagasParsed,
      diasPermitidos: parseLista(json['diasPermitidos']),
      diasProibidos: parseLista(json['diasProibidos']),
      turnosProibidos: parseLista(json['turnosProibidos']),
      termosExigidosPerfil: parseLista(json['termosExigidosPerfil']),
      termosProibidosPerfil: parseLista(json['termosProibidosPerfil']),
      locaisOrigemPermitidos: parseLista(json['locaisOrigemPermitidos']),
      locaisOrigemProibidos: parseLista(json['locaisOrigemProibidos']),
      locaisCondicaoVagas: parseLista(json['locaisCondicaoVagas']),
      vagasQuandoCondicaoAtendida: parseQuantidade(
        json['vagasQuandoCondicaoAtendida'],
      ),
      vagasQuandoCondicaoNaoAtendida: parseQuantidade(
        json['vagasQuandoCondicaoNaoAtendida'],
      ),
      permiteReutilizacaoSeNecessario:
      json['permiteReutilizacaoSeNecessario'] == true,
    );
  }
}
