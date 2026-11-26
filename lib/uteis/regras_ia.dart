class RegraObservacaoIA {
  final List<String> locaisExclusivos;
  final List<String> locaisProibidos;
  final List<String> diasProibidos;
  final List<String> turnosProibidos;

  const RegraObservacaoIA({
    this.locaisExclusivos = const [],
    this.locaisProibidos = const [],
    this.diasProibidos = const [],
    this.turnosProibidos = const [],
  });

  factory RegraObservacaoIA.fromJson(Map<String, dynamic> json) {
    List<String> parseLista(dynamic valor) {
      if (valor is! List) return const [];
      return valor
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return RegraObservacaoIA(
      locaisExclusivos: parseLista(json['locaisExclusivos']),
      locaisProibidos: parseLista(json['locaisProibidos']),
      diasProibidos: parseLista(json['diasProibidos']),
      turnosProibidos: parseLista(json['turnosProibidos']),
    );
  }
}

class RegraLocalIA {
  final int? vagas;
  final List<String> diasPermitidos;
  final List<String> diasProibidos;
  final List<String> turnosProibidos;
  final List<String> termosExigidosPerfil;
  final List<String> termosProibidosPerfil;

  // Locais onde o voluntário precisa já estar escalado no mesmo dia.
  // A pessoa pode ser reutilizada neste local dependente se estiver em
  // pelo menos um dos locais desta lista.
  final List<String> locaisOrigemPermitidos;

  const RegraLocalIA({
    this.vagas,
    this.diasPermitidos = const [],
    this.diasProibidos = const [],
    this.turnosProibidos = const [],
    this.termosExigidosPerfil = const [],
    this.termosProibidosPerfil = const [],
    this.locaisOrigemPermitidos = const [],
  });

  factory RegraLocalIA.fromJson(Map<String, dynamic> json) {
    List<String> parseLista(dynamic valor) {
      if (valor is! List) return const [];
      return valor
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    int? vagasParsed;
    final rawVagas = json['vagas'];
    if (rawVagas is int && rawVagas > 0) {
      vagasParsed = rawVagas;
    } else if (rawVagas is String) {
      final n = int.tryParse(rawVagas.trim());
      if (n != null && n > 0) vagasParsed = n;
    }

    return RegraLocalIA(
      vagas: vagasParsed,
      diasPermitidos: parseLista(json['diasPermitidos']),
      diasProibidos: parseLista(json['diasProibidos']),
      turnosProibidos: parseLista(json['turnosProibidos']),
      termosExigidosPerfil: parseLista(json['termosExigidosPerfil']),
      termosProibidosPerfil: parseLista(json['termosProibidosPerfil']),
      locaisOrigemPermitidos: parseLista(json['locaisOrigemPermitidos']),
    );
  }

}


