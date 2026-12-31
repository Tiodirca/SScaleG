part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _PdfEscalasMixin on _TelaComRegrasIA {
  // Um modelo que respondeu HTTP 429 por limite diário não deve ser chamado
  // novamente na mesma conferência, inclusive na segunda auditoria do PDF.
  final Set<String> _modelosGeminiComQuotaEsgotadaNestaConferencia = <String>{};

  String _normalizarTextoComparacaoPdf(String texto) {
    return _normalizar(texto)
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Map<String, String>? _extrairChaveDataPdf(String textoData) {
    final texto = textoData.trim();
    final br = RegExp(
      r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{4})\b',
    ).firstMatch(texto);
    final iso = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b').firstMatch(texto);

    int? dia;
    int? mes;
    int? ano;
    if (br != null) {
      dia = int.tryParse(br.group(1)!);
      mes = int.tryParse(br.group(2)!);
      ano = int.tryParse(br.group(3)!);
    } else if (iso != null) {
      ano = int.tryParse(iso.group(1)!);
      mes = int.tryParse(iso.group(2)!);
      dia = int.tryParse(iso.group(3)!);
    }

    if (dia == null || mes == null || ano == null) return null;
    final data = DateTime(ano, mes, dia);
    if (data.year != ano || data.month != mes || data.day != dia) {
      return null;
    }

    final mesChave = '$ano-${mes.toString().padLeft(2, '0')}';
    final diaChave = '$mesChave-${dia.toString().padLeft(2, '0')}';
    return {'mes': mesChave, 'dia': diaChave};
  }

  bool _textoPdfContemNome(String textoNormalizado, String nome) {
    final nomeNormalizado = _normalizarTextoComparacaoPdf(nome);
    if (nomeNormalizado.isEmpty) return false;
    return ' $textoNormalizado '.contains(' $nomeNormalizado ');
  }

  int _distanciaEdicaoNomePdf(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final matriz = List<List<int>>.generate(
      a.length + 1,
          (_) => List<int>.filled(b.length + 1, 0),
    );
    for (int i = 0; i <= a.length; i++) {
      matriz[i][0] = i;
    }
    for (int j = 0; j <= b.length; j++) {
      matriz[0][j] = j;
    }
    for (int i = 1; i <= a.length; i++) {
      for (int j = 1; j <= b.length; j++) {
        final custo = a[i - 1] == b[j - 1] ? 0 : 1;
        matriz[i][j] = [
          matriz[i - 1][j] + 1,
          matriz[i][j - 1] + 1,
          matriz[i - 1][j - 1] + custo,
        ].reduce((x, y) => x < y ? x : y);
      }
    }
    return matriz[a.length][b.length];
  }

  int _limiteEdicaoNomePdf(String nome) {
    // Erros de OCR são aceitos apenas para nomes suficientemente longos.
    // Nomes curtos não devem ser associados por semelhança.
    if (nome.length >= 8) return 2;
    if (nome.length >= 6) return 1;
    return 0;
  }

  bool _tokensEncontradosEmOrdem(
      List<String> encontrados,
      List<String> cadastrados,
      ) {
    if (encontrados.isEmpty || cadastrados.isEmpty) return false;
    var indiceCadastro = 0;
    for (final token in encontrados) {
      var encontrado = false;
      while (indiceCadastro < cadastrados.length) {
        if (cadastrados[indiceCadastro] == token) {
          encontrado = true;
          indiceCadastro++;
          break;
        }
        indiceCadastro++;
      }
      if (!encontrado) return false;
    }
    return true;
  }

  CheckBoxModeloVoluntario? _localizarVoluntarioPorNomePdf(
      String nomeEncontrado,
      ) {
    final nomeSemAnotacao = nomeEncontrado
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final nomeNormalizado = _normalizarTextoComparacaoPdf(nomeSemAnotacao);
    if (nomeNormalizado.isEmpty) return null;

    final correspondenciaCompleta = nomeVoluntarios.where((voluntario) {
      return _normalizarTextoComparacaoPdf(voluntario.texto) ==
          nomeNormalizado;
    }).toList();
    if (correspondenciaCompleta.length > 1) return null;

    final tokensEncontrados = nomeNormalizado.split(' ');
    final primeiroNome = tokensEncontrados.first;

    // Quando o PDF traz apenas um nome, só associa se houver uma única pessoa
    // cadastrada com esse primeiro nome. Mesmo que exista um cadastro cujo
    // nome completo seja exatamente essa palavra, outro homônimo mais longo
    // torna a associação ambígua.
    if (tokensEncontrados.length == 1) {
      final candidatosPrimeiroNome = nomeVoluntarios.where((voluntario) {
        final nomeCadastro =
        _normalizarTextoComparacaoPdf(voluntario.texto);
        return nomeCadastro.split(' ').first == primeiroNome;
      }).toList();
      if (candidatosPrimeiroNome.length == 1) {
        return candidatosPrimeiroNome.first;
      }
      if (candidatosPrimeiroNome.length > 1) {
        debugPrint(
          '[PDF][NOME][AMBÍGUO] "$nomeEncontrado" contém apenas o primeiro '
              'nome, que identifica ${candidatosPrimeiroNome.length} cadastros. '
              'Nenhum bloqueio será atribuído automaticamente.',
        );
        return null;
      }
      // Se não há primeiro nome idêntico, ainda permite uma correção OCR
      // pequena e única, como "Benetido" -> "Benedito".
    }

    if (correspondenciaCompleta.length == 1) {
      return correspondenciaCompleta.first;
    }

    // Para nomes com duas ou mais palavras, exige ao menos um sobrenome
    // coincidente; não transforma "Gabrielly Lopes" em "Gabrielle dos Santos..."
    // só porque o primeiro nome é parecido.

    final candidatosAproximados = <({
    CheckBoxModeloVoluntario voluntario,
    int distancia,
    int sobrenomesCoincidentes,
    })>[];

    for (final voluntario in nomeVoluntarios) {
      final nomeCadastro =
      _normalizarTextoComparacaoPdf(voluntario.texto);
      if (nomeCadastro.isEmpty) continue;
      final tokensCadastrados = nomeCadastro.split(' ');
      final primeiroNomeCadastrado = tokensCadastrados.first;
      final limite = [
        _limiteEdicaoNomePdf(primeiroNome),
        _limiteEdicaoNomePdf(primeiroNomeCadastrado),
      ].reduce((a, b) => a < b ? a : b);

      final distancia = _distanciaEdicaoNomePdf(
        primeiroNome,
        primeiroNomeCadastrado,
      );
      // Tolerância zero impede erro de digitação, mas deve aceitar igualdade
      // exata. Isso permite nomes curtos como "Lucas Ismael".
      if (distancia > limite) continue;

      final sobrenomesEncontrados = tokensEncontrados.skip(1).toSet();
      final sobrenomesCadastrados = tokensCadastrados.skip(1).toSet();
      final sobrenomesCoincidentes = sobrenomesEncontrados
          .intersection(sobrenomesCadastrados)
          .length;

      if (tokensEncontrados.length > 1) {
        // Com mais de uma palavra no PDF, a aproximação do primeiro nome só
        // é segura quando pelo menos um sobrenome também coincide.
        if (sobrenomesCoincidentes == 0) continue;
        if (!_tokensEncontradosEmOrdem(
          tokensEncontrados.skip(1).toList(),
          tokensCadastrados.skip(1).toList(),
        )) {
          continue;
        }
      }

      candidatosAproximados.add((
      voluntario: voluntario,
      distancia: distancia,
      sobrenomesCoincidentes: sobrenomesCoincidentes,
      ));
    }

    if (candidatosAproximados.isEmpty) {
      debugPrint(
        '[PDF][NOME][SEM CORRESPONDÊNCIA SEGURA] "$nomeEncontrado" não '
            'foi associado a nenhum voluntário. O nome não gerará bloqueio '
            'automático para outra pessoa.',
      );
      return null;
    }

    candidatosAproximados.sort((a, b) {
      final porSobrenome =
      b.sobrenomesCoincidentes.compareTo(a.sobrenomesCoincidentes);
      if (porSobrenome != 0) return porSobrenome;
      return a.distancia.compareTo(b.distancia);
    });

    final melhor = candidatosAproximados.first;
    final melhoresCorrespondencias = candidatosAproximados.where((item) {
      return item.distancia == melhor.distancia &&
          item.sobrenomesCoincidentes == melhor.sobrenomesCoincidentes;
    }).toList();
    if (melhoresCorrespondencias.length != 1) {
      debugPrint(
        '[PDF][NOME][AMBÍGUO] "$nomeEncontrado" se parece com mais de um '
            'voluntário cadastrado. Nenhuma pessoa será associada por suposição.',
      );
      return null;
    }

    debugPrint(
      '[PDF][NOME][CORREÇÃO APROXIMADA] "$nomeEncontrado" foi associado '
          'ao nome cadastrado "${melhor.voluntario.texto}" '
          '(distância do primeiro nome=${melhor.distancia}; '
          'sobrenomes coincidentes=${melhor.sobrenomesCoincidentes}).',
    );
    return melhor.voluntario;
  }

  List<CheckBoxModeloVoluntario> _localizarVoluntariosPorNomePdf(
      String nomeEncontrado,
      ) {
    final correspondenciaUnica =
    _localizarVoluntarioPorNomePdf(nomeEncontrado);
    if (correspondenciaUnica != null) return [correspondenciaUnica];

    // Algumas respostas do OCR juntam duas pessoas na mesma célula, como
    // "Felipe Henrique e Jhonatan (ensinar)". Só divide quando as duas partes
    // conseguem ser associadas individualmente; caso contrário, não inventa
    // nenhuma correspondência.
    final nomeLimpo = nomeEncontrado
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final partes = nomeLimpo.split(RegExp(r'\s+e\s+', caseSensitive: false));
    if (partes.length < 2) return const [];

    final encontrados = <CheckBoxModeloVoluntario>[];
    for (final parte in partes) {
      final voluntario = _localizarVoluntarioPorNomePdf(parte);
      if (voluntario == null) return const [];
      if (!encontrados.any((item) =>
      _normalizarTextoComparacaoPdf(item.texto) ==
          _normalizarTextoComparacaoPdf(voluntario.texto))) {
        encontrados.add(voluntario);
      }
    }
    return encontrados.length >= 2 ? encontrados : const [];
  }

  bool _primeiroNomeEstaIsoladoNoTrechoPdf({
    required String trechoNormalizado,
    required String primeiroNome,
    required String nomeCadastroAtual,
  }) {
    const conectores = <String>{'de', 'da', 'das', 'do', 'dos', 'e'};
    final cadastroAtual = _normalizarTextoComparacaoPdf(nomeCadastroAtual);

    for (final outro in nomeVoluntarios) {
      if (_normalizarTextoComparacaoPdf(outro.texto) == cadastroAtual) {
        continue;
      }
      final tokensOutro = _normalizarTextoComparacaoPdf(outro.texto)
          .split(' ')
          .where((token) => token.isNotEmpty && !conectores.contains(token))
          .toList();
      if (tokensOutro.length < 2) continue;

      // Ex.: em "Victor Gabriel", Gabriel faz parte do nome de Victor e não
      // deve gerar também um bloqueio para um cadastro "Gabriel Franco".
      final apareceComoSegundoNome = tokensOutro.skip(1).contains(primeiroNome);
      final nomeDoOutroEstaNaLinha = _textoPdfContemNome(
        trechoNormalizado,
        '${tokensOutro[0]} $primeiroNome',
      );
      if (apareceComoSegundoNome && nomeDoOutroEstaNaLinha) return false;
    }
    return true;
  }

  Set<String> _nomesCadastradosMencionadosNoTrechoPdf(String trecho) {
    final trechoNormalizado = _normalizarTextoComparacaoPdf(trecho);
    final encontrados = <String>{};
    const conectores = <String>{'de', 'da', 'das', 'do', 'dos', 'e'};

    List<String> tokensSignificativos(String nome) {
      return _normalizarTextoComparacaoPdf(nome)
          .split(' ')
          .where((token) => token.isNotEmpty && !conectores.contains(token))
          .toList();
    }

    for (final voluntario in nomeVoluntarios) {
      final nomeCompleto = _normalizarTextoComparacaoPdf(voluntario.texto);
      if (_textoPdfContemNome(trechoNormalizado, nomeCompleto)) {
        encontrados.add(nomeCompleto);
        continue;
      }

      // O PDF costuma exibir nome + primeiro sobrenome, enquanto o cadastro
      // guarda o nome completo. Use esse par somente quando for único no roster.
      final tokens = tokensSignificativos(voluntario.texto);
      if (tokens.isNotEmpty) {
        final primeiroNome = tokens.first;
        if (tokens.length >= 2) {
          final parVisivel = '${tokens.first} ${tokens[1]}';
          if (_textoPdfContemNome(trechoNormalizado, parVisivel)) {
            final candidatosComMesmoPar = nomeVoluntarios.where((outro) {
              final tokensOutro = tokensSignificativos(outro.texto);
              return tokensOutro.length >= 2 &&
                  tokensOutro[0] == tokens[0] &&
                  tokensOutro[1] == tokens[1];
            }).toList();
            if (candidatosComMesmoPar.length == 1) {
              encontrados.add(nomeCompleto);
            } else if (candidatosComMesmoPar.length > 1) {
              debugPrint(
                '[PDF][NOME][AMBÍGUO] "$parVisivel" aparece no PDF, mas '
                    'identifica ${candidatosComMesmoPar.length} cadastros. '
                    'Nenhum bloqueio será atribuído por esse par.',
              );
            }
          }
          // Se o PDF exibir somente o primeiro nome, aceita-o apenas quando
          // ele for único no cadastro e não fizer parte do nome de outra pessoa
          // na mesma linha (ex.: não confundir Victor Gabriel com Gabriel Franco).
        }

        final quantidadeMesmoPrimeiroNome = nomeVoluntarios.where((outro) {
          final tokensOutro = tokensSignificativos(outro.texto);
          return tokensOutro.isNotEmpty && tokensOutro.first == primeiroNome;
        }).length;
        if (quantidadeMesmoPrimeiroNome == 1 &&
            _textoPdfContemNome(trechoNormalizado, primeiroNome) &&
            _primeiroNomeEstaIsoladoNoTrechoPdf(
              trechoNormalizado: trechoNormalizado,
              primeiroNome: primeiroNome,
              nomeCadastroAtual: voluntario.texto,
            )) {
          encontrados.add(nomeCompleto);
        }
      }
    }
    return encontrados;
  }

  /// Reconstrói cada linha da tabela pelas coordenadas reais do PDF.
  /// A extração textual pode agrupar o conteúdo por coluna; por isso, o texto
  /// entre duas datas nem sempre corresponde a uma linha da tabela.
  Map<String, String> _montarTrechosPorDataPdf(List<dynamic> linhas) {
    final resultado = <String, String>{};
    for (final linhaData in linhas) {
      final chave = _extrairChaveDataPdf(linhaData.text);
      if (chave == null) continue;

      final limitesData = linhaData.bounds;
      final partesDaLinha = linhas.where((linha) {
        final limites = linha.bounds;
        final topoComum = limitesData.top > limites.top
            ? limitesData.top
            : limites.top;
        final baseComum = limitesData.bottom < limites.bottom
            ? limitesData.bottom
            : limites.bottom;
        final sobreposicaoVertical = baseComum - topoComum;
        final alturaMenor = limitesData.height < limites.height
            ? limitesData.height
            : limites.height;
        final centrosProximos =
            (limitesData.center.dy - limites.center.dy).abs() <= 4.0;
        return centrosProximos ||
            (alturaMenor > 0 && sobreposicaoVertical >= alturaMenor * 0.35);
      }).toList()
        ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));

      final textoLinha = partesDaLinha
          .map((parte) => parte.text.trim())
          .where((parte) => parte.isNotEmpty)
          .join(' ');
      if (textoLinha.isNotEmpty) {
        resultado.update(
          chave['dia']!,
              (atual) => '$atual $textoLinha',
          ifAbsent: () => textoLinha,
        );
      }
    }
    for (final entrada in resultado.entries) {
      debugPrint('[PDF][LINHA VISUAL] ${entrada.key}: ${entrada.value}');
    }
    return resultado;
  }

  String? _extrairTrechoDaDataPdf(
      String textoPdf,
      String diaChave, {
        Map<String, String>? trechosPorData,
      }) {
    if (trechosPorData != null) {
      // Não recua para um recorte textual quando a extração geométrica foi
      // solicitada: isso poderia misturar nomes de datas diferentes.
      return trechosPorData[diaChave];
    }
    final regexDatas = RegExp(
      r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{4}|\d{4}-\d{1,2}-\d{1,2})\b',
    );
    final ocorrencias = regexDatas.allMatches(textoPdf).toList();
    for (int indice = 0; indice < ocorrencias.length; indice++) {
      final ocorrencia = ocorrencias[indice];
      final chave = _extrairChaveDataPdf(ocorrencia.group(0) ?? '');
      if (chave == null || chave['dia'] != diaChave) continue;
      final quebraAnterior = textoPdf.lastIndexOf('\n', ocorrencia.start - 1);
      final inicioLinha = quebraAnterior < 0 ? 0 : quebraAnterior + 1;
      final inicioAnterior = indice > 0 ? ocorrencias[indice - 1].end : 0;
      final inicioTrecho = inicioLinha > inicioAnterior
          ? inicioLinha
          : inicioAnterior;
      final fimTrecho = indice + 1 < ocorrencias.length
          ? ocorrencias[indice + 1].start
          : textoPdf.length;
      if (fimTrecho <= inicioTrecho) return null;
      return textoPdf.substring(inicioTrecho, fimTrecho);
    }
    return null;
  }

  bool _nomeBrutoDoGeminiTemEvidenciaNaData({
    required String nomeBruto,
    required String trechoDaData,
    required List<CheckBoxModeloVoluntario> voluntariosCorrespondentes,
  }) {
    final trechoNormalizado = _normalizarTextoComparacaoPdf(trechoDaData);
    const conectores = <String>{'de', 'da', 'das', 'do', 'dos', 'e'};
    final nomeLimpo = nomeBruto
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    List<String> tokensSignificativos(String nome) {
      return _normalizarTextoComparacaoPdf(nome)
          .split(' ')
          .where((token) => token.isNotEmpty && !conectores.contains(token))
          .toList();
    }

    bool primeiroNomeIsoladoEUnico(String primeiroNome, String cadastro) {
      final candidatosComMesmoPrimeiroNome = nomeVoluntarios.where((outro) {
        final tokensOutro = tokensSignificativos(outro.texto);
        return tokensOutro.isNotEmpty && tokensOutro.first == primeiroNome;
      }).length;
      final tokensCadastro = tokensSignificativos(cadastro);
      return candidatosComMesmoPrimeiroNome == 1 &&
          tokensCadastro.isNotEmpty &&
          tokensCadastro.first == primeiroNome &&
          _textoPdfContemNome(trechoNormalizado, primeiroNome) &&
          _primeiroNomeEstaIsoladoNoTrechoPdf(
            trechoNormalizado: trechoNormalizado,
            primeiroNome: primeiroNome,
            nomeCadastroAtual: cadastro,
          );
    }

    // Nomes compostos em uma mesma célula (ex.: "Felipe Henrique e Jhonatan")
    // precisam ter evidência individual e não podem depender apenas do primeiro.
    final partes = nomeLimpo.split(RegExp(r'\s+e\s+', caseSensitive: false));
    if (partes.length != voluntariosCorrespondentes.length) return false;

    for (int indice = 0; indice < partes.length; indice++) {
      final tokens = tokensSignificativos(partes[indice]);
      final voluntario = voluntariosCorrespondentes[indice];
      final cadastro = tokensSignificativos(voluntario.texto);
      if (tokens.isEmpty || cadastro.isEmpty) return false;

      final primeiroNome = tokens.first;
      if (!_textoPdfContemNome(trechoNormalizado, primeiroNome)) return false;

      if (tokens.length > 1) {
        // Primeiro tenta a comprovação forte por nome + sobrenome visíveis.
        final parObservado = '${tokens[0]} ${tokens[1]}';
        if (_textoPdfContemNome(trechoNormalizado, parObservado)) {
          if (cadastro.length < 2 ||
              cadastro[0] != tokens[0] ||
              cadastro[1] != tokens[1]) {
            return false;
          }
          final candidatosComMesmoPar = nomeVoluntarios.where((outro) {
            final tokensOutro = tokensSignificativos(outro.texto);
            return tokensOutro.length >= 2 &&
                tokensOutro[0] == tokens[0] &&
                tokensOutro[1] == tokens[1];
          }).length;
          if (candidatosComMesmoPar != 1) return false;
        } else {
          // Alguns PDFs mostram somente o primeiro nome, embora o Gemini
          // complete a resposta com o nome integral do cadastro. Aceite essa
          // evidência mais curta apenas quando o primeiro nome identifica uma
          // única pessoa e não é o segundo nome de outra pessoa na mesma linha.
          if (!primeiroNomeIsoladoEUnico(primeiroNome, voluntario.texto)) {
            return false;
          }
        }
      } else {
        if (!primeiroNomeIsoladoEUnico(primeiroNome, voluntario.texto)) {
          return false;
        }
      }
    }
    return true;
  }

  Set<String> _extrairDatasPdf(String textoPdf) {
    final datas = <String>{};
    final regexDatas = RegExp(
      r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{4}|\d{4}-\d{1,2}-\d{1,2})\b',
    );
    for (final ocorrencia in regexDatas.allMatches(textoPdf)) {
      final chaves = _extrairChaveDataPdf(ocorrencia.group(0) ?? '');
      if (chaves != null) datas.add(chaves['dia']!);
    }
    return datas;
  }

  Map<String, Set<String>> _extrairBloqueiosPdfLocalmente(
      String textoPdf, {
        Map<String, String>? trechosPorData,
      }) {
    final resultado = <String, Set<String>>{};
    final regexDatas = RegExp(
      r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{4}|\d{4}-\d{1,2}-\d{1,2})\b',
    );
    final ocorrencias = regexDatas.allMatches(textoPdf).toList();

    for (int indice = 0; indice < ocorrencias.length; indice++) {
      final ocorrencia = ocorrencias[indice];
      final chaves = _extrairChaveDataPdf(ocorrencia.group(0) ?? '');
      if (chaves == null) continue;

      // Usa somente a linha visual reconstruída por coordenadas quando o
      // mapa foi fornecido. Sem uma linha comprovada, não cria bloqueio.
      final quebraAnterior = textoPdf.lastIndexOf('\n', ocorrencia.start - 1);
      final inicioLinha = quebraAnterior < 0 ? 0 : quebraAnterior + 1;
      final inicioAnterior = indice > 0 ? ocorrencias[indice - 1].end : 0;
      final inicioTrecho =
      inicioLinha > inicioAnterior ? inicioLinha : inicioAnterior;
      final fimTrecho =
      indice + 1 < ocorrencias.length
          ? ocorrencias[indice + 1].start
          : textoPdf.length;
      if (fimTrecho <= inicioTrecho) continue;

      final trecho = trechosPorData != null
          ? trechosPorData[chaves['dia']!]
          : textoPdf.substring(inicioTrecho, fimTrecho);
      if (trecho == null || trecho.trim().isEmpty) continue;
      final nomes = _nomesCadastradosMencionadosNoTrechoPdf(trecho);
      if (nomes.isEmpty) continue;
      resultado.putIfAbsent(chaves['dia']!, () => <String>{}).addAll(nomes);
    }

    return resultado;
  }

  void _mesclarRegistrosPdfDoGemini(
      Map<String, Set<String>> destino,
      dynamic registros, {
        required String textoPdf,
        required Map<String, String> trechosPorData,
        Set<String>? datasComFuncaoSemNome,
        Set<String>? datasComNomeNaoComprovado,
        Set<String>? nomesNaoComprovados,
      }) {
    if (registros is! List) return;
    for (final item in registros) {
      if (item is! Map) continue;
      final dataTexto = item['data']?.toString() ?? '';
      final chaves = _extrairChaveDataPdf(dataTexto);
      if (chaves == null) continue;
      final diaChave = chaves['dia']!;
      final trechoDaData = _extrairTrechoDaDataPdf(
        textoPdf,
        diaChave,
        trechosPorData: trechosPorData,
      );

      final nomesBrutos =
          item['nomes'] ?? item['voluntarios'] ?? item['pessoas'];
      final nomes = nomesBrutos is List
          ? nomesBrutos.map((nome) => nome.toString()).toList()
          : nomesBrutos is String
          ? nomesBrutos.split(RegExp(r'[,;|\n]'))
          : const <String>[];

      final nomesValidados = <String>{};
      for (final nome in nomes) {
        final nomeObservado = nome.toString().trim();
        if (nomeObservado.isEmpty) continue;
        final voluntariosCorrespondentes =
        _localizarVoluntariosPorNomePdf(nomeObservado);
        if (voluntariosCorrespondentes.isEmpty) {
          nomesNaoComprovados?.add(
            '$diaChave: $nomeObservado (sem correspondência segura no cadastro)',
          );
          // Repetir o OCR não resolve nomes sem correspondência no cadastro.
          debugPrint(
            '[PDF][NOME][NÃO COMPROVADO] "$nomeObservado" na data $diaChave '
                'não encontrou uma correspondência segura no cadastro.',
          );
          continue;
        }

        final temEvidencia = trechoDaData != null &&
            _nomeBrutoDoGeminiTemEvidenciaNaData(
              nomeBruto: nomeObservado,
              trechoDaData: trechoDaData,
              voluntariosCorrespondentes: voluntariosCorrespondentes,
            );
        if (!temEvidencia) {
          nomesNaoComprovados?.add('$diaChave: $nomeObservado (não aparece na linha da data)');
          datasComNomeNaoComprovado?.add(diaChave);
          debugPrint(
            '[PDF][NOME][REJEITADO POR EVIDÊNCIA] "$nomeObservado" foi '
                'sugerido pelo Gemini em $diaChave, mas não aparece na linha '
                'correspondente do texto extraído. Nenhum bloqueio será criado.',
          );
          continue;
        }

        for (final voluntario in voluntariosCorrespondentes) {
          nomesValidados.add(_normalizarTextoComparacaoPdf(voluntario.texto));
        }
      }

      final funcoesBrutas =
          item['funcoes'] ?? item['locais'] ?? item['atividades'];
      final possuiFuncao = funcoesBrutas is List
          ? funcoesBrutas.any((funcao) => funcao.toString().trim().isNotEmpty)
          : funcoesBrutas is String && funcoesBrutas.trim().isNotEmpty;
      if (nomesValidados.isEmpty && possuiFuncao) {
        datasComFuncaoSemNome?.add(diaChave);
      }
      if (nomesValidados.isNotEmpty) {
        destino.putIfAbsent(diaChave, () => <String>{}).addAll(nomesValidados);
      }
    }
  }

  Future<Map<String, Set<String>>> _extrairBloqueiosPdfComGemini({
    required String nomeArquivo,
    required List<int> bytesPdf,
    required String textoPdf,
    required Map<String, String> trechosPorData,
    Set<String>? datasComNomeNaoComprovado,
    Set<String>? nomesNaoComprovados,
    bool auditoriaIndependente = false,
  }) async {
    if (_geminiApiKey.trim().isEmpty) return {};
    _datasComFuncaoSemNomeNaRespostaGemini.clear();
    if (bytesPdf.length > 20 * 1024 * 1024) {
      throw FormatException(
        'O PDF "$nomeArquivo" não tem texto selecionável e é maior que 20 MB. '
            'Reduza o tamanho do arquivo ou gere uma versão com texto pesquisável.',
      );
    }

    final nomesCadastrados =
    nomeVoluntarios.map((voluntario) => voluntario.texto).toList();
    final instrucaoAuditoria =
    auditoriaIndependente
        ? '''
ESTA É UMA SEGUNDA CONFERÊNCIA INDEPENDENTE. NÃO copie nem presuma que a leitura anterior estava completa.
Reexamine visualmente TODAS as páginas e percorra cada linha da tabela, data por data.
Confira especialmente linhas que tenham função/local preenchido, mas pareçam estar sem nome.
Verifique se algum nome ficou em outra coluna, quebra de linha ou célula mesclada.
Inclua todos os nomes visíveis associados à data, mesmo que já tenha identificado outro nome nessa data.
Se uma data realmente estiver sem pessoa escalada, retorne a data com nomes=[] e funcoes=[]; não invente nomes.
'''
        : '';
    final prompt = '''
$instrucaoAuditoria
Leia cuidadosamente todas as páginas deste PDF, que contém uma escala de pessoas.
Extraia somente as associações que aparecem no documento entre DATA e PESSOAS escaladas.
A data deve estar no formato ISO YYYY-MM-DD. Para cada data, retorne todos os nomes
que aparecem escalados naquele dia, mesmo que estejam em funções/locais diferentes.
Nos campos "nomes", escreva o nome EXATAMENTE como está visível no PDF (por exemplo,
"Hemillyn" ou "Gabrielle Santos"). NÃO complete o primeiro nome com sobrenomes do
cadastro, NÃO retorne IDs internos, nomes em snake_case ou nomes que não estejam impressos.
A associação com o cadastro será feita pelo aplicativo após validar a evidência visual.
Não confunda data de emissão, rodapé ou data de criação com a data da escala.
Não invente nomes, datas ou funções. Quando a data de uma linha não estiver clara,
não crie um registro para ela.

Os voluntários cadastrados no aplicativo são:
${jsonEncode(nomesCadastrados)}

A lista de cadastros serve somente como referência interna para o aplicativo.
Não substitua o texto visível pelos nomes completos do cadastro. Se o PDF mostrar só o
primeiro nome e houver mais de uma pessoa cadastrada com esse primeiro nome, transcreva
somente o primeiro nome; o aplicativo decidirá se a associação é segura.

Retorne exclusivamente JSON válido neste formato:
{
  "registros": [
    {"data": "2026-11-29", "nomes": ["Danilo"], "funcoes": ["Púlpito"]}
  ]
}
''';

    final modelosBase =
    auditoriaIndependente ? _modelosGeminiPrecisos : _modelosGeminiRapidos;
    final modelosPdf = modelosBase
        .where((modelo) =>
    !_modelosGeminiComQuotaEsgotadaNestaConferencia.contains(modelo))
        .toList();
    if (modelosPdf.isEmpty) {
      debugPrint(
        '[GEMINI][PDF] Nenhum modelo alternativo disponível nesta conferência; '
            'os modelos já consultados atingiram a quota diária.',
      );
      return {};
    }
    for (final modelo in modelosPdf) {
      try {
        await _atualizarEtapaCarregamento(
          auditoriaIndependente
              ? 'Fazendo uma segunda conferência visual do PDF "$nomeArquivo"...'
              : 'O PDF "$nomeArquivo" precisa de leitura visual. Conferindo com o Gemini...',
        );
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
                  'Você extrai dados de escalas. Copie os nomes exatamente como impressos no PDF; nunca complete com o nome integral do cadastro nem retorne IDs internos. Associe cada nome somente à data comprovada visualmente. Não invente dados. Retorne apenas JSON válido.',
                },
              ],
            },
            'contents': [
              {
                'parts': [
                  {'text': prompt},
                  {
                    'inlineData': {
                      'mimeType': 'application/pdf',
                      'data': base64Encode(bytesPdf),
                    },
                  },
                ],
              },
            ],
            'generationConfig': {
              'responseMimeType': 'application/json',
              'maxOutputTokens': 8192,
              'thinkingConfig': {'thinkingLevel': 'LOW'},
            },
          }),
        )
            .timeout(
          Duration(seconds: modelo == 'gemini-3.5-flash-lite' ? 30 : 25),
        );

        if (response.statusCode != 200) {
          _debugGemini('ERRO AO LER PDF COM GEMINI', {
            'arquivo': nomeArquivo,
            'modelo': modelo,
            'statusCode': response.statusCode,
            'body': response.body,
          });

          if (response.statusCode == 401 || response.statusCode == 403) {
            _adicionarAvisoGemini(
              'A chave do Gemini foi recusada (HTTP ${response.statusCode}). '
                  'Confira a chave e a permissão para usar a API Generative Language. '
                  'A leitura visual do PDF não será concluída; confira o arquivo manualmente.',
            );
            return {};
          }

          if (response.statusCode == 429) {
            _modelosGeminiComQuotaEsgotadaNestaConferencia.add(modelo);
            debugPrint(
              '[GEMINI][PDF] HTTP 429 em $modelo. Sem repetir o mesmo modelo; '
                  'tentando a opção alternativa, quando disponível.',
            );
          }
          continue;
        }

        final decoded = jsonDecode(response.body);
        if (decoded is! Map) continue;
        final candidates = decoded['candidates'];
        if (candidates is! List ||
            candidates.isEmpty ||
            candidates.first is! Map) {
          continue;
        }
        final content = candidates.first['content'];
        final parts = content is Map ? content['parts'] : null;
        if (parts is! List || parts.isEmpty || parts.first is! Map) continue;
        final raw = (parts.first as Map)['text']?.toString().trim() ?? '';
        if (raw.isEmpty) continue;
        final clean =
        raw
            .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
            .replaceAll(RegExp(r'^```\s*'), '')
            .replaceAll(RegExp(r'\s*```$'), '')
            .trim();
        final resultado = jsonDecode(clean);
        if (resultado is! Map) continue;

        final bloqueios = <String, Set<String>>{};
        _mesclarRegistrosPdfDoGemini(
          bloqueios,
          resultado['registros'],
          textoPdf: textoPdf,
          trechosPorData: trechosPorData,
          datasComFuncaoSemNome: _datasComFuncaoSemNomeNaRespostaGemini,
          datasComNomeNaoComprovado: datasComNomeNaoComprovado,
          nomesNaoComprovados: nomesNaoComprovados,
        );
        _debugGemini('REGISTROS EXTRAÍDOS DO PDF PELO GEMINI - $nomeArquivo', {
          'modelo': modelo,
          'jsonRetornado': resultado,
          'bloqueiosValidadosComCadastro': bloqueios,
          'datasComNomeNaoComprovado': datasComNomeNaoComprovado?.toList() ?? const [],
          'nomesNaoComprovados': nomesNaoComprovados?.toList() ?? const [],
        });
        if (bloqueios.isNotEmpty) return bloqueios;
      } on TimeoutException {
        debugPrint(
          '[GEMINI][PDF] Timeout ao analisar "$nomeArquivo" com $modelo.',
        );
      } catch (e, stackTrace) {
        debugPrint(
          '[GEMINI][PDF] Falha ao analisar "$nomeArquivo" com $modelo: $e',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
    }
    return {};
  }

  Future<List<int>> _obterBytesArquivoPdf(PlatformFile arquivo) async {
    try {
      // A API atual do file_picker disponibiliza a leitura sob demanda.
      final bytes = await arquivo.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    } catch (erro) {
      debugPrint('[PDF] readAsBytes falhou para ${arquivo.name}: $erro');
    }

    // Compatibilidade com implementações que entregam um caminho local.
    final caminho = arquivo.path;
    if (caminho != null && caminho.trim().isNotEmpty) {
      final bytes = await File(caminho).readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    }
    throw FormatException(
      'Não foi possível acessar o conteúdo do arquivo "${arquivo.name}".',
    );
  }

  String _assinaturaConteudoPdf(String nomeArquivo, List<int> bytes) {
    // Considera todos os bytes: uma alteração no meio da tabela também deve
    // invalidar o histórico anterior, mesmo que cabeçalho/rodapé não mudem.
    return '$nomeArquivo|${bytes.length}|${Object.hashAll(bytes)}';
  }

  void _mesclarMapasBloqueiosPdf(
      Map<String, Set<String>> destino,
      Map<String, Set<String>> origem,
      ) {
    for (final entrada in origem.entries) {
      destino.putIfAbsent(entrada.key, () => <String>{}).addAll(entrada.value);
    }
  }

  Future<void> _analisarEscalasPdfAnexadas() async {
    _modelosGeminiComQuotaEsgotadaNestaConferencia.clear();
    _voluntariosJaEscaladosEmPdfPorData.clear();
    _quantidadeConflitosEncontradosNosPdfs = 0;
    if (_arquivosEscalasPdf.isEmpty) return;

    for (int indice = 0; indice < _arquivosEscalasPdf.length; indice++) {
      final arquivo = _arquivosEscalasPdf[indice];
      await _atualizarEtapaCarregamento(
        'Conferindo escala PDF ${indice + 1} de ${_arquivosEscalasPdf.length}: ${arquivo.name}...',
      );

      final bytes = await _obterBytesArquivoPdf(arquivo);
      final assinatura = _assinaturaConteudoPdf(arquivo.name, bytes);
      String textoExtraido = '';
      var trechosPorData = <String, String>{};
      try {
        final documento = PdfDocument(inputBytes: bytes);
        try {
          final extrator = PdfTextExtractor(documento);
          textoExtraido = extrator.extractText(layoutText: true);
          // Extrai página por página: as coordenadas verticais reiniciam em
          // cada página e não podem ser usadas para juntar linhas de páginas
          // diferentes que por acaso ocupem a mesma posição.
          for (int pagina = 0; pagina < documento.pages.count; pagina++) {
            final linhasDaPagina = extrator.extractTextLines(
              startPageIndex: pagina,
              endPageIndex: pagina,
            );
            final trechosDaPagina =
            _montarTrechosPorDataPdf(linhasDaPagina);
            for (final entrada in trechosDaPagina.entries) {
              trechosPorData.update(
                entrada.key,
                    (atual) => '$atual ${entrada.value}',
                ifAbsent: () => entrada.value,
              );
            }
          }
        } finally {
          documento.dispose();
        }
      } catch (e, stackTrace) {
        debugPrint(
          '[PDF][ERRO] Não foi possível extrair texto de ${arquivo.name}: $e',
        );
        debugPrintStack(stackTrace: stackTrace);
      }

      final bloqueiosLocais = _extrairBloqueiosPdfLocalmente(
        textoExtraido,
        trechosPorData: trechosPorData,
      );
      final datasExtraidasDoTexto = _extrairDatasPdf(textoExtraido);
      final datasSemNomeNaLeituraLocal =
      datasExtraidasDoTexto
          .where((data) => !(bloqueiosLocais[data]?.isNotEmpty ?? false))
          .toSet();
      final textoNormalizado = _normalizarTextoComparacaoPdf(textoExtraido);
      final contemNomeCadastrado = nomeVoluntarios.any((voluntario) {
        return _textoPdfContemNome(textoNormalizado, voluntario.texto) ||
            _textoPdfContemNome(
              textoNormalizado,
              _normalizarTextoComparacaoPdf(voluntario.texto).split(' ').first,
            );
      });
      final possuiDataCompleta = RegExp(
        r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{4}|\d{4}-\d{1,2}-\d{1,2})\b',
      ).hasMatch(textoExtraido);
      final pdfSemTexto = textoExtraido.trim().isEmpty;

      // Começa pela leitura local. Ela nunca é descartada quando o Gemini
      // encontra nomes adicionais; os resultados são unidos por data.
      final bloqueiosArquivo = <String, Set<String>>{};
      _mesclarMapasBloqueiosPdf(bloqueiosArquivo, bloqueiosLocais);

      // Solicita leitura visual se for PDF escaneado, se faltarem datas/nome
      // no texto extraído ou se a leitura local não encontrou nenhuma associação.
      final precisaLeituraVisual =
          pdfSemTexto ||
              !possuiDataCompleta ||
              datasSemNomeNaLeituraLocal.isNotEmpty ||
              bloqueiosLocais.isEmpty;
      Map<String, Set<String>> bloqueiosGemini = {};
      Map<String, Set<String>> bloqueiosAuditoria = {};
      final datasFuncaoSemNomeGemini = <String>{};
      final datasComNomeNaoComprovadoGemini = <String>{};
      final nomesNaoComprovadosGemini = <String>{};
      var auditoriaIndependenteExecutada = false;
      if (precisaLeituraVisual && _geminiApiKey.trim().isNotEmpty) {
        await _atualizarEtapaCarregamento(
          'O PDF "${arquivo.name}" precisa de conferência visual. Lendo datas e nomes...',
        );
        bloqueiosGemini = await _extrairBloqueiosPdfComGemini(
          nomeArquivo: arquivo.name,
          bytesPdf: bytes,
          textoPdf: textoExtraido,
          trechosPorData: trechosPorData,
          datasComNomeNaoComprovado: datasComNomeNaoComprovadoGemini,
          nomesNaoComprovados: nomesNaoComprovadosGemini,
        );
        datasFuncaoSemNomeGemini.addAll(_datasComFuncaoSemNomeNaRespostaGemini);
        _mesclarMapasBloqueiosPdf(bloqueiosArquivo, bloqueiosGemini);

        // PDFs escaneados e PDFs com linhas/data sem nome recebem uma segunda
        // leitura independente. A união evita que uma leitura posterior apague
        // um nome que já foi validado na primeira.
        final datasComNomeNaoComprovadoSemQualquerPessoaValidada =
        datasComNomeNaoComprovadoGemini.where((data) {
          return !(bloqueiosArquivo[data]?.isNotEmpty ?? false);
        }).toSet();
        final datasSemNomeLocalAindaSemPessoaValidada =
        datasSemNomeNaLeituraLocal.where((data) {
          return !(bloqueiosArquivo[data]?.isNotEmpty ?? false);
        }).toSet();
        final precisaAuditoriaIndependente =
            pdfSemTexto ||
                // A segunda chamada só é necessária para datas que continuam
                // sem qualquer associação depois de unir a leitura local e a
                // primeira resposta do Gemini. Uma sugestão extra rejeitada
                // não deve disparar outra leitura se a data já foi resolvida.
                datasSemNomeLocalAindaSemPessoaValidada.isNotEmpty ||
                datasComNomeNaoComprovadoSemQualquerPessoaValidada.isNotEmpty;
        if (precisaAuditoriaIndependente) {
          auditoriaIndependenteExecutada = true;
          await _atualizarEtapaCarregamento(
            'Fazendo uma segunda conferência do PDF "${arquivo.name}" para procurar nomes que possam ter passado despercebidos...',
          );
          bloqueiosAuditoria = await _extrairBloqueiosPdfComGemini(
            nomeArquivo: arquivo.name,
            bytesPdf: bytes,
            textoPdf: textoExtraido,
            trechosPorData: trechosPorData,
            datasComNomeNaoComprovado: datasComNomeNaoComprovadoGemini,
            nomesNaoComprovados: nomesNaoComprovadosGemini,
            auditoriaIndependente: true,
          );
          datasFuncaoSemNomeGemini.addAll(
            _datasComFuncaoSemNomeNaRespostaGemini,
          );
          _mesclarMapasBloqueiosPdf(bloqueiosArquivo, bloqueiosAuditoria);
        }
      }

      // Se o mesmo conteúdo já foi conferido nesta tela, preserva associações
      // anteriores. Isso evita que uma resposta posterior do Gemini, que omita
      // uma linha já identificada, libere indevidamente o voluntário naquele dia.
      final historico = _historicoBloqueiosPdfPorAssinatura.putIfAbsent(
        assinatura,
            () => <String, Set<String>>{},
      );
      final tinhaHistoricoAnterior = historico.isNotEmpty;
      final divergenciasHistorico = <String, Map<String, List<String>>>{};
      for (final entrada in historico.entries) {
        final nomesAtuais = bloqueiosArquivo[entrada.key] ?? <String>{};
        final omitidosNestaLeitura = entrada.value.difference(nomesAtuais);
        if (omitidosNestaLeitura.isNotEmpty) {
          divergenciasHistorico[entrada.key] = {
            'preservadosDaLeituraAnterior': omitidosNestaLeitura.toList(),
          };
          debugPrint(
            '[PDF][DIVERGÊNCIA] ${arquivo.name}: a nova leitura não retornou '
                '${omitidosNestaLeitura.toList()} na data ${entrada.key}. '
                'A associação da leitura anterior será preservada.',
          );
        }
      }
      _mesclarMapasBloqueiosPdf(bloqueiosArquivo, historico);
      _mesclarMapasBloqueiosPdf(historico, bloqueiosArquivo);

      if (bloqueiosArquivo.isEmpty && (pdfSemTexto || !possuiDataCompleta)) {
        final motivo = pdfSemTexto
            ? 'O PDF parece ser digitalizado como imagem e não possui texto extraível.'
            : 'Não encontrei datas completas no formato DD/MM/AAAA ou AAAA-MM-DD.';
        throw FormatException(
          'Não foi possível ler a estrutura de "${arquivo.name}". $motivo '
              'Revise o arquivo antes de gerar a escala.',
        );
      }

      if (bloqueiosArquivo.isEmpty && contemNomeCadastrado) {
        _adicionarAvisoGemini(
          'O PDF "${arquivo.name}" contém nomes do cadastro, mas não foi possível '
              'associá-los com segurança às datas. A geração continuará sem criar '
              'bloqueios incertos; confira esse PDF manualmente antes de publicar a escala.',
        );
        debugPrint(
          '[PDF][AVISO][SEM BLOQUEIOS] ${arquivo.name}: há nomes do cadastro '
              'no arquivo, mas nenhum vínculo data/nome passou pela validação. '
              'A geração continuará com aviso, sem criar bloqueios por suposição.',
        );
      }

      final datasSemAssociacaoFinal =
      datasSemNomeNaLeituraLocal
          .where((data) => !(bloqueiosArquivo[data]?.isNotEmpty ?? false))
          .toSet();
      final datasParaRevisao = <String>{
        ...datasSemAssociacaoFinal,
        ...datasFuncaoSemNomeGemini,
        ...datasComNomeNaoComprovadoGemini,
      };
      if (datasParaRevisao.isNotEmpty) {
        debugPrint(
          '[PDF][REVISAR] ${arquivo.name}: há funções/linhas sem nome associado nas datas '
              '${datasParaRevisao.toList()}. Confira visualmente se estão realmente vazias; '
              'o aplicativo não inventou nem atribuiu um voluntário por suposição.',
        );
        _adicionarAvisoGemini(
          'No PDF "${arquivo.name}", algumas datas ainda têm nomes ou funções '
              'sem correspondência segura (${datasParaRevisao.length} data(s)). '
              'Os voluntários identificados foram bloqueados normalmente; confira os demais manualmente.',
        );
      }
      if (bloqueiosArquivo.isEmpty) {
        debugPrint(
          '[PDF][AVISO] ${arquivo.name}: não foram encontrados nomes dos voluntários atuais. '
              'As datas foram reconhecidas, mas nenhum bloqueio por nome foi criado.',
        );
      }

      _mesclarMapasBloqueiosPdf(
        _voluntariosJaEscaladosEmPdfPorData,
        bloqueiosArquivo,
      );
      _debugGemini('RESUMO DE CONFERÊNCIA DO PDF - ${arquivo.name}', {
        'datasComNomesEncontrados': bloqueiosArquivo.keys.toList(),
        'nomesPorData': bloqueiosArquivo,
        'datasSemNomeNaLeituraLocal': datasSemNomeNaLeituraLocal.toList(),
        'datasSemAssociacaoAposTodasAsLeituras':
        datasSemAssociacaoFinal.toList(),
        'datasComFuncaoMasSemNomeNaLeituraGemini':
        datasFuncaoSemNomeGemini.toList(),
        'nomesEncontradosNaPrimeiraLeituraGemini': bloqueiosGemini,
        'nomesAcrescentadosNaSegundaConferencia': bloqueiosAuditoria,
        'divergenciasComLeiturasAnteriores': divergenciasHistorico,
        'segundaConferenciaExecutada': auditoriaIndependenteExecutada,
        'origem': [
          if (bloqueiosLocais.isNotEmpty) 'extracao_local',
          if (bloqueiosGemini.isNotEmpty) 'gemini',
          if (bloqueiosAuditoria.isNotEmpty) 'auditoria_gemini',
          if (tinhaHistoricoAnterior) 'historico_da_sessao',
        ].join('+'),
      });
    }

    _quantidadeConflitosEncontradosNosPdfs = _voluntariosJaEscaladosEmPdfPorData
        .values
        .fold<int>(0, (total, nomes) => total + nomes.length);
    debugPrint(
      '[PDF] Conferência concluída. Arquivos=${_arquivosEscalasPdf.length}; '
          'datas com voluntários=${_voluntariosJaEscaladosEmPdfPorData.length}; '
          'associações data/nome=$_quantidadeConflitosEncontradosNosPdfs.',
    );

    await _atualizarEtapaCarregamento(
      _quantidadeConflitosEncontradosNosPdfs == 0
          ? 'PDFs conferidos. Nenhum conflito com voluntários cadastrados foi identificado.'
          : 'PDFs conferidos. $_quantidadeConflitosEncontradosNosPdfs escalação(ões) anterior(es) serão respeitadas.',
    );
  }

  bool _voluntarioJaEstaEmEscalaPdf(String nomeVoluntario, String diaAtual) {
    if (diaAtual.trim().isEmpty) return false;
    final bloqueados =
        _voluntariosJaEscaladosEmPdfPorData[diaAtual] ?? const <String>{};
    return bloqueados.contains(_normalizarTextoComparacaoPdf(nomeVoluntario));
  }

  /// Remove todos os PDFs anexados e descarta os bloqueios que foram
  /// calculados a partir deles. A próxima geração será feita sem esses PDFs.
  void _removerTodosPdfs() {
    if (_arquivosEscalasPdf.isEmpty) return;

    setState(() {
      _arquivosEscalasPdf.clear();
      _voluntariosJaEscaladosEmPdfPorData.clear();
      _quantidadeConflitosEncontradosNosPdfs = 0;
    });

    debugPrint('[PDF] Todos os PDFs anexados foram removidos.');
  }

  Future<void> _selecionarEscalasPdf() async {
    try {
      // Seleção múltipla explícita: permite anexar várias escalas em PDF
      // na mesma operação.
      final arquivosSelecionados = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (!mounted || arquivosSelecionados.isEmpty) return;

      final arquivosNovos =
      arquivosSelecionados.where((arquivo) {
        final ehPdf = arquivo.name.toLowerCase().endsWith('.pdf');
        // Evita anexar o mesmo nome mais de uma vez. Não usa PlatformFile.size,
        // removido nas versões atuais do file_picker.
        final jaExiste = _arquivosEscalasPdf.any((existente) {
          if (existente.path != null && arquivo.path != null) {
            return existente.path == arquivo.path;
          }
          return existente.name == arquivo.name;
        });
        return ehPdf && !jaExiste;
      }).toList();
      if (arquivosNovos.isEmpty) return;

      setState(() {
        _arquivosEscalasPdf.addAll(arquivosNovos);
        _voluntariosJaEscaladosEmPdfPorData.clear();
        _quantidadeConflitosEncontradosNosPdfs = 0;
      });
    } catch (e) {
      if (!mounted) return;
      MetodosAuxiliares.chamarExibirMensagemErro("Não foi possível anexar os PDFs: $e", context);
    }
  }

}
