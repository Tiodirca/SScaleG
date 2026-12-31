part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _PdfEscalasMixin on _TelaComRegrasIA {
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
    // Em nomes curtos, uma aproximação pode confundir pessoas diferentes.
    // Permitimos até 1 erro a partir de 6 letras e até 2 a partir de 8.
    if (nome.length >= 8) return 2;
    if (nome.length >= 6) return 1;
    return 0;
  }

  CheckBoxModeloVoluntario? _localizarVoluntarioPorNomePdf(
      String nomeEncontrado,
      ) {
    final nomeNormalizado = _normalizarTextoComparacaoPdf(nomeEncontrado);
    if (nomeNormalizado.isEmpty) return null;

    final correspondenciaCompleta = nomeVoluntarios.where((voluntario) {
      return _normalizarTextoComparacaoPdf(voluntario.texto) ==
          nomeNormalizado;
    }).toList();
    if (correspondenciaCompleta.length == 1) {
      return correspondenciaCompleta.first;
    }
    if (correspondenciaCompleta.length > 1) return null;

    // Muitos PDFs exibem apenas o primeiro nome. Só aceitamos essa forma
    // quando ele identifica um único voluntário cadastrado no aplicativo.
    final tokensEncontrados = nomeNormalizado.split(' ');
    final primeiroNome = tokensEncontrados.first;
    final candidatosMesmoPrimeiroNome = nomeVoluntarios.where((voluntario) {
      final nomeCadastrado =
      _normalizarTextoComparacaoPdf(voluntario.texto);
      return nomeCadastrado.split(' ').first == primeiroNome;
    }).toList();
    if (candidatosMesmoPrimeiroNome.length == 1) {
      return candidatosMesmoPrimeiroNome.first;
    }

    // Corrige pequenos erros de leitura/OCR (por exemplo, "Benetido" no PDF
    // quando o cadastro contém "Benedito"). A aproximação é feita pelo
    // primeiro nome e só é aceita se houver um único melhor resultado.
    final sobrenomesEncontrados = tokensEncontrados.skip(1).toSet();
    final candidatosAproximados = <({
    CheckBoxModeloVoluntario voluntario,
    int distancia,
    int sobrenomesCoincidentes,
    })>[];

    for (final voluntario in nomeVoluntarios) {
      final nomeCadastrado =
      _normalizarTextoComparacaoPdf(voluntario.texto);
      if (nomeCadastrado.isEmpty) continue;
      final tokensCadastrados = nomeCadastrado.split(' ');
      final primeiroNomeCadastrado = tokensCadastrados.first;
      final limite = [
        _limiteEdicaoNomePdf(primeiroNome),
        _limiteEdicaoNomePdf(primeiroNomeCadastrado),
      ].reduce((a, b) => a < b ? a : b);
      if (limite == 0) continue;

      final distancia = _distanciaEdicaoNomePdf(
        primeiroNome,
        primeiroNomeCadastrado,
      );
      if (distancia > limite) continue;

      final sobrenomesCadastrados = tokensCadastrados.skip(1).toSet();
      final sobrenomesCoincidentes = sobrenomesEncontrados
          .intersection(sobrenomesCadastrados)
          .length;
      candidatosAproximados.add((
      voluntario: voluntario,
      distancia: distancia,
      sobrenomesCoincidentes: sobrenomesCoincidentes,
      ));
    }

    if (candidatosAproximados.isEmpty) return null;
    candidatosAproximados.sort((a, b) {
      final porDistancia = a.distancia.compareTo(b.distancia);
      if (porDistancia != 0) return porDistancia;
      return b.sobrenomesCoincidentes.compareTo(a.sobrenomesCoincidentes);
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
          '(distância de edição=${melhor.distancia}).',
    );
    return melhor.voluntario;
  }

  Set<String> _nomesCadastradosMencionadosNoTrechoPdf(String trecho) {
    final trechoNormalizado = _normalizarTextoComparacaoPdf(trecho);
    final encontrados = <String>{};
    for (final voluntario in nomeVoluntarios) {
      final nomeCompleto = _normalizarTextoComparacaoPdf(voluntario.texto);
      if (_textoPdfContemNome(trechoNormalizado, nomeCompleto)) {
        encontrados.add(_normalizarTextoComparacaoPdf(voluntario.texto));
        continue;
      }

      final primeiroNome = nomeCompleto.split(' ').first;
      if (primeiroNome.isEmpty) continue;
      final quantidadeMesmoPrimeiroNome =
          nomeVoluntarios.where((outro) {
            return _normalizarTextoComparacaoPdf(
              outro.texto,
            ).split(' ').first ==
                primeiroNome;
          }).length;
      if (quantidadeMesmoPrimeiroNome == 1 &&
          _textoPdfContemNome(trechoNormalizado, primeiroNome)) {
        encontrados.add(_normalizarTextoComparacaoPdf(voluntario.texto));
      }
    }
    return encontrados;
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

  Map<String, Set<String>> _extrairBloqueiosPdfLocalmente(String textoPdf) {
    final resultado = <String, Set<String>>{};
    final regexDatas = RegExp(
      r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{4}|\d{4}-\d{1,2}-\d{1,2})\b',
    );
    final ocorrencias = regexDatas.allMatches(textoPdf).toList();

    for (int indice = 0; indice < ocorrencias.length; indice++) {
      final ocorrencia = ocorrencias[indice];
      final chaves = _extrairChaveDataPdf(ocorrencia.group(0) ?? '');
      if (chaves == null) continue;

      // Inclui o início da linha da data (algumas tabelas colocam a data
      // depois do nome/função) e todo o conteúdo até a próxima data.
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

      final trecho = textoPdf.substring(inicioTrecho, fimTrecho);
      final nomes = _nomesCadastradosMencionadosNoTrechoPdf(trecho);
      if (nomes.isEmpty) continue;
      resultado.putIfAbsent(chaves['dia']!, () => <String>{}).addAll(nomes);
    }

    return resultado;
  }

  void _mesclarRegistrosPdfDoGemini(
      Map<String, Set<String>> destino,
      dynamic registros, {
        Set<String>? datasComFuncaoSemNome,
      }) {
    if (registros is! List) return;
    for (final item in registros) {
      if (item is! Map) continue;
      final dataTexto = item['data']?.toString() ?? '';
      final chaves = _extrairChaveDataPdf(dataTexto);
      if (chaves == null) continue;

      final nomesBrutos =
          item['nomes'] ?? item['voluntarios'] ?? item['pessoas'];
      final nomes =
      nomesBrutos is List
          ? nomesBrutos.map((nome) => nome.toString()).toList()
          : nomesBrutos is String
          ? nomesBrutos.split(RegExp(r'[,;|\n]'))
          : const <String>[];

      final nomesValidados = <String>{};
      for (final nome in nomes) {
        final voluntario = _localizarVoluntarioPorNomePdf(nome);
        if (voluntario == null) continue;
        nomesValidados.add(_normalizarTextoComparacaoPdf(voluntario.texto));
      }

      final funcoesBrutas =
          item['funcoes'] ?? item['locais'] ?? item['atividades'];
      final possuiFuncao =
      funcoesBrutas is List
          ? funcoesBrutas.any(
            (funcao) => funcao.toString().trim().isNotEmpty,
      )
          : funcoesBrutas is String && funcoesBrutas.trim().isNotEmpty;
      if (nomesValidados.isEmpty && possuiFuncao) {
        datasComFuncaoSemNome?.add(chaves['dia']!);
      }
      if (nomesValidados.isNotEmpty) {
        destino
            .putIfAbsent(chaves['dia']!, () => <String>{})
            .addAll(nomesValidados);
      }
    }
  }

  Future<Map<String, Set<String>>> _extrairBloqueiosPdfComGemini({
    required String nomeArquivo,
    required List<int> bytesPdf,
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
Não confunda data de emissão, rodapé ou data de criação com a data da escala.
Não invente nomes, datas ou funções. Quando a data de uma linha não estiver clara,
não crie um registro para ela.

Os voluntários cadastrados no aplicativo são:
${jsonEncode(nomesCadastrados)}

Use os nomes cadastrados quando houver correspondência clara. Se o PDF mostrar só o
primeiro nome e houver mais de uma pessoa cadastrada com esse primeiro nome, não escolha
uma pessoa por suposição.

Retorne exclusivamente JSON válido neste formato:
{
  "registros": [
    {"data": "2026-11-29", "nomes": ["Danilo"], "funcoes": ["Púlpito"]}
  ]
}
''';

    final modelosPdf =
    auditoriaIndependente ? _modelosGeminiPrecisos : _modelosGeminiRapidos;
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
                  'Você extrai dados de escalas. Seja conservador: associe cada nome somente à data e à função comprovadas visualmente no PDF. Não invente dados. Retorne apenas JSON válido.',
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
          datasComFuncaoSemNome: _datasComFuncaoSemNomeNaRespostaGemini,
        );
        _debugGemini('REGISTROS EXTRAÍDOS DO PDF PELO GEMINI - $nomeArquivo', {
          'modelo': modelo,
          'jsonRetornado': resultado,
          'bloqueiosValidadosComCadastro': bloqueios,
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
      try {
        final documento = PdfDocument(inputBytes: bytes);
        try {
          textoExtraido = PdfTextExtractor(
            documento,
          ).extractText(layoutText: true);
        } finally {
          documento.dispose();
        }
      } catch (e, stackTrace) {
        debugPrint(
          '[PDF][ERRO] Não foi possível extrair texto de ${arquivo.name}: $e',
        );
        debugPrintStack(stackTrace: stackTrace);
      }

      final bloqueiosLocais = _extrairBloqueiosPdfLocalmente(textoExtraido);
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
      var auditoriaIndependenteExecutada = false;
      if (precisaLeituraVisual && _geminiApiKey.trim().isNotEmpty) {
        await _atualizarEtapaCarregamento(
          'O PDF "${arquivo.name}" precisa de conferência visual. Lendo datas e nomes...',
        );
        bloqueiosGemini = await _extrairBloqueiosPdfComGemini(
          nomeArquivo: arquivo.name,
          bytesPdf: bytes,
        );
        datasFuncaoSemNomeGemini.addAll(_datasComFuncaoSemNomeNaRespostaGemini);
        _mesclarMapasBloqueiosPdf(bloqueiosArquivo, bloqueiosGemini);

        // PDFs escaneados e PDFs com linhas/data sem nome recebem uma segunda
        // leitura independente. A união evita que uma leitura posterior apague
        // um nome que já foi validado na primeira.
        final precisaAuditoriaIndependente =
            pdfSemTexto ||
                datasSemNomeNaLeituraLocal.isNotEmpty ||
                bloqueiosGemini.isEmpty;
        if (precisaAuditoriaIndependente) {
          auditoriaIndependenteExecutada = true;
          await _atualizarEtapaCarregamento(
            'Fazendo uma segunda conferência do PDF "${arquivo.name}" para procurar nomes que possam ter passado despercebidos...',
          );
          bloqueiosAuditoria = await _extrairBloqueiosPdfComGemini(
            nomeArquivo: arquivo.name,
            bytesPdf: bytes,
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

      if (bloqueiosArquivo.isEmpty &&
          (pdfSemTexto || !possuiDataCompleta || contemNomeCadastrado)) {
        final motivo =
        pdfSemTexto
            ? 'O PDF parece ser digitalizado como imagem e não possui texto extraível.'
            : !possuiDataCompleta
            ? 'Não encontrei datas completas no formato DD/MM/AAAA ou AAAA-MM-DD.'
            : 'Encontrei nomes cadastrados, mas não consegui associá-los com segurança às datas.';
        throw FormatException(
          'Não foi possível conferir "${arquivo.name}". $motivo '
              'Para evitar conflito, a geração foi cancelada. Revise o PDF ou habilite uma chave Gemini válida para leitura visual.',
        );
      }

      final datasSemAssociacaoFinal =
      datasSemNomeNaLeituraLocal
          .where((data) => !(bloqueiosArquivo[data]?.isNotEmpty ?? false))
          .toSet();
      final datasParaRevisao = <String>{
        ...datasSemAssociacaoFinal,
        ...datasFuncaoSemNomeGemini,
      };
      if (datasParaRevisao.isNotEmpty) {
        debugPrint(
          '[PDF][REVISAR] ${arquivo.name}: há funções/linhas sem nome associado nas datas '
              '${datasParaRevisao.toList()}. Confira visualmente se estão realmente vazias; '
              'o aplicativo não inventou nem atribuiu um voluntário por suposição.',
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
