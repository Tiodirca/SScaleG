part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _RegrasLogicaMixin on _TelaComGemini {
  String _normalizar(String texto) {
    return texto
        .toLowerCase()
        .trim()
    // As observações podem vir do banco em snake_case:
    // "sem_observações" deve ser tratado como "sem observações".
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _textoPossuiObservacaoUtil(String texto) {
    final norm = _normalizar(texto);
    return norm.isNotEmpty &&
        !norm.contains('sem observacoes') &&
        !norm.contains('sem observacao');
  }

  String _extrairDiaSemanaConstante(String textoData) {
    String lower = textoData.toLowerCase();
    if (lower.contains('segunda')) return Constantes.diaSegunda.toLowerCase();
    if (lower.contains('terça') || lower.contains('terca')) {
      return Constantes.diaTerca.toLowerCase();
    }
    if (lower.contains('quarta')) return Constantes.diaQuarta.toLowerCase();
    if (lower.contains('quinta')) return Constantes.diaQuinta.toLowerCase();
    if (lower.contains('sexta')) return Constantes.diaSexta.toLowerCase();
    if (lower.contains('sábado') || lower.contains('sabado')) {
      return Constantes.diaSabado.toLowerCase();
    }
    if (lower.contains('domingo')) return Constantes.diaDomingo.toLowerCase();
    return "";
  }

  String _identificarDiaChave(String texto) {
    final norm = _normalizar(texto);
    if (norm.contains("segunda")) return "segunda";
    if (norm.contains("terca")) return "terca";
    if (norm.contains("quarta")) return "quarta";
    if (norm.contains("quinta")) return "quinta";
    if (norm.contains("sexta")) return "sexta";
    if (norm.contains("sabado")) return "sabado";
    if (norm.contains("domingo")) return "domingo";
    return "";
  }

  bool _isDisponivelTodosOsDias(CheckBoxModeloVoluntario vol) {
    String dias = _normalizar(vol.diasDisponiveis);
    return dias.isEmpty ||
        dias.contains('disponivel todos os dias') ||
        dias.contains('todos os dias');
  }

  int _extrairVagasLocal(CheckBoxModeloLocalTrabalho local) {
    final regraIA = _regrasLocaisIA[local.nome];
    if (regraIA != null &&
        regraIA.locaisCondicaoVagas.isNotEmpty &&
        regraIA.vagasQuandoCondicaoAtendida != null &&
        regraIA.vagasQuandoCondicaoNaoAtendida != null) {
      final condicaoAtendida = regraIA.locaisCondicaoVagas.any((origem) {
        return locaisSorteioVoluntarios.any(
              (selecionado) =>
              _localCorrespondeCondicaoVagas(origem, selecionado.nome),
        );
      });
      final quantidade =
      condicaoAtendida
          ? regraIA.vagasQuandoCondicaoAtendida!
          : regraIA.vagasQuandoCondicaoNaoAtendida!;
      debugPrint(
        '[ESCALA] Vagas condicionais de "${local.nome}": '
            'condição ${condicaoAtendida ? "atendida" : "não atendida"}; '
            'locais avaliados=${regraIA.locaisCondicaoVagas}; '
            'quantidade aplicada=$quantidade.',
      );
      return quantidade;
    }

    if (regraIA?.vagas != null && regraIA!.vagas! > 0) {
      return regraIA.vagas!;
    }

    final obs =
    "${local.observacaoLocal} ${local.diasLocalObservacao}".toLowerCase();
    final mencionaDuasVagas =
        RegExp(r'\b0?2\b').hasMatch(obs) ||
            obs.contains('duas') ||
            obs.contains('precisa_de_02_pessoas');
    if (mencionaDuasVagas) {
      return 2;
    }
    return 1;
  }

  List<String> _extrairDiasDoTexto(String textoNormalizado) {
    const dias = <String>[
      'segunda',
      'terca',
      'quarta',
      'quinta',
      'sexta',
      'sabado',
      'domingo',
    ];

    return dias.where((dia) {
      return RegExp('\\b${dia}s?\\b').hasMatch(textoNormalizado);
    }).toList();
  }

  /// Reconhece limites explícitos de frequência mensal.
  /// Retorna o número máximo de DATAS distintas por mês.
  int? _extrairLimiteEscalasPorMes(String textoOriginal) {
    final texto = _normalizar(textoOriginal);

    // Não confunde uma quantidade mínima desejada com um limite máximo.
    if (RegExp(
      r'\b(pelo menos|ao menos|no minimo|no minimo de)\b',
    ).hasMatch(texto)) {
      return null;
    }

    const numeros = <String, int>{
      'uma': 1,
      'um': 1,
      '1': 1,
      'duas': 2,
      'dois': 2,
      '2': 2,
      'tres': 3,
      '3': 3,
      'quatro': 4,
      '4': 4,
      'cinco': 5,
      '5': 5,
      'seis': 6,
      '6': 6,
      'sete': 7,
      '7': 7,
      'oito': 8,
      '8': 8,
      'nove': 9,
      '9': 9,
      'dez': 10,
      '10': 10,
    };

    final quantidade = RegExp(
      r'\b(uma|um|1|duas|dois|2|tres|3|quatro|4|cinco|5|seis|6|sete|7|oito|8|nove|9|dez|10)\s+(?:vez(?:es)?|escalas?)\s+(?:por|ao|no|a cada|em cada)\s+mes\b',
    ).firstMatch(texto);
    if (quantidade != null) {
      return numeros[quantidade.group(1)];
    }

    final quantidadeX = RegExp(
      r'\b([1-9]|10)\s*x\s*(?:por|ao|no|a cada)\s+mes\b',
    ).firstMatch(texto);
    if (quantidadeX != null) {
      return int.tryParse(quantidadeX.group(1)!);
    }

    // Formas naturais comuns: "uma escala mensal", "mensalmente" ou
    // "uma vez a cada 30 dias".
    if (RegExp(
      r'\b(mensalmente|uma vez mensal|uma escala por mes|uma escala mensal|uma vez a cada 30 dias)\b',
    ).hasMatch(texto)) {
      return 1;
    }

    return null;
  }

  bool _somenteSegundoHorario(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    if (RegExp(r'\bnao\s+(?:e\s+)?(?:somente|apenas|so)\b').hasMatch(texto)) {
      return false;
    }
    final marcadorSegundo = r'(?:segundo|2o|2º|02|2)';
    final marcadorTurno = r'(?:\s+(?:horario|turno|culto))?';
    return RegExp(
      '\\b(?:somente|apenas|so)\\b.{0,55}\\b$marcadorSegundo$marcadorTurno\\b',
    ).hasMatch(texto) ||
        RegExp(
          '\\b$marcadorSegundo\\b.{0,25}\\b(?:somente|apenas|so)\\b',
        ).hasMatch(texto) ||
        RegExp(
          r'\b(restrito|exclusivo|limitado)\s+ao\s+segundo\s+(horario|turno)\b',
        ).hasMatch(texto);
  }

  bool _somentePrimeiroHorario(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    if (RegExp(r'\bnao\s+(?:e\s+)?(?:somente|apenas|so)\b').hasMatch(texto)) {
      return false;
    }
    final marcadorPrimeiro = r'(?:primeiro|1o|1º|01|1)';
    final marcadorTurno = r'(?:\s+(?:horario|turno|culto))?';
    return RegExp(
      '\\b(?:somente|apenas|so)\\b.{0,55}\\b$marcadorPrimeiro$marcadorTurno\\b',
    ).hasMatch(texto) ||
        RegExp(
          '\\b$marcadorPrimeiro\\b.{0,25}\\b(?:somente|apenas|so)\\b',
        ).hasMatch(texto) ||
        RegExp(
          r'\b(restrito|exclusivo|limitado)\s+ao\s+primeiro\s+(horario|turno)\b',
        ).hasMatch(texto);
  }

  bool _localEhPrimeiroHorario(String nomeLocal) {
    final nome = _normalizar(nomeLocal);
    return RegExp(
      r'\b(?:primeiro|1o|1º|01|1)\s*(?:horario|turno)\b|\b(?:horario|turno)\s*(?:primeiro|1o|1º|01|1)\b',
    ).hasMatch(nome) ||
        RegExp(r'(?:^|\s)(?:01|1|1o|1º|primeiro)$').hasMatch(nome);
  }

  bool _localEhSegundoHorario(String nomeLocal) {
    final nome = _normalizar(nomeLocal);
    return RegExp(
      r'\b(?:segundo|2o|2º|02|2)\s*(?:horario|turno)\b|\b(?:horario|turno)\s*(?:segundo|2o|2º|02|2)\b',
    ).hasMatch(nome) ||
        RegExp(r'(?:^|\s)(?:02|2|2o|2º|segundo)$').hasMatch(nome);
  }

  /// Converte "01/11/2026 domingo" em chaves de mês e dia.
  Map<String, String>? _extrairChavesCalendario(String textoData) {
    final texto = textoData.trim();
    final br = RegExp(
      r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\b',
    ).firstMatch(texto);
    if (br != null) {
      final dia = int.tryParse(br.group(1)!);
      final mes = int.tryParse(br.group(2)!);
      final ano = int.tryParse(br.group(3)!);
      if (dia == null ||
          mes == null ||
          ano == null ||
          mes < 1 ||
          mes > 12 ||
          dia < 1 ||
          dia > 31) {
        return null;
      }
      final mesChave = '$ano-${mes.toString().padLeft(2, '0')}';
      final diaChave = '$mesChave-${dia.toString().padLeft(2, '0')}';
      return {'mes': mesChave, 'dia': diaChave};
    }

    final iso = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b').firstMatch(texto);
    if (iso != null) {
      final ano = int.tryParse(iso.group(1)!);
      final mes = int.tryParse(iso.group(2)!);
      final dia = int.tryParse(iso.group(3)!);
      if (dia == null ||
          mes == null ||
          ano == null ||
          mes < 1 ||
          mes > 12 ||
          dia < 1 ||
          dia > 31) {
        return null;
      }
      final mesChave = '$ano-${mes.toString().padLeft(2, '0')}';
      final diaChave = '$mesChave-${dia.toString().padLeft(2, '0')}';
      return {'mes': mesChave, 'dia': diaChave};
    }
    return null;
  }

  bool _respeitaLimiteMensal({
    required CheckBoxModeloVoluntario voluntario,
    required String mes,
    required String dia,
    required Map<String, Map<String, Set<String>>> datasEscaladasPorMes,
  }) {
    final limite = _regrasObservacoesIA[voluntario.texto]?.maximoEscalasPorMes;
    if (limite == null || mes.isEmpty || dia.isEmpty) return true;

    final diasJaEscalados =
        datasEscaladasPorMes[voluntario.texto]?[mes] ?? const <String>{};
    // A reutilização autorizada em dois locais no mesmo dia conta como uma
    // única ocorrência mensal, pois a restrição é por data, não por função.
    if (diasJaEscalados.contains(dia)) return true;

    final permitido = diasJaEscalados.length < limite;
    if (!permitido) {
      debugPrint(
        '[ESCALA][FREQUÊNCIA] ${voluntario.texto} bloqueado em $mes: '
            'limite de $limite vez(es) por mês já atingido em $diasJaEscalados.',
      );
    }
    return permitido;
  }

  bool _textoMencionaLocal(String textoNormalizado, String nomeLocal) {
    final nome = _normalizar(nomeLocal);
    if (nome.isEmpty) return false;
    if (textoNormalizado.contains(nome)) return true;

    const ignorar = <String>{
      'local',
      'locais',
      'equipe',
      'grupo',
      'para',
      'com',
      'dos',
      'das',
      'por',
      'uma',
      'uns',
      'umas',
      'servir',
      'fazer',
    };
    final termos = nome
        .split(RegExp(r'\s+'))
        .where((termo) => termo.length >= 4 && !ignorar.contains(termo));

    return termos.any(
          (termo) =>
          RegExp('\\b${RegExp.escape(termo)}s?\\b').hasMatch(textoNormalizado),
    );
  }

  bool _textoPermiteReutilizacaoSeNecessario(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    final mencionaReserva = RegExp(r'\breserva\b').hasMatch(texto);
    final mencionaOutroLocal = RegExp(
      r'\b(outro|outros|outra|outras|demais) (local|locais)\b',
    ).hasMatch(texto);
    final verboPermissivo = RegExp(
      r'\b(pode|podera|permitido|permitir|escalar|escalado|escalada|colocar|aproveitar|usar)\b',
    ).hasMatch(texto);
    final condicaoDeFalta = RegExp(
      r'\b(se|caso|quando|na falta de)\b.{0,90}\b(nao houver|nao tiver|nao tenha|nao existir|faltar|faltarem|sem voluntario|nenhum voluntario|disponivel|necessario|precisar)\b',
    ).hasMatch(texto);
    final autorizacaoDeUsoComoAlternativa = RegExp(
      r'\b(pode|podera|quando necessario|se necessario)\b.{0,110}\b(escalar|escalado|escalada|colocar|aproveitar|usar)\b',
    ).hasMatch(texto);

    // Exemplos: "pode escalar quem está na reserva e outra pessoa que
    // estiver em outro local"; "caso não tenha voluntário disponível,
    // pode ser escalado alguém que está como reserva e outro de outro local".
    final fraseReservaMaisOutroLocal =
        mencionaReserva &&
            mencionaOutroLocal &&
            verboPermissivo &&
            (texto.contains('pode escalar quem esta') ||
                texto.contains('pode colocar quem esta') ||
                texto.contains('escalar quem esta na reserva') ||
                autorizacaoDeUsoComoAlternativa ||
                condicaoDeFalta);

    return fraseReservaMaisOutroLocal;
  }

  bool _ehLocalReserva(String nomeLocal) {
    return _normalizar(nomeLocal).contains('reserva');
  }

  /// Identifica a negação que se aplica aos dias restantes, e não ao dia
  /// positivo mencionado antes. Ex.: "somente no domingo; nos demais dias
  /// não escalar ninguém" mantém domingo permitido.
  bool _negacaoRefereDiasRestantes(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    return RegExp(
      r'\b(demais|outros|restantes)\s+dias\b.{0,70}\b(nao|nunca)\b|'
      r'\b(nao|nunca)\b.{0,70}\b(demais|outros|restantes)\s+dias\b|'
      r'\bnos\s+dias\s+restantes\b.{0,70}\b(nao|nunca)\b',
    ).hasMatch(texto);
  }

  /// Retorna o tipo de uma das duas funções simultâneas da entrevista.
  /// O reconhecimento é intencionalmente restrito a nomes que mencionem
  /// entrevista e gravação/fazer, para não afetar outras funções de mídia.
  String _tipoFuncaoEntrevista(String nomeLocal) {
    final nome = _normalizar(nomeLocal);
    if (!nome.contains('entrevista')) return '';

    final ehGravacao = RegExp(r'\b(gravacao|gravar|gravando)\b').hasMatch(nome);
    if (ehGravacao) return 'gravacao_entrevista';

    final ehFazerEntrevista = RegExp(
      r'\b(fazer|fazendo|realizar|realizando|conduzir|conduzindo)\b',
    ).hasMatch(nome);
    if (ehFazerEntrevista) return 'fazer_entrevista';
    return '';
  }

  bool _conflitaComOutraFuncaoDeEntrevista({
    required String localDestino,
    required Iterable<String> locaisJaEscalados,
  }) {
    final tipoDestino = _tipoFuncaoEntrevista(localDestino);
    if (tipoDestino.isEmpty) return false;

    return locaisJaEscalados.any((localExistente) {
      final tipoExistente = _tipoFuncaoEntrevista(localExistente);
      return tipoExistente.isNotEmpty && tipoExistente != tipoDestino;
    });
  }

  /// Um nome retornado pelo Gemini pode ser uma categoria/raiz ("recepcao")
  /// enquanto os locais cadastrados possuem sufixos ("recepcao_01").
  bool _localCorrespondeCondicaoVagas(String condicao, String nomeLocal) {
    final chave = _normalizar(condicao);
    final nome = _normalizar(nomeLocal);
    if (chave.isEmpty || nome.isEmpty) return false;
    if (chave == nome || nome.contains(chave)) return true;
    return _textoMencionaLocal(chave, nomeLocal);
  }

  bool _textoIndicaReutilizacaoExplicita(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    final temPessoa = RegExp(
      r'\b(alguem|pessoa|pessoas|quem|voluntario|voluntarios)\b',
    ).hasMatch(texto);
    final temVerboDeAlocacao = RegExp(
      r'\b(escalar|colocar|chamar|usar|aproveitar)\b',
    ).hasMatch(texto);
    final temEstadoOuAtividadeAtual =
        (texto.contains('que esta') ||
            texto.contains('ja esta') ||
            texto.contains('ja escalado') ||
            texto.contains('ja escalada') ||
            texto.contains('ja trabalhando') ||
            texto.contains('ja atuando')) &&
            RegExp(
              r'\b(gravando|gravacao|trabalhando|atuando|escalado|escalada|servindo|ministrando)\b',
            ).hasMatch(texto);

    return temPessoa && temVerboDeAlocacao && temEstadoOuAtividadeAtual;
  }

  int? _extrairQuantidadePessoas(String texto) {
    final regex = RegExp(
      r'\b(\d{1,2}|uma|um|duas|dois|tres|quatro|cinco|seis)\s+(pessoas?|voluntarios?|vagas?)\b',
    );
    final matches = regex.allMatches(texto).toList();
    if (matches.isEmpty) return null;

    final valor = matches.last.group(1) ?? '';
    final numero = int.tryParse(valor);
    if (numero != null && numero > 0) return numero;

    const porExtenso = <String, int>{
      'uma': 1,
      'um': 1,
      'duas': 2,
      'dois': 2,
      'tres': 3,
      'quatro': 4,
      'cinco': 5,
      'seis': 6,
    };
    return porExtenso[valor];
  }

  _RegraVagasCondicionaisLocal? _detectarVagasCondicionaisLocalmente({
    required String texto,
    required CheckBoxModeloLocalTrabalho localDestino,
    required List<CheckBoxModeloLocalTrabalho> todosLocais,
  }) {
    // Reconhece as formas mais comuns de escrever o ramo alternativo.
    var marcadorAlternativo = 'caso contrario';
    var indiceCasoContrario = texto.indexOf(marcadorAlternativo);
    if (indiceCasoContrario < 0) {
      marcadorAlternativo = 'senao';
      indiceCasoContrario = texto.indexOf(marcadorAlternativo);
    }
    if (indiceCasoContrario < 0 || !RegExp(r'\bse\b').hasMatch(texto)) {
      return null;
    }

    final trechoCondicao = texto.substring(0, indiceCasoContrario);
    final trechoAlternativo = texto.substring(
      indiceCasoContrario + marcadorAlternativo.length,
    );
    final vagasCondicao = _extrairQuantidadePessoas(trechoCondicao);
    final vagasAlternativa = _extrairQuantidadePessoas(trechoAlternativo);
    if (vagasCondicao == null || vagasAlternativa == null) return null;

    final locaisMencionados =
    todosLocais
        .where(
          (candidato) =>
      _normalizar(candidato.nome) !=
          _normalizar(localDestino.nome) &&
          _textoMencionaLocal(trechoCondicao, candidato.nome),
    )
        .map((candidato) => candidato.nome)
        .toList();
    if (locaisMencionados.isEmpty) return null;

    debugPrint(
      '[ESCALA] Regra condicional de vagas identificada em "${localDestino.nome}": '
          'se houver algum destes locais selecionados $locaisMencionados, '
          'usar $vagasCondicao vaga(s); caso contrário, usar $vagasAlternativa vaga(s).',
    );

    return _RegraVagasCondicionaisLocal(
      locaisCondicao: locaisMencionados,
      vagasQuandoAtendida: vagasCondicao,
      vagasQuandoNaoAtendida: vagasAlternativa,
    );
  }

  _RegraObservacaoIA _interpretarVoluntarioLocalmente(
      CheckBoxModeloVoluntario voluntario,
      List<CheckBoxModeloLocalTrabalho> locais,
      ) {
    final texto = _normalizar(voluntario.observacao);
    final diasMencionados = _extrairDiasDoTexto(texto);

    final temCompromissoOuIndisponibilidade = RegExp(
      r'\b(curso|aula|estuda|estudo|faculdade|escola|compromisso|indisponivel|folga|trabalha|trabalho|nao pode|nao consegue|nao estara|ocupado)\b',
    ).hasMatch(texto);

    final mencionaDisponibilidadePositiva =
        texto.contains('disponivel') && !texto.contains('nao disponivel');

    final diasProibidos =
    temCompromissoOuIndisponibilidade && !mencionaDisponibilidadePositiva
        ? diasMencionados
        : <String>[];

    final turnoPrimeiroProibido =
        _somenteSegundoHorario(texto) ||
            RegExp(r'\bnao\b.{0,35}\b(primeiro|1o|1º)\b').hasMatch(texto) ||
            texto.contains('nao primeiro') ||
            texto.contains('nao no primeiro');

    final turnoSegundoProibido =
        _somentePrimeiroHorario(texto) ||
            RegExp(r'\bnao\b.{0,35}\b(segundo|2o|2º)\b').hasMatch(texto) ||
            texto.contains('nao segundo') ||
            texto.contains('nao no segundo');

    final maximoEscalasPorMes = _extrairLimiteEscalasPorMes(texto);

    final temNegacao =
        texto.contains('nao') ||
            texto.contains('exceto') ||
            texto.contains('proibido') ||
            texto.contains('nunca');
    final temExclusividade =
        texto.contains('somente') ||
            texto.contains('apenas') ||
            RegExp(r'\bso\b').hasMatch(texto);
    // Em frases como "pulpito e entrada somente no primeiro horário,
    // pode escalar nos demais locais", o "somente" limita o HORÁRIO, não
    // os locais. Não transformar entrada/púlpito em locais exclusivos.
    final exclusividadeEhSomenteDeHorario =
        (_somentePrimeiroHorario(texto) || _somenteSegundoHorario(texto)) &&
            RegExp(
              r'\b(pode|podera|tambem pode)\b.{0,45}\b(nos demais locais|em outros locais|nos outros locais|demais locais)\b',
            ).hasMatch(texto);

    final locaisExclusivos = <String>[];
    final locaisProibidos = <String>[];
    for (final local in locais) {
      final nomeNormalizado = _normalizar(local.nome);
      if (nomeNormalizado.isEmpty || !_textoMencionaLocal(texto, local.nome)) {
        continue;
      }
      if (temExclusividade && !exclusividadeEhSomenteDeHorario) {
        locaisExclusivos.add(local.nome);
      } else if (temNegacao && !exclusividadeEhSomenteDeHorario) {
        locaisProibidos.add(local.nome);
      }
    }

    return _RegraObservacaoIA(
      locaisExclusivos: locaisExclusivos,
      locaisProibidos: locaisProibidos,
      diasProibidos: diasProibidos,
      turnosProibidos: [
        if (turnoPrimeiroProibido) 'primeiro',
        if (turnoSegundoProibido) 'segundo',
      ],
      maximoEscalasPorMes: maximoEscalasPorMes,
    );
  }

  _RegraLocalIA _interpretarLocalLocalmente(
      CheckBoxModeloLocalTrabalho local,
      List<CheckBoxModeloLocalTrabalho> todosLocais,
      ) {
    final texto = _normalizar(
      '${local.observacaoLocal} ${local.diasLocalObservacao}',
    );
    final diasMencionados = _extrairDiasDoTexto(texto);
    final diasConfigurados = _extrairDiasDoTexto(
      _normalizar(local.diasLocalObservacao),
    );

    final temExclusividade =
        texto.contains('somente') ||
            texto.contains('apenas') ||
            texto.contains('exclusivamente') ||
            RegExp(r'\bso\b').hasMatch(texto);

    final temNegacao =
        texto.contains('nao') ||
            texto.contains('exceto') ||
            texto.contains('fora') ||
            texto.contains('nunca') ||
            texto.contains('proibido');

    // O campo diasLocalObservacao é uma seleção explícita da tela (ex.:
    // [Domingo]); ele também funciona como whitelist quando o Gemini falha.
    final diasPermitidos =
    diasConfigurados.isNotEmpty
        ? diasConfigurados
        : (temExclusividade ? diasMencionados : <String>[]);
    final negacaoRefereOutrosDias = _negacaoRefereDiasRestantes(texto);

    // Quando a negação se refere aos demais dias, o dia positivo não pode
    // entrar em diasProibidos. Em negação direta ("não escalar domingo"),
    // a proibição do dia prevalece, inclusive sobre metadados conflitantes.
    final diasProibidos =
    temNegacao && !negacaoRefereOutrosDias ? diasMencionados : <String>[];

    final regraVagasCondicional = _detectarVagasCondicionaisLocalmente(
      texto: texto,
      localDestino: local,
      todosLocais: todosLocais,
    );

    int? vagas;
    final matchVagas =
        RegExp(
          r'\b(?:precisa|necessita|exige)\s+(?:de\s+)?0*(\d+)\s*(?:pessoas|voluntarios|vagas)?\b',
        ).firstMatch(texto) ??
            RegExp(
              r'\b0*(\d+)\s+(?:pessoas|voluntarios|vagas)\b',
            ).firstMatch(texto);

    if (regraVagasCondicional == null && matchVagas != null) {
      final quantidade = int.tryParse(matchVagas.group(1) ?? '');
      if (quantidade != null && quantidade > 0) vagas = quantidade;
    } else if (regraVagasCondicional == null &&
        RegExp(
          r'\b(duas|dois)\s+(pessoas|voluntarios|vagas)\b',
        ).hasMatch(texto)) {
      vagas = 2;
    } else if (regraVagasCondicional == null &&
        RegExp(r'\b(uma|um)\s+(pessoa|voluntario|vaga)\b').hasMatch(texto)) {
      vagas = 1;
    }

    final turnoPrimeiroProibido =
        texto.contains('nao primeiro') ||
            texto.contains('nao no primeiro') ||
            texto.contains('somente segundo') ||
            texto.contains('apenas segundo') ||
            RegExp(r'\bso segundo\b').hasMatch(texto);

    final turnoSegundoProibido =
        texto.contains('nao segundo') ||
            texto.contains('nao no segundo') ||
            texto.contains('somente primeiro') ||
            texto.contains('apenas primeiro') ||
            RegExp(r'\bso primeiro\b').hasMatch(texto);

    final locaisOrigemPermitidos = _detectarLocaisOrigemNaObservacao(
      // Considera a observação principal e o campo complementar. O parser
      // procura apenas atividades explícitas; uma indicação isolada de dia
      // (ex.: Domingo) não cria uma dependência.
      texto: _normalizar(
        '${local.observacaoLocal} ${local.diasLocalObservacao}',
      ),
      localDestino: local,
      todosLocais: todosLocais,
    );

    return _RegraLocalIA(
      vagas: vagas,
      diasPermitidos: diasPermitidos,
      diasProibidos: diasProibidos,
      turnosProibidos: [
        if (turnoPrimeiroProibido) 'primeiro',
        if (turnoSegundoProibido) 'segundo',
      ],
      locaisOrigemPermitidos: locaisOrigemPermitidos,
      locaisOrigemProibidos: _detectarLocaisOrigemProibidos(
        texto: '${local.observacaoLocal} ${local.diasLocalObservacao}',
        localDestino: local,
        todosLocais: todosLocais,
      ),
      locaisCondicaoVagas: regraVagasCondicional?.locaisCondicao ?? const [],
      vagasQuandoCondicaoAtendida: regraVagasCondicional?.vagasQuandoAtendida,
      vagasQuandoCondicaoNaoAtendida:
      regraVagasCondicional?.vagasQuandoNaoAtendida,
      permiteReutilizacaoSeNecessario: _textoPermiteReutilizacaoSeNecessario(
        texto,
      ),
    );
  }

  /// Reconhece uma exclusão explícita para quem ficará responsável por
  /// gravar/fazer a entrevista. Esta restrição prevalece sobre qualquer origem
  /// permitida identificada na mesma observação.
  bool _observacaoExcluiGravacaoEntrevista(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    final mencionaEntrevista = RegExp(r'\bentrevista\b').hasMatch(texto);
    final mencionaGravacao = RegExp(
      r'\b(gravar|gravacao|gravando)\b',
    ).hasMatch(texto);
    final negaAlocacao = RegExp(
      r'\bnao\s+(?:colocar|escalar|selecionar|escolher|usar|chamar|incluir|pegar)\b',
    ).hasMatch(texto);
    return mencionaEntrevista && mencionaGravacao && negaAlocacao;
  }

  List<String> _detectarLocaisOrigemProibidos({
    required String texto,
    required CheckBoxModeloLocalTrabalho localDestino,
    required List<CheckBoxModeloLocalTrabalho> todosLocais,
  }) {
    if (!_observacaoExcluiGravacaoEntrevista(texto)) return const [];

    return todosLocais
        .where((candidato) {
      if (_normalizar(candidato.nome) == _normalizar(localDestino.nome)) {
        return false;
      }
      final nome = _normalizar(candidato.nome);
      final descricao = _normalizar(
        '${candidato.nome} ${candidato.observacaoLocal}',
      );
      final ehEntrevista =
          nome.contains('entrevista') || descricao.contains('entrevista');
      final ehGravacao =
          nome.contains('gravacao') ||
              nome.contains('gravar') ||
              descricao.contains('gravacao') ||
              descricao.contains('gravar');
      return ehEntrevista && ehGravacao;
    })
        .map((local) => local.nome)
        .toList();
  }

  /// Detecta as atividades de origem permitidas para o local de destino.
  /// Para a regra citada pelo usuário: ADTL Kids, gravação do culto (local
  /// MIDIA CULTO) e Reserva são alternativas; a gravação da entrevista fica
  /// explicitamente excluída.
  List<String> _detectarLocaisOrigemNaObservacao({
    required String texto,
    required CheckBoxModeloLocalTrabalho localDestino,
    required List<CheckBoxModeloLocalTrabalho> todosLocais,
  }) {
    if (!_textoIndicaReutilizacaoExplicita(texto)) return const [];

    final textoNorm = _normalizar(texto);
    final excluiEntrevista = _observacaoExcluiGravacaoEntrevista(textoNorm);
    final mencionaAdtlKids =
        textoNorm.contains('adtl') && RegExp(r'\bkids\b').hasMatch(textoNorm);
    final mencionaGravacaoCulto =
        RegExp(r'\b(gravacao|gravando|gravar)\b').hasMatch(textoNorm) &&
            RegExp(r'\bculto\b').hasMatch(textoNorm);
    final mencionaReserva = RegExp(r'\breserva\b').hasMatch(textoNorm);

    final encontrados = <String>[];
    for (final candidato in todosLocais) {
      final nome = _normalizar(candidato.nome);
      final descricao = _normalizar(
        '${candidato.nome} ${candidato.observacaoLocal}',
      );
      if (nome == _normalizar(localDestino.nome)) continue;

      final ehEntrevista =
          nome.contains('entrevista') || descricao.contains('entrevista');
      final ehGravacao =
          nome.contains('gravacao') ||
              nome.contains('gravar') ||
              descricao.contains('gravacao') ||
              descricao.contains('gravar');
      // A negativa "não colocar quem irá gravar a entrevista" vence a
      // palavra genérica "gravação" usada para indicar a mídia do culto.
      if (excluiEntrevista && ehEntrevista && ehGravacao) continue;

      final ehAdtlKids = nome.contains('adtl') && nome.contains('kids');
      final ehMidiaCulto = nome.contains('culto') && !ehEntrevista;
      final ehReserva = nome.contains('reserva');
      var corresponde = false;

      if (mencionaAdtlKids && ehAdtlKids) corresponde = true;
      if (mencionaGravacaoCulto && ehMidiaCulto) corresponde = true;
      if (mencionaReserva && ehReserva) corresponde = true;

      // Correspondência genérica para outras observações, exigindo todos os
      // termos significativos do nome do local para evitar falsos positivos.
      if (!corresponde) {
        const ignorar = <String>{
          'midia',
          'local',
          'locais',
          'equipe',
          'grupo',
          'para',
          'com',
          'dos',
          'das',
          'por',
          'uma',
          'uns',
          'umas',
          'servir',
          'fazer',
          'que',
          'esta',
          'escalado',
          'escalada',
          'pessoa',
          'alguem',
          'voluntario',
          'gravando',
          'gravar',
          'gravacao',
          'trabalhando',
          'atuando',
          'entrevista',
        };
        final termos =
        nome
            .split(RegExp(r'\s+'))
            .where((termo) => termo.length >= 4 && !ignorar.contains(termo))
            .toList();
        if (termos.isNotEmpty &&
            termos.every(
                  (termo) =>
                  RegExp('\\b${RegExp.escape(termo)}\\b').hasMatch(textoNorm),
            )) {
          corresponde = true;
        }
      }

      if (corresponde) encontrados.add(candidato.nome);
    }

    final proibidos = _detectarLocaisOrigemProibidos(
      texto: textoNorm,
      localDestino: localDestino,
      todosLocais: todosLocais,
    );
    debugPrint(
      '[ESCALA] Origens permitidas para "${localDestino.nome}": $encontrados. '
          'Origens proibidas: $proibidos',
    );
    return encontrados;
  }

  bool _regraVoluntarioTemDados(_RegraObservacaoIA regra) {
    return regra.locaisExclusivos.isNotEmpty ||
        regra.locaisProibidos.isNotEmpty ||
        regra.diasProibidos.isNotEmpty ||
        regra.turnosProibidos.isNotEmpty ||
        regra.maximoEscalasPorMes != null;
  }

  bool _regraLocalTemDados(_RegraLocalIA regra) {
    return regra.vagas != null ||
        regra.diasPermitidos.isNotEmpty ||
        regra.diasProibidos.isNotEmpty ||
        regra.turnosProibidos.isNotEmpty ||
        regra.termosExigidosPerfil.isNotEmpty ||
        regra.termosProibidosPerfil.isNotEmpty ||
        regra.locaisOrigemPermitidos.isNotEmpty ||
        regra.locaisOrigemProibidos.isNotEmpty ||
        regra.locaisCondicaoVagas.isNotEmpty ||
        regra.vagasQuandoCondicaoAtendida != null ||
        regra.vagasQuandoCondicaoNaoAtendida != null ||
        regra.permiteReutilizacaoSeNecessario;
  }

  bool _temRestricaoLocalExclusivo(CheckBoxModeloVoluntario vol) {
    final regraIA = _regrasObservacoesIA[vol.texto];
    if (regraIA != null && regraIA.locaisExclusivos.isNotEmpty) {
      return true;
    }

    String textoPerfil = _normalizar(
      "${vol.observacao} ${vol.categoriaVoluntario}",
    );

    bool temTermoExclusivo =
        textoPerfil.contains('somente') ||
            textoPerfil.contains('apenas') ||
            textoPerfil.contains('colocar em') ||
            textoPerfil.contains('colocar nas') ||
            textoPerfil.contains('colocar no') ||
            textoPerfil.contains('trabalhar em') ||
            textoPerfil.contains('trabalhar nas') ||
            textoPerfil.contains('trabalhar no') ||
            textoPerfil.contains('escala em') ||
            textoPerfil.contains('escalado em') ||
            RegExp(r'\bso\b').hasMatch(textoPerfil);

    if (!temTermoExclusivo) return false;

    for (var loc in locaisSorteioVoluntarios) {
      String nomeLocNorm = _normalizar(loc.nome);
      if (textoPerfil.contains(nomeLocNorm) ||
          (nomeLocNorm.contains('oferta') &&
              (textoPerfil.contains('oferta') ||
                  textoPerfil.contains('recolher'))) ||
          (nomeLocNorm.contains('sentinela') &&
              textoPerfil.contains('sentinela')) ||
          (nomeLocNorm.contains('portaria') &&
              textoPerfil.contains('portaria')) ||
          (nomeLocNorm.contains('altar') && textoPerfil.contains('altar'))) {
        return true;
      }
    }

    return false;
  }

  bool _localPermiteDiaETurno({
    required CheckBoxModeloLocalTrabalho local,
    required String diaIdentificado,
    required bool ehPrimeiroHorario,
    required bool ehSegundoHorario,
  }) {
    final regraLocal = _regrasLocaisIA[local.nome];
    final obsLocalNorm = _normalizar(
      "${local.observacaoLocal} ${local.diasLocalObservacao}",
    );

    if (regraLocal != null) {
      if (regraLocal.diasPermitidos.isNotEmpty) {
        if (diaIdentificado.isEmpty) return false;
        final bateuPermitido = regraLocal.diasPermitidos.any(
              (d) => _normalizar(d).contains(diaIdentificado),
        );
        if (!bateuPermitido) return false;
      }

      if (diaIdentificado.isNotEmpty &&
          regraLocal.diasProibidos.any(
                (d) => _normalizar(d).contains(diaIdentificado),
          )) {
        return false;
      }

      if (regraLocal.turnosProibidos.any(
            (t) => _normalizar(t).contains('primeiro'),
      ) &&
          ehPrimeiroHorario) {
        return false;
      }

      if (regraLocal.turnosProibidos.any(
            (t) => _normalizar(t).contains('segundo'),
      ) &&
          ehSegundoHorario) {
        return false;
      }

      return true;
    }

    if (!_textoPossuiObservacaoUtil(obsLocalNorm)) return true;

    final diasMencionados = _extrairDiasDoTexto(obsLocalNorm);
    final diasConfigurados = _extrairDiasDoTexto(
      _normalizar(local.diasLocalObservacao),
    );

    final temNegacao =
        obsLocalNorm.contains('nao') ||
            obsLocalNorm.contains('exceto') ||
            obsLocalNorm.contains('fora') ||
            obsLocalNorm.contains('nunca');

    final temExclusividade =
        obsLocalNorm.contains('somente') ||
            obsLocalNorm.contains('apenas') ||
            RegExp(r'\bso\b').hasMatch(obsLocalNorm);
    final negacaoRefereOutrosDias = _negacaoRefereDiasRestantes(obsLocalNorm);
    final diasPermitidos =
    diasConfigurados.isNotEmpty
        ? diasConfigurados
        : (temExclusividade ? diasMencionados : <String>[]);

    if (diaIdentificado.isNotEmpty && diasMencionados.isNotEmpty) {
      if (temNegacao &&
          !negacaoRefereOutrosDias &&
          diasMencionados.contains(diaIdentificado)) {
        return false;
      }
      if (diasPermitidos.isNotEmpty &&
          !diasPermitidos.contains(diaIdentificado)) {
        return false;
      }
    }

    if ((obsLocalNorm.contains('nao primeiro') ||
        obsLocalNorm.contains('so segundo') ||
        obsLocalNorm.contains('apenas segundo')) &&
        ehPrimeiroHorario) {
      return false;
    }
    if ((obsLocalNorm.contains('nao segundo') ||
        obsLocalNorm.contains('so primeiro') ||
        obsLocalNorm.contains('apenas primeiro')) &&
        ehSegundoHorario) {
      return false;
    }

    return true;
  }

  bool _localPermiteVoluntario(
      CheckBoxModeloVoluntario vol,
      CheckBoxModeloLocalTrabalho local,
      ) {
    final regraLocal = _regrasLocaisIA[local.nome];
    if (regraLocal == null) return true;

    final perfilNorm = _normalizar(
      "${vol.observacao} ${vol.categoriaVoluntario}",
    );

    for (final termoProibido in regraLocal.termosProibidosPerfil) {
      final t = _normalizar(termoProibido);
      if (t.isNotEmpty && perfilNorm.contains(t)) {
        return false;
      }
    }

    for (final termoExigido in regraLocal.termosExigidosPerfil) {
      final t = _normalizar(termoExigido);
      if (t.isNotEmpty && !perfilNorm.contains(t)) {
        return false;
      }
    }

    return true;
  }

}
