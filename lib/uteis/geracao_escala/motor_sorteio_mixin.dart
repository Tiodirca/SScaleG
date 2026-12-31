part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _MotorSorteioMixin on _TelaComPdf {
  /// Processa primeiro os locais de origem e depois os locais que dependem
  /// deles. Assim, a pessoa já estará alocada na atividade de origem quando
  /// o sorteio do local dependente acontecer.
  List<CheckBoxModeloLocalTrabalho> _ordenarLocaisPorDependencia(
      List<CheckBoxModeloLocalTrabalho> locais,
      ) {
    final locaisPorNome = <String, CheckBoxModeloLocalTrabalho>{
      for (final local in locais) _normalizar(local.nome): local,
    };
    final pendentes = List<CheckBoxModeloLocalTrabalho>.from(locais);
    final ordenados = <CheckBoxModeloLocalTrabalho>[];
    final concluidos = <String>{};

    while (pendentes.isNotEmpty) {
      final indicePronto = pendentes.indexWhere((local) {
        final regra = _regrasLocaisIA[local.nome];
        final origens = <String>{
          ...(regra?.locaisOrigemPermitidos ?? const <String>[]),
          if (regra?.permiteReutilizacaoSeNecessario == true)
            ...locais
                .where((item) => _ehLocalReserva(item.nome))
                .map((item) => item.nome),
        };
        return origens.every((origem) {
          final origemNormalizada = _normalizar(origem);
          // Referências inválidas são ignoradas; nomes válidos devem ser
          // processados antes do local dependente.
          if (!locaisPorNome.containsKey(origemNormalizada)) return true;
          return concluidos.contains(origemNormalizada);
        });
      });

      if (indicePronto == -1) {
        debugPrint(
          '[ESCALA] Dependência circular entre locais detectada. '
              'Os locais restantes serão processados na ordem cadastrada: '
              '${pendentes.map((e) => e.nome).toList()}',
        );
        ordenados.addAll(pendentes);
        break;
      }

      final proximo = pendentes.removeAt(indicePronto);
      ordenados.add(proximo);
      concluidos.add(_normalizar(proximo.nome));
    }

    debugPrint(
      '[ESCALA] Ordem de processamento das dependências: '
          '${ordenados.map((e) => e.nome).toList()}',
    );
    return ordenados;
  }

  /// Alterna a ordem dos locais independentes a cada data da escala.
  ///
  /// O sorteio era sempre executado na ordem cadastrada (por exemplo,
  /// entrada_01, entrada_02, pulpito_01, pulpito_02). Como a seleção é
  /// sequencial, voluntários com disponibilidade restrita acabavam consumidos
  /// sempre nas primeiras colunas. A rotação muda a prioridade de cada data,
  /// mas mantém os locais dependentes depois das respectivas origens.
  List<CheckBoxModeloLocalTrabalho> _ordenarLocaisParaData(
      List<CheckBoxModeloLocalTrabalho> locais,
      int indiceData, {
        required String diaSemanaAtual,
        required String diaAtual,
        required bool dataAdicionadaManualmente,
      }) {
    final origens = <CheckBoxModeloLocalTrabalho>[];
    final independentes = <CheckBoxModeloLocalTrabalho>[];
    final reservas = <CheckBoxModeloLocalTrabalho>[];
    final dependentes = <CheckBoxModeloLocalTrabalho>[];

    for (final local in locais) {
      final regra = _regrasLocaisIA[local.nome];
      final nomeNormalizado = _normalizar(local.nome);
      final possuiOrigemObrigatoria =
          regra?.locaisOrigemPermitidos.isNotEmpty ?? false;
      final possuiPlanoBComReserva =
          regra?.permiteReutilizacaoSeNecessario == true;
      final ehLocalDeOferta = nomeNormalizado.contains('oferta') ||
          nomeNormalizado.contains('recolher');

      // Oferta e locais com dependência/plano B ficam no final. Isso evita
      // que a rotação retire candidatos dos locais principais antes da hora.
      if (possuiOrigemObrigatoria ||
          possuiPlanoBComReserva ||
          ehLocalDeOferta) {
        dependentes.add(local);
      } else if (_ehLocalReserva(local.nome)) {
        reservas.add(local);
      } else {
        final ehOrigemDeOutroLocal = _regrasLocaisIA.values.any((regra) {
          return regra.locaisOrigemPermitidos.any(
                (origem) => _normalizar(origem) == _normalizar(local.nome),
          );
        });
        if (ehOrigemDeOutroLocal) {
          origens.add(local);
        } else {
          independentes.add(local);
        }
      }
    }

    // Entre locais que dependem de uma origem já processada, atende primeiro
    // aquele que possui menos candidatos potenciais. Isso preserva quem é a
    // única opção para uma função restritiva (ex.: gravação da entrevista),
    // em vez de consumi-lo antes em uma função com mais alternativas.
    dependentes.sort((a, b) {
      final regraA = _regrasLocaisIA[a.nome];
      final regraB = _regrasLocaisIA[b.nome];
      final aExigeOrigem = regraA?.locaisOrigemPermitidos.isNotEmpty ?? false;
      final bExigeOrigem = regraB?.locaisOrigemPermitidos.isNotEmpty ?? false;
      if (aExigeOrigem != bExigeOrigem) return aExigeOrigem ? -1 : 1;
      if (!aExigeOrigem) return 0;

      // A gravação da entrevista precisa acontecer antes da condução, pois
      // as duas funções são simultâneas e não podem usar a mesma pessoa.
      bool ehGravacaoDeEntrevista(String nome) {
        final normalizado = _normalizar(nome);
        return normalizado.contains('entrevista') &&
            (normalizado.contains('gravacao') ||
                normalizado.contains('gravar'));
      }
      final aGravacao = ehGravacaoDeEntrevista(a.nome);
      final bGravacao = ehGravacaoDeEntrevista(b.nome);
      if (aGravacao != bGravacao) return aGravacao ? -1 : 1;

      final quantidadeA = _contarCandidatosPotenciaisParaLocal(
        local: a,
        diaSemanaAtual: diaSemanaAtual,
        diaAtual: diaAtual,
        dataAdicionadaManualmente: dataAdicionadaManualmente,
      );
      final quantidadeB = _contarCandidatosPotenciaisParaLocal(
        local: b,
        diaSemanaAtual: diaSemanaAtual,
        diaAtual: diaAtual,
        dataAdicionadaManualmente: dataAdicionadaManualmente,
      );
      return quantidadeA.compareTo(quantidadeB);
    });

    if (independentes.length > 1) {
      // Os locais principais alternam a ordem. Reserva continua depois deles
      // e antes dos locais que podem reutilizar alguém da reserva.
      final deslocamento = indiceData % independentes.length;
      final rotacionados = <CheckBoxModeloLocalTrabalho>[
        ...independentes.skip(deslocamento),
        ...independentes.take(deslocamento),
      ];

      final ordemPreferencial = <CheckBoxModeloLocalTrabalho>[
        ...origens,
        ...rotacionados,
        ...reservas,
        ...dependentes,
      ];
      final ordemFinal = _ordenarLocaisPorDependencia(ordemPreferencial);

      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][ROTAÇÃO DE LOCAIS] '
            'Data ${indiceData + 1}: locais independentes priorizados em '
            '${rotacionados.map((local) => local.nome).toList()}. '
            'Locais dependentes permanecem após suas origens.',
      );
      return ordemFinal;
    }

    return _ordenarLocaisPorDependencia([
      ...origens,
      ...independentes,
      ...reservas,
      ...dependentes,
    ]);
  }

  int _contarCandidatosPotenciaisParaLocal({
    required CheckBoxModeloLocalTrabalho local,
    required String diaSemanaAtual,
    required String diaAtual,
    required bool dataAdicionadaManualmente,
  }) {
    final regra = _regrasLocaisIA[local.nome];
    final origens = regra?.locaisOrigemPermitidos ?? const <String>[];
    final ehPrimeiroHorario = _localEhPrimeiroHorario(local.nome);
    final ehSegundoHorario = _localEhSegundoHorario(local.nome);
    final aberto = dataAdicionadaManualmente
        ? _localPermiteDataManual(
      local: local,
      diaIdentificado: _identificarDiaChave(diaSemanaAtual),
      ehPrimeiroHorario: ehPrimeiroHorario,
      ehSegundoHorario: ehSegundoHorario,
    )
        : _localPermiteDiaETurno(
      local: local,
      diaIdentificado: _identificarDiaChave(diaSemanaAtual),
      ehPrimeiroHorario: ehPrimeiroHorario,
      ehSegundoHorario: ehSegundoHorario,
    );
    if (!aberto) return 0;

    final locaisOrigemSelecionados = locaisSorteioVoluntarios.where((origem) {
      return origens.any(
            (nome) => _normalizar(nome) == _normalizar(origem.nome),
      );
    }).toList();

    return nomeVoluntarios.where((voluntario) {
      if (_voluntarioJaEstaEmEscalaPdf(voluntario.texto, diaAtual)) {
        return false;
      }
      if (_voluntarioTemRestricaoExplicitaParaLocal(
        voluntario,
        local.nome,
      )) {
        return false;
      }
      if (!_voluntarioPodeTrabalharNoDia(
        voluntario,
        diaSemanaAtual,
        local,
      )) {
        return false;
      }

      // Para dependências, conta apenas quem também poderia estar em uma
      // das origens selecionadas. Para locais sem origem, basta a elegibilidade
      // individual no destino.
      if (origens.isEmpty) return true;
      return locaisOrigemSelecionados.any((origem) {
        final origemAberta = dataAdicionadaManualmente
            ? _localPermiteDataManual(
          local: origem,
          diaIdentificado: _identificarDiaChave(diaSemanaAtual),
          ehPrimeiroHorario: _localEhPrimeiroHorario(origem.nome),
          ehSegundoHorario: _localEhSegundoHorario(origem.nome),
        )
            : _localPermiteDiaETurno(
          local: origem,
          diaIdentificado: _identificarDiaChave(diaSemanaAtual),
          ehPrimeiroHorario: _localEhPrimeiroHorario(origem.nome),
          ehSegundoHorario: _localEhSegundoHorario(origem.nome),
        );
        return origemAberta &&
            _voluntarioPodeTrabalharNoDia(
              voluntario,
              diaSemanaAtual,
              origem,
            );
      });
    }).length;
  }

  Future<void> fazerSorteio() async {
    await _atualizarEtapaCarregamento(
      'Conferindo voluntários, locais e datas...',
    );
    escalaSorteada.clear();
    _regrasObservacoesIA = {};
    _regrasLocaisIA = {};
    _consultasGeminiConcluidas = 0;
    _consultasGeminiComFallback = 0;
    avisoGeminiCarregamento = '';

    if (nomeVoluntarios.isEmpty ||
        intervaloTrabalho.isEmpty ||
        locaisSorteioVoluntarios.isEmpty) {
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro(
        "Verifique se há voluntários, locais e datas cadastrados.",
      );
      return;
    }

    // Padroniza somente espaços externos/repetidos antes de criar mapas e
    // consultar PDF/Gemini. Os underscores e o ID do cadastro são preservados.
    // Sem isso, "Nome" e " Nome" viram chaves diferentes de carga/regras.
    for (final voluntario in nomeVoluntarios) {
      final nomeOriginal = voluntario.texto;
      final nomeCanonico = nomeOriginal
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (nomeCanonico != nomeOriginal) {
        debugPrint(
          '[ESCALA][NOME][NORMALIZADO] "${nomeOriginal}" -> "${nomeCanonico}".',
        );
        voluntario.texto = nomeCanonico;
      }
    }

    // Lê todas as escalas anexadas antes de interpretar observações e sortear.
    // Se algum PDF não puder ser conferido com segurança, a geração é cancelada.
    await _analisarEscalasPdfAnexadas();

    if (_geminiApiKey.trim().isEmpty) {
      _adicionarAvisoGemini(
        'O Gemini não será utilizado nesta geração porque a chave GEMINI_API_KEY '
            'não está configurada. O aplicativo fará a interpretação local das '
            'observações quando possível.',
      );
      await _atualizarEtapaCarregamento(
        'Chave do Gemini não configurada. As observações serão analisadas localmente...',
      );
    }

    _regrasObservacoesIA = await _interpretarObservacoesComGemini(
      nomeVoluntarios,
      locaisSorteioVoluntarios,
    );

    _regrasLocaisIA = await _interpretarLocaisComGemini(
      locaisSorteioVoluntarios,
    );

    _atualizarResumoUsoGemini();

    await _atualizarEtapaCarregamento(
      'Consolidando regras e organizando dependências entre locais...',
    );

    _debugGemini('RESUMO FINAL DAS REGRAS APLICADAS NO SORTEIO', {
      'quantidadeVoluntariosComRegrasIA': _regrasObservacoesIA.length,
      'arquivosEscalasPdfConferidos':
      _arquivosEscalasPdf.map((arquivo) => arquivo.name).toList(),
      'bloqueiosPdfPorData': _voluntariosJaEscaladosEmPdfPorData,
      'regrasDosVoluntarios': {
        for (final item in _regrasObservacoesIA.entries)
          item.key: {
            'locaisExclusivos': item.value.locaisExclusivos,
            'locaisProibidos': item.value.locaisProibidos,
            'diasProibidos': item.value.diasProibidos,
            'turnosProibidos': item.value.turnosProibidos,
            'maximoEscalasPorMes': item.value.maximoEscalasPorMes,
          },
      },
      'quantidadeLocaisComRegrasIA': _regrasLocaisIA.length,
      'regrasDosLocais': {
        for (final item in _regrasLocaisIA.entries)
          item.key: {
            'vagas': item.value.vagas,
            'diasPermitidos': item.value.diasPermitidos,
            'diasProibidos': item.value.diasProibidos,
            'turnosProibidos': item.value.turnosProibidos,
            'termosExigidosPerfil': item.value.termosExigidosPerfil,
            'termosProibidosPerfil': item.value.termosProibidosPerfil,
            'locaisOrigemPermitidos': item.value.locaisOrigemPermitidos,
            'locaisOrigemProibidos': item.value.locaisOrigemProibidos,
            'locaisCondicaoVagas': item.value.locaisCondicaoVagas,
            'vagasQuandoCondicaoAtendida':
            item.value.vagasQuandoCondicaoAtendida,
            'vagasQuandoCondicaoNaoAtendida':
            item.value.vagasQuandoCondicaoNaoAtendida,
            'permiteReutilizacaoSeNecessario':
            item.value.permiteReutilizacaoSeNecessario,
          },
      },
    });

    final voluntariosEmbaralhados = List<CheckBoxModeloVoluntario>.from(
      nomeVoluntarios,
    )..shuffle(random);

    final identidadesRepetidas = <String, List<String>>{};
    for (final voluntario in voluntariosEmbaralhados) {
      final identidade = _normalizarTextoComparacaoPdf(voluntario.texto);
      identidadesRepetidas
          .putIfAbsent(identidade, () => <String>[])
          .add(voluntario.texto);
    }
    for (final entrada in identidadesRepetidas.entries.where(
          (item) => item.value.length > 1,
    )) {
      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][POSSÍVEL CADASTRO DUPLICADO] '
            'A identidade normalizada "${entrada.key}" aparece em mais de um '
            'registro: ${entrada.value}. Confira os cadastros, pois registros '
            'duplicados podem fragmentar a contagem de carga.',
      );
    }

    Map<String, int> contagemGeralEscalas = {
      for (var v in voluntariosEmbaralhados) v.texto: 0,
    };

    Map<String, Map<String, int>> contagemPorLocal = {
      for (var v in voluntariosEmbaralhados) v.texto: {},
    };

    // Distribuição por datas (não por quantidade de funções): duas funções
    // da mesma pessoa no mesmo dia contam como uma única data trabalhada.
    // Isso permite equilibrar o total de dias e evitar escalas em datas
    // consecutivas quando houver outro candidato elegível.
    final Map<String, int> contagemDiasEscalados = {
      for (final v in voluntariosEmbaralhados) v.texto: 0,
    };
    final Map<String, int> ultimaDataEscaladaPorVoluntario = {};

    // Datas únicas por voluntário e mês. Uma reutilização autorizada em outro
    // local na mesma data continua contando como uma única escala mensal.
    final Map<String, Map<String, Set<String>>>
    datasEscaladasPorVoluntarioPorMes = {};

    // O PDF anterior é um bloqueio no mesmo dia e também entra como carga
    // histórica para que alguém que já trabalhou em Sonoplastia não seja
    // tratado como "zerado" na distribuição da Mídia. Cada data conta uma vez.
    final Map<String, Set<String>> datasPdfPorVoluntario = {
      for (final vol in voluntariosEmbaralhados) vol.texto: <String>{},
    };
    for (final entrada in _voluntariosJaEscaladosEmPdfPorData.entries) {
      for (final vol in voluntariosEmbaralhados) {
        if (entrada.value.contains(_normalizarTextoComparacaoPdf(vol.texto))) {
          datasPdfPorVoluntario[vol.texto]!.add(entrada.key);
        }
      }
    }
    for (final vol in voluntariosEmbaralhados) {
      final diasPdf = datasPdfPorVoluntario[vol.texto] ?? const <String>{};
      contagemDiasEscalados[vol.texto] = diasPdf.length;
      contagemGeralEscalas[vol.texto] = diasPdf.length;
      for (final dataPdf in diasPdf) {
        if (dataPdf.length >= 7) {
          final mesPdf = dataPdf.substring(0, 7);
          datasEscaladasPorVoluntarioPorMes
              .putIfAbsent(vol.texto, () => <String, Set<String>>{})
              .putIfAbsent(mesPdf, () => <String>{})
              .add(dataPdf);
        }
      }
    }

    // Índice cronológico das datas selecionadas, usado para aplicar também
    // o descanso entre uma escala do PDF e a escala que está sendo gerada.
    final Map<String, int> indicePorData = {};
    for (int i = 0; i < intervaloTrabalho.length; i++) {
      final chaves = _extrairChavesCalendario(intervaloTrabalho[i]);
      final dia = chaves?['dia'];
      if (dia != null && dia.isNotEmpty) indicePorData[dia] = i;
    }

    // Histórico de combinações por local: evita repetir a mesma dupla em
    // datas próximas quando houver outras duplas elegíveis.
    final Map<String, Map<String, int>> contagemDuplasPorLocal = {};
    final Map<String, Map<String, int>> ultimaDataDuplaPorLocal = {};

    if (_voluntariosJaEscaladosEmPdfPorData.isNotEmpty) {
      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][HISTÓRICO PDF] Carga anterior considerada: '
            '${datasPdfPorVoluntario.entries.where((e) => e.value.isNotEmpty).map((e) => '${e.key}=${e.value.length} data(s)').join('; ')}. '
            'Os bloqueios na mesma data continuam obrigatórios.',
      );
    }

    // MEMÓRIA TEMPORÁRIA DA DISTRIBUIÇÃO: contagemPorLocal, contagemDiasEscalados
    // e ultimaDataEscaladaPorVoluntario equilibram as escolhas durante todo
    // o período. A preferência nunca bloqueia candidato elegível nem deixa
    // uma vaga vazia. Os dados são descartados ao iniciar outra geração.

    await _atualizarEtapaCarregamento(
      'Preparando a distribuição alternada dos locais...',
    );

    await _atualizarEtapaCarregamento(
      'Realizando o sorteio dos voluntários...',
    );
    for (
    int indiceData = 0;
    indiceData < intervaloTrabalho.length;
    indiceData++
    ) {
      final datas = intervaloTrabalho[indiceData];
      final chavesCalendario = _extrairChavesCalendario(datas);
      final mesAtual = chavesCalendario?['mes'] ?? '';
      final diaAtual = chavesCalendario?['dia'] ?? '';
      final String diaSemanaAtual = _extrairDiaSemanaConstante(datas);
      final bool dataAdicionadaManualmente =
      _dataFoiAdicionadaManualmente(diaSemanaAtual);

      // A ordem é recalculada por data. Locais dependentes com menos opções
      // potenciais são processados antes dos que possuem várias alternativas.
      final locaisEmOrdem = _ordenarLocaisParaData(
        locaisSorteioVoluntarios,
        indiceData,
        diaSemanaAtual: diaSemanaAtual,
        diaAtual: diaAtual,
        dataAdicionadaManualmente: dataAdicionadaManualmente,
      );

      // Marca como descanso recente as pessoas que aparecem no PDF em uma
      // data anterior desta mesma sequência. A data atual continua bloqueada
      // pelo filtro específico de PDF, sem afetar voluntários de outros dias.
      for (final vol in voluntariosEmbaralhados) {
        final indicesPdfAnteriores = (datasPdfPorVoluntario[vol.texto] ?? {})
            .map((dataPdf) => indicePorData[dataPdf])
            .whereType<int>()
            .where((indicePdf) => indicePdf < indiceData)
            .toList();
        if (indicesPdfAnteriores.isNotEmpty) {
          final ultimoPdf = indicesPdfAnteriores.reduce(
                (a, b) => a > b ? a : b,
          );
          final ultimaEscalaConhecida = ultimaDataEscaladaPorVoluntario[vol.texto];
          if (ultimaEscalaConhecida == null || ultimoPdf > ultimaEscalaConhecida) {
            ultimaDataEscaladaPorVoluntario[vol.texto] = ultimoPdf;
          }
        }
      }
      if (chavesCalendario == null &&
          _regrasObservacoesIA.values.any(
                (regra) => regra.maximoEscalasPorMes != null,
          )) {
        debugPrint(
          '[ESCALA][FREQUÊNCIA][AVISO] Não foi possível extrair a data "$datas". '
              'O limite mensal não poderá ser aplicado a esta linha.',
        );
      }
      await _atualizarEtapaCarregamento(
        'Realizando sorteio: dia ${indiceData + 1} de '
            '${intervaloTrabalho.length} — $datas...',
      );
      Map<String, dynamic> linha = {};
      String horarioInicioTrabalho = "";

      if (dataAdicionadaManualmente) {
        debugPrint(
          '[ESCALA][DATA MANUAL] $datas: a data foi adicionada manualmente. '
              'Os locais que normalmente funcionam em dias específicos serão '
              'abertos, mantendo dias expressamente proibidos e restrições de turno.',
        );
      }

      if (diaSemanaAtual == Constantes.diaDomingo.toLowerCase() ||
          diaSemanaAtual == Constantes.diaSabado.toLowerCase()) {
        horarioInicioTrabalho = horarioFinalSemana;
      } else {
        horarioInicioTrabalho = horarioSemana;
      }

      linha[Constantes.horarioTrabalho] = horarioInicioTrabalho;
      linha[Constantes.dataCulto] = datas;

      // Mapeia em quais locais cada voluntário já foi escalado neste dia.
      // Locais comuns não repetem a pessoa; locais com dependência explícita
      // podem reutilizar alguém escalado em uma das origens permitidas.
      final Map<String, Set<String>> locaisEscaladosPorVoluntario = {};
      final Map<String, dynamic> resultadosPorLocal = {};
      for (int indiceLocal = 0; indiceLocal < locaisEmOrdem.length; indiceLocal++) {
        final local = locaisEmOrdem[indiceLocal];
        final locaisFuturos = locaisEmOrdem.skip(indiceLocal + 1).toList();
        final nomeLocal = local.nome;
        final vagasLocal = _extrairVagasLocal(local);
        final diaIdentificado = _identificarDiaChave(diaSemanaAtual);
        final regraDependencia = _regrasLocaisIA[nomeLocal];
        final locaisOrigemPermitidos =
            regraDependencia?.locaisOrigemPermitidos ?? const <String>[];
        final ehLocalDependente = locaisOrigemPermitidos.isNotEmpty;
        final ehLocalFazerEntrevista =
            _tipoFuncaoEntrevista(nomeLocal) == 'fazer_entrevista';

        // O sufixo numérico é lido EXCLUSIVAMENTE do nome do local:
        // *_01 = primeiro horário; *_02 = segundo horário.
        final ehPrimeiroHorario = _localEhPrimeiroHorario(local.nome);
        final ehSegundoHorario = _localEhSegundoHorario(local.nome);
        final permiteReutilizacaoSeNecessario =
            regraDependencia?.permiteReutilizacaoSeNecessario == true;

        final localAberto = dataAdicionadaManualmente
            ? _localPermiteDataManual(
          local: local,
          diaIdentificado: diaIdentificado,
          ehPrimeiroHorario: ehPrimeiroHorario,
          ehSegundoHorario: ehSegundoHorario,
        )
            : _localPermiteDiaETurno(
          local: local,
          diaIdentificado: diaIdentificado,
          ehPrimeiroHorario: ehPrimeiroHorario,
          ehSegundoHorario: ehSegundoHorario,
        );

        if (!localAberto) {
          final regraDias = _regrasLocaisIA[nomeLocal];
          debugPrint(
            '[ESCALA][LOCAL][DIA] "$nomeLocal" indisponível em '
                '"$diaAtual" ($diaIdentificado). '
                'Dias permitidos=${regraDias?.diasPermitidos ?? const <String>[]}; '
                'dias proibidos=${regraDias?.diasProibidos ?? const <String>[]}.',
          );
          resultadosPorLocal[nomeLocal] = 'Sem voluntário';
          continue;
        }

        if (ehLocalFazerEntrevista && locaisOrigemPermitidos.isNotEmpty) {
          debugPrint(
            '[ESCALA][ENTREVISTA] "$nomeLocal": prioridade para quem já está '
                'na gravação do culto; ADTL Kids e RESERVA são alternativas. '
                'Se houver conflito com restrição individual de local, a busca '
                'poderá incluir outro voluntário elegível fora dessas origens. '
                'Quem grava a entrevista continua inelegível para conduzi-la.',
          );
        } else if (ehLocalFazerEntrevista) {
          debugPrint(
            '[ESCALA][ENTREVISTA] "$nomeLocal": nenhuma origem obrigatória foi '
                'identificada. Será usada a prioridade geral da entrevista, sempre '
                'respeitando as restrições individuais e o conflito com a gravação.',
          );
        } else if (ehLocalDependente) {
          debugPrint(
            '[ESCALA] Local "$nomeLocal" exige voluntário já escalado em uma origem: $locaisOrigemPermitidos. '
                'Origens proibidas: ${regraDependencia?.locaisOrigemProibidos ?? const <String>[]}',
          );
        }
        if (permiteReutilizacaoSeNecessario && !ehLocalFazerEntrevista) {
          debugPrint(
            '[ESCALA][RESERVA] "$nomeLocal" permite plano B: primeiro tenta voluntários livres; se faltarem, prioriza alguém de RESERVA e depois alguém de outro local.',
          );
        }

        final selecionadosNesteLocal = <String>[];
        for (int vaga = 0; vaga < vagasLocal; vaga++) {
          final escolhido = _escolherVoluntarioEquilibrado(
            listaVoluntarios: voluntariosEmbaralhados,
            diaSemanaAtual: diaSemanaAtual,
            local: local,
            locaisEscaladosPorVoluntario: locaisEscaladosPorVoluntario,
            contagemGeralEscalas: contagemGeralEscalas,
            contagemPorLocal: contagemPorLocal,
            contagemDiasEscalados: contagemDiasEscalados,
            ultimaDataEscaladaPorVoluntario: ultimaDataEscaladaPorVoluntario,
            indiceDataAtual: indiceData,
            mesAtual: mesAtual,
            diaAtual: diaAtual,
            datasEscaladasPorVoluntarioPorMes:
            datasEscaladasPorVoluntarioPorMes,
            nomesJaSelecionadosNesteLocal: selecionadosNesteLocal,
            contagemDuplasPorLocal: contagemDuplasPorLocal,
            ultimaDataDuplaPorLocal: ultimaDataDuplaPorLocal,
            locaisFuturos: locaisFuturos,
            vagasRestantesNesteLocal: vagasLocal - vaga,
            dataAdicionadaManualmente: dataAdicionadaManualmente,
            permiteReutilizacaoSeNecessario: permiteReutilizacaoSeNecessario,
          );

          if (escolhido == 'Sem voluntário') {
            // Uma única marcação representa todas as vagas que faltaram.
            // Isso evita "Sem voluntário e Sem voluntário" na tela.
            selecionadosNesteLocal.add('Sem voluntário');
            if (ehLocalFazerEntrevista && vaga == 0) {
              debugPrint(
                '[ESCALA][ENTREVISTA][SEM CANDIDATO] Nenhum voluntário livre, '
                    'já escalado fora da reserva ou da reserva passou por todas as '
                    'validações para "$nomeLocal". Foram preservadas as regras de '
                    'disponibilidade, máximo de duas funções por dia, conflito com '
                    'a gravação da entrevista, bloqueios de PDF e limite mensal.',
              );
            } else if (ehLocalDependente && vaga == 0) {
              debugPrint(
                '[ESCALA] Nenhum voluntário elegível para "$nomeLocal". '
                    'É necessário que alguém já esteja escalado em pelo menos um destes locais: $locaisOrigemPermitidos, e também cumpra as demais restrições.',
              );
            }
            break;
          }

          final locaisJaEscaladoAntes = List<String>.from(
            locaisEscaladosPorVoluntario[escolhido] ?? const <String>{},
          );
          selecionadosNesteLocal.add(escolhido);
          locaisEscaladosPorVoluntario
              .putIfAbsent(escolhido, () => <String>{})
              .add(nomeLocal);
          contagemGeralEscalas[escolhido] =
              (contagemGeralEscalas[escolhido] ?? 0) + 1;

          // Não penaliza uma segunda função autorizada no mesmo dia como se
          // fosse uma nova data trabalhada.
          if (ultimaDataEscaladaPorVoluntario[escolhido] != indiceData) {
            contagemDiasEscalados[escolhido] =
                (contagemDiasEscalados[escolhido] ?? 0) + 1;
            ultimaDataEscaladaPorVoluntario[escolhido] = indiceData;
          }

          contagemPorLocal[escolhido]![nomeLocal] =
              (contagemPorLocal[escolhido]![nomeLocal] ?? 0) + 1;
          if (mesAtual.isNotEmpty && diaAtual.isNotEmpty) {
            datasEscaladasPorVoluntarioPorMes
                .putIfAbsent(escolhido, () => <String, Set<String>>{})
                .putIfAbsent(mesAtual, () => <String>{})
                .add(diaAtual);
          }

          if (ehLocalFazerEntrevista) {
            if (locaisJaEscaladoAntes.isEmpty) {
              debugPrint(
                '[ESCALA][ENTREVISTA][VOLUNTÁRIO LIVRE] "$escolhido" foi escolhido '
                    'para "$nomeLocal". Não estava na reserva nem em outra função.',
              );
            } else if (locaisJaEscaladoAntes.any(_ehLocalReserva)) {
              debugPrint(
                '[ESCALA][ENTREVISTA][RESERVA] "$escolhido" foi escolhido para '
                    '"$nomeLocal" como última prioridade. Já estava em: '
                    '$locaisJaEscaladoAntes. O total permanece limitado a duas funções no dia.',
              );
            } else {
              debugPrint(
                '[ESCALA][ENTREVISTA][OUTRO LOCAL] "$escolhido" foi escolhido '
                    'para "$nomeLocal" entre voluntários já escalados fora da reserva. '
                    'Já estava em: $locaisJaEscaladoAntes. O total permanece limitado a duas funções no dia.',
              );
            }
          } else if (ehLocalDependente) {
            final origensQueJustificaram =
            locaisOrigemPermitidos
                .where(
                  (origem) => locaisJaEscaladoAntes.any(
                    (jaEscalado) =>
                _normalizar(jaEscalado) == _normalizar(origem),
              ),
            )
                .toList();
            debugPrint(
              '[ESCALA] REUTILIZAÇÃO AUTORIZADA: "$escolhido" foi selecionado para "$nomeLocal". '
                  'Já estava escalado em: $origensQueJustificaram. Esta é a função adicional do dia; '
                  'não poderá receber uma segunda função adicional.',
            );
          } else if (permiteReutilizacaoSeNecessario &&
              locaisJaEscaladoAntes.isNotEmpty) {
            debugPrint(
              '[ESCALA][RESERVA][PLANO B] "$escolhido" foi reutilizado em "$nomeLocal". '
                  'Já estava em: $locaisJaEscaladoAntes.',
            );
          }
        }

        final pessoasSelecionadasNesteLocal = selecionadosNesteLocal
            .where((nome) => nome.isNotEmpty && nome != 'Sem voluntário')
            .toList();
        if (pessoasSelecionadasNesteLocal.length >= 2) {
          final chaveLocal = _normalizar(nomeLocal);
          final contagensDoLocal = contagemDuplasPorLocal.putIfAbsent(
            chaveLocal,
                () => <String, int>{},
          );
          final ultimasDoLocal = ultimaDataDuplaPorLocal.putIfAbsent(
            chaveLocal,
                () => <String, int>{},
          );
          for (int i = 0; i < pessoasSelecionadasNesteLocal.length; i++) {
            for (int j = i + 1; j < pessoasSelecionadasNesteLocal.length; j++) {
              final chaveDupla = _chaveDuplaVoluntarios(
                pessoasSelecionadasNesteLocal[i],
                pessoasSelecionadasNesteLocal[j],
              );
              final repeticoesAnteriores = contagensDoLocal[chaveDupla] ?? 0;
              contagensDoLocal[chaveDupla] = repeticoesAnteriores + 1;
              ultimasDoLocal[chaveDupla] = indiceData;
              if (repeticoesAnteriores > 0) {
                debugPrint(
                  '[ESCALA][DISTRIBUIÇÃO][DUPLA REPETIDA] "$nomeLocal": '
                      '${pessoasSelecionadasNesteLocal[i]} + '
                      '${pessoasSelecionadasNesteLocal[j]} já trabalharam juntas '
                      '$repeticoesAnteriores vez(es) neste local. A combinação foi '
                      'mantida porque as demais opções foram menos equilibradas ou inelegíveis.',
                );
              }
            }
          }
          debugPrint(
            '[ESCALA][DISTRIBUIÇÃO][DUPLA] "$nomeLocal": '
                '${pessoasSelecionadasNesteLocal.join(' + ')}; '
                'combinação registrada para evitar repetição próxima.',
          );
        }

        resultadosPorLocal[nomeLocal] =
        selecionadosNesteLocal.isEmpty
            ? 'Sem voluntário'
            : selecionadosNesteLocal.join(' e ');
      }

      // Mantém a ordem original dos locais na estrutura salva/exibida,
      // mesmo que o sorteio tenha processado dependências primeiro.
      for (final local in locaisSorteioVoluntarios) {
        linha[local.nome] = resultadosPorLocal[local.nome] ?? 'Sem voluntário';
      }

      escalaSorteada.add(linha);
    }

    final resumoCarga = voluntariosEmbaralhados
        .map((vol) {
      final datasPdf = datasPdfPorVoluntario[vol.texto]?.length ?? 0;
      final total = contagemGeralEscalas[vol.texto] ?? 0;
      final diasTotais = contagemDiasEscalados[vol.texto] ?? 0;
      return (
      nome: vol.texto,
      pdf: datasPdf,
      geradas: total - datasPdf,
      datas: diasTotais,
      total: total,
      );
    })
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    debugPrint(
      '[ESCALA][DISTRIBUIÇÃO][RESUMO FINAL] Carga comparativa estimada: '
          'cada data anterior identificada no PDF vale 1 ponto e cada função '
          'da nova escala vale 1 ponto. O PDF não permite associar com segurança '
          'toda pessoa a cada função; por isso, o histórico é contado por data. '
          '${resumoCarga.map((item) => '${item.nome}: PDF_dias=${item.pdf}, funcoes_geradas=${item.geradas}, dias_trabalhados=${item.datas}, carga_estimada=${item.total}').join('; ')}. '
          'Diferença da carga estimada entre maior e menor=${resumoCarga.isEmpty ? 0 : resumoCarga.first.total - resumoCarga.last.total}.',
    );

    await _atualizarEtapaCarregamento(
      'Sorteio concluído. Salvando a escala...',
    );
    await chamarCadastroItens();
  }

  /// Uma data é manual quando seu dia da semana não estava marcado na tela
  /// anterior. A tela de intervalo envia a lista final com datas regulares e
  /// manuais no mesmo formato; a lista de dias selecionados permite distingui-las.
  bool _dataFoiAdicionadaManualmente(String diaSemanaAtual) {
    final diaAtual = _identificarDiaChave(diaSemanaAtual);
    if (diaAtual.isEmpty) return false;

    final diasSelecionados = PassarPegarDados.recuperarDiasSemana()
        .map((dia) => _identificarDiaChave(dia))
        .where((dia) => dia.isNotEmpty)
        .toSet();
    return !diasSelecionados.contains(diaAtual);
  }

  /// Em uma data incluída manualmente, a intenção do usuário é abrir o local
  /// mesmo que ele normalmente funcione apenas em certos dias da semana.
  /// Restrições negativas explícitas (dia proibido e turno proibido) continuam
  /// valendo; somente a lista positiva de dias permitidos é flexibilizada.
  bool _localPermiteDataManual({
    required CheckBoxModeloLocalTrabalho local,
    required String diaIdentificado,
    required bool ehPrimeiroHorario,
    required bool ehSegundoHorario,
  }) {
    final regra = _regrasLocaisIA[local.nome];
    if (regra == null) return true;

    final diaExpressamenteProibido = diaIdentificado.isNotEmpty &&
        regra.diasProibidos.any(
              (dia) => _normalizar(dia).contains(diaIdentificado),
        );
    if (diaExpressamenteProibido) {
      debugPrint(
        '[ESCALA][DATA MANUAL][DIA PROIBIDO] "${local.nome}" continua '
            'bloqueado em "$diaIdentificado" por proibição expressa.',
      );
      return false;
    }

    final turnoProibido = regra.turnosProibidos.any((turno) {
      final turnoNormalizado = _normalizar(turno);
      return (turnoNormalizado.contains('primeiro') && ehPrimeiroHorario) ||
          (turnoNormalizado.contains('segundo') && ehSegundoHorario);
    });
    if (turnoProibido) {
      debugPrint(
        '[ESCALA][DATA MANUAL][TURNO PROIBIDO] "${local.nome}" continua '
            'bloqueado no turno configurado.',
      );
      return false;
    }
    return true;
  }

  String _chaveDuplaVoluntarios(String primeiro, String segundo) {
    final nomes = <String>[_normalizar(primeiro), _normalizar(segundo)]..sort();
    return nomes.join('::');
  }

  int _frequenciaDuplaComSelecionados({
    required String candidato,
    required List<String> jaSelecionados,
    required String nomeLocal,
    required Map<String, Map<String, int>> contagemDuplasPorLocal,
  }) {
    final contagens = contagemDuplasPorLocal[_normalizar(nomeLocal)] ??
        const <String, int>{};
    var total = 0;
    for (final outro in jaSelecionados) {
      if (outro.isEmpty || outro == 'Sem voluntário') continue;
      if (_normalizar(outro) == _normalizar(candidato)) continue;
      total += contagens[_chaveDuplaVoluntarios(candidato, outro)] ?? 0;
    }
    return total;
  }

  int _ultimaDataDuplaComSelecionados({
    required String candidato,
    required List<String> jaSelecionados,
    required String nomeLocal,
    required Map<String, Map<String, int>> ultimaDataDuplaPorLocal,
  }) {
    final ultimas = ultimaDataDuplaPorLocal[_normalizar(nomeLocal)] ??
        const <String, int>{};
    var ultimaData = -1;
    for (final outro in jaSelecionados) {
      if (outro.isEmpty || outro == 'Sem voluntário') continue;
      if (_normalizar(outro) == _normalizar(candidato)) continue;
      final encontrada =
          ultimas[_chaveDuplaVoluntarios(candidato, outro)] ?? -1;
      if (encontrada > ultimaData) ultimaData = encontrada;
    }
    return ultimaData;
  }

  /// Compara candidatos priorizando uma carga comparativa estimada.
  ///
  /// Cada data identificada no PDF anterior vale uma ocorrência (o leitor não
  /// associa com segurança cada pessoa a uma função em todos os layouts); cada
  /// função gerada vale uma ocorrência. A soma é usada para equilibrar a carga
  /// entre escalas anteriores e a nova. Datas distintas, uso no local, duplas
  /// e descanso são critérios de desempate, nessa ordem.
  int _compararPrioridadeDistribuicao({
    required CheckBoxModeloVoluntario a,
    required CheckBoxModeloVoluntario b,
    required String nomeLocal,
    required int indiceDataAtual,
    required Map<String, int> ultimaDataEscaladaPorVoluntario,
    required Map<String, int> contagemDiasEscalados,
    required Map<String, int> contagemGeralEscalas,
    required Map<String, Map<String, int>> contagemPorLocal,
    required List<String> nomesJaSelecionadosNesteLocal,
    required Map<String, Map<String, int>> contagemDuplasPorLocal,
    required Map<String, Map<String, int>> ultimaDataDuplaPorLocal,
  }) {
    final funcoesA = contagemGeralEscalas[a.texto] ?? 0;
    final funcoesB = contagemGeralEscalas[b.texto] ?? 0;
    if (funcoesA != funcoesB) return funcoesA.compareTo(funcoesB);

    final diasA = contagemDiasEscalados[a.texto] ?? 0;
    final diasB = contagemDiasEscalados[b.texto] ?? 0;
    if (diasA != diasB) return diasA.compareTo(diasB);

    final usosLocalA = contagemPorLocal[a.texto]?[nomeLocal] ?? 0;
    final usosLocalB = contagemPorLocal[b.texto]?[nomeLocal] ?? 0;
    if (usosLocalA != usosLocalB) return usosLocalA.compareTo(usosLocalB);

    final repeticoesDuplaA = _frequenciaDuplaComSelecionados(
      candidato: a.texto,
      jaSelecionados: nomesJaSelecionadosNesteLocal,
      nomeLocal: nomeLocal,
      contagemDuplasPorLocal: contagemDuplasPorLocal,
    );
    final repeticoesDuplaB = _frequenciaDuplaComSelecionados(
      candidato: b.texto,
      jaSelecionados: nomesJaSelecionadosNesteLocal,
      nomeLocal: nomeLocal,
      contagemDuplasPorLocal: contagemDuplasPorLocal,
    );
    if (repeticoesDuplaA != repeticoesDuplaB) {
      return repeticoesDuplaA.compareTo(repeticoesDuplaB);
    }

    final ultimaDuplaA = _ultimaDataDuplaComSelecionados(
      candidato: a.texto,
      jaSelecionados: nomesJaSelecionadosNesteLocal,
      nomeLocal: nomeLocal,
      ultimaDataDuplaPorLocal: ultimaDataDuplaPorLocal,
    );
    final ultimaDuplaB = _ultimaDataDuplaComSelecionados(
      candidato: b.texto,
      jaSelecionados: nomesJaSelecionadosNesteLocal,
      nomeLocal: nomeLocal,
      ultimaDataDuplaPorLocal: ultimaDataDuplaPorLocal,
    );
    if (ultimaDuplaA != ultimaDuplaB) {
      return ultimaDuplaA.compareTo(ultimaDuplaB);
    }

    // O descanso só desempata quando a carga acumulada, o local e a dupla
    // estão equilibrados. Nunca deve fazer alguém muito escalado ultrapassar
    // uma pessoa que trabalhou bem menos.
    final ultimaDataA = ultimaDataEscaladaPorVoluntario[a.texto];
    final ultimaDataB = ultimaDataEscaladaPorVoluntario[b.texto];
    final distanciaA = ultimaDataA == null
        ? 999999
        : indiceDataAtual - ultimaDataA;
    final distanciaB = ultimaDataB == null
        ? 999999
        : indiceDataAtual - ultimaDataB;
    return distanciaB.compareTo(distanciaA);
  }

  bool _voluntarioPodeSerPreservadoParaLocalFuturo({
    required CheckBoxModeloVoluntario voluntario,
    required CheckBoxModeloLocalTrabalho localAtual,
    required CheckBoxModeloLocalTrabalho localFuturo,
    required String diaSemanaAtual,
    required String diaAtual,
    required bool dataAdicionadaManualmente,
    required Map<String, Set<String>> locaisEscaladosPorVoluntario,
  }) {
    final locaisAtuais =
        locaisEscaladosPorVoluntario[voluntario.texto] ?? const <String>{};
    final regraFutura = _regrasLocaisIA[localFuturo.nome];
    final origensFuturas =
        regraFutura?.locaisOrigemPermitidos ?? const <String>[];
    if (origensFuturas.isEmpty) return false;

    final jaEstaNoLocalAtual = locaisAtuais.any(
          (nome) => _normalizar(nome) == _normalizar(localAtual.nome),
    );
    final funcoesAposLocalAtual =
        locaisAtuais.length + (jaEstaNoLocalAtual ? 0 : 1);
    // A função futura seria uma terceira atribuição no mesmo dia, o que é
    // proibido pelo motor. Não preserve esse candidato artificialmente.
    if (funcoesAposLocalAtual >= 2) return false;

    final possuiOrigem = origensFuturas.any((origem) {
      final origemNormalizada = _normalizar(origem);
      return locaisAtuais.any(
            (atual) => _normalizar(atual) == origemNormalizada,
      ) ||
          (locaisAtuais.isEmpty &&
              _normalizar(localAtual.nome) == origemNormalizada);
    });
    if (!possuiOrigem) return false;

    final origemProibida =
        regraFutura?.locaisOrigemProibidos ?? const <String>[];
    if (origemProibida.any((proibido) {
      final proibidoNormalizado = _normalizar(proibido);
      return locaisAtuais.any(
            (atual) => _normalizar(atual) == proibidoNormalizado,
      ) ||
          _normalizar(localAtual.nome) == proibidoNormalizado;
    })) {
      return false;
    }

    final ehPrimeiroHorario = _localEhPrimeiroHorario(localFuturo.nome);
    final ehSegundoHorario = _localEhSegundoHorario(localFuturo.nome);
    final localFuturoAberto = dataAdicionadaManualmente
        ? _localPermiteDataManual(
      local: localFuturo,
      diaIdentificado: _identificarDiaChave(diaSemanaAtual),
      ehPrimeiroHorario: ehPrimeiroHorario,
      ehSegundoHorario: ehSegundoHorario,
    )
        : _localPermiteDiaETurno(
      local: localFuturo,
      diaIdentificado: _identificarDiaChave(diaSemanaAtual),
      ehPrimeiroHorario: ehPrimeiroHorario,
      ehSegundoHorario: ehSegundoHorario,
    );
    if (!localFuturoAberto ||
        _voluntarioJaEstaEmEscalaPdf(voluntario.texto, diaAtual) ||
        _voluntarioTemRestricaoExplicitaParaLocal(
          voluntario,
          localFuturo.nome,
        ) ||
        !_voluntarioPodeTrabalharNoDia(
          voluntario,
          diaSemanaAtual,
          localFuturo,
        )) {
      return false;
    }

    // Simula a função atual para impedir que uma pessoa seja usada agora
    // quando ela é a única alternativa elegível para uma dependência futura.
    final locaisHipoteticos = <String>{...locaisAtuais, localAtual.nome};
    if (_conflitaComOutraFuncaoDeEntrevista(
      localDestino: localFuturo.nome,
      locaisJaEscalados: locaisHipoteticos,
    )) {
      return false;
    }
    return true;
  }

  int _prioridadeCoberturaFutura({
    required CheckBoxModeloVoluntario voluntario,
    required List<CheckBoxModeloVoluntario> candidatosDoLocalAtual,
    required CheckBoxModeloLocalTrabalho localAtual,
    required List<CheckBoxModeloLocalTrabalho> locaisFuturos,
    required int vagasRestantesNesteLocal,
    required String diaSemanaAtual,
    required String diaAtual,
    required bool dataAdicionadaManualmente,
    required Map<String, Set<String>> locaisEscaladosPorVoluntario,
  }) {
    // Identifica quantas pessoas diferentes são indispensáveis para as
    // dependências futuras deste local de origem. Isso evita gastar a única
    // pessoa de uma função restritiva antes de montar todas as vagas da origem.
    final candidatosCriticos = <String>{};
    for (final localFuturo in locaisFuturos) {
      final candidatosFuturos = candidatosDoLocalAtual.where((candidato) {
        return _voluntarioPodeSerPreservadoParaLocalFuturo(
          voluntario: candidato,
          localAtual: localAtual,
          localFuturo: localFuturo,
          diaSemanaAtual: diaSemanaAtual,
          diaAtual: diaAtual,
          dataAdicionadaManualmente: dataAdicionadaManualmente,
          locaisEscaladosPorVoluntario: locaisEscaladosPorVoluntario,
        );
      }).toList();
      if (candidatosFuturos.length == 1) {
        candidatosCriticos.add(
          _normalizar(candidatosFuturos.single.texto),
        );
      }
    }

    if (!candidatosCriticos.contains(_normalizar(voluntario.texto))) {
      return 0;
    }

    // Se ainda há mais vagas de origem do que pessoas críticas, escolhe-se
    // primeiro alguém menos carregado que não seja indispensável. Quando as
    // vagas restantes se igualam ao número de pessoas críticas, inclui-se a
    // pessoa necessária para não deixar a função futura sem candidato.
    if (candidatosCriticos.length >= vagasRestantesNesteLocal) {
      return -100;
    }
    return 1;
  }

  String _escolherVoluntarioEquilibrado({
    required List<CheckBoxModeloVoluntario> listaVoluntarios,
    required String diaSemanaAtual,
    required CheckBoxModeloLocalTrabalho local,
    required Map<String, Set<String>> locaisEscaladosPorVoluntario,
    required Map<String, int> contagemGeralEscalas,
    required Map<String, Map<String, int>> contagemPorLocal,
    required Map<String, int> contagemDiasEscalados,
    required Map<String, int> ultimaDataEscaladaPorVoluntario,
    required int indiceDataAtual,
    required String mesAtual,
    required String diaAtual,
    required Map<String, Map<String, Set<String>>>
    datasEscaladasPorVoluntarioPorMes,
    required List<String> nomesJaSelecionadosNesteLocal,
    required Map<String, Map<String, int>> contagemDuplasPorLocal,
    required Map<String, Map<String, int>> ultimaDataDuplaPorLocal,
    required List<CheckBoxModeloLocalTrabalho> locaisFuturos,
    required int vagasRestantesNesteLocal,
    required bool dataAdicionadaManualmente,
    bool permiteReutilizacaoSeNecessario = false,
  }) {
    final String nomeLocal = local.nome;

    final regraLocal = _regrasLocaisIA[nomeLocal];
    final locaisOrigemPermitidos =
        regraLocal?.locaisOrigemPermitidos ?? const <String>[];
    final locaisOrigemProibidos =
        regraLocal?.locaisOrigemProibidos ?? const <String>[];
    final ehLocalDependente = locaisOrigemPermitidos.isNotEmpty;
    final ehLocalFazerEntrevista =
        _tipoFuncaoEntrevista(nomeLocal) == 'fazer_entrevista';

    if (ehLocalDependente) {
      final bloqueadosPelaOrigem =
      listaVoluntarios
          .where((vol) {
        final locaisJaEscalados =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return locaisOrigemProibidos.any(
              (proibido) => locaisJaEscalados.any(
                (jaEscalado) =>
            _normalizar(jaEscalado) == _normalizar(proibido),
          ),
        );
      })
          .map((vol) => vol.texto)
          .toList();
      debugPrint(
        '[ESCALA][DEPENDÊNCIA] Avaliando "$nomeLocal"; '
            'origens aceitas=$locaisOrigemPermitidos; '
            'origens proibidas=$locaisOrigemProibidos; '
            'voluntários bloqueados pelas origens proibidas=$bloqueadosPelaOrigem',
      );
    }

    // Primeiro reúne todos que cumprem disponibilidade, observações,
    // restrições mensais e exclusões de origem. Depois separa voluntários
    // livres dos que já estão em outro local, para só reutilizar no plano B.
    final candidatosValidos =
    listaVoluntarios.where((vol) {
      final locaisJaEscalados =
          locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};

      // Fazer a entrevista e gravar a entrevista são atividades simultâneas.
      // A proibição é bilateral e verificada antes de qualquer outro filtro.
      if (_conflitaComOutraFuncaoDeEntrevista(
        localDestino: nomeLocal,
        locaisJaEscalados: locaisJaEscalados,
      )) {
        debugPrint(
          '[ESCALA][ENTREVISTA][BLOQUEIO] ${vol.texto} não pode ser selecionado para "$nomeLocal": '
              'já está em uma função simultânea de entrevista ($locaisJaEscalados). '
              'É necessário escolher outra pessoa.',
        );
        return false;
      }

      // Restrição individual explícita tem prioridade sobre a dependência do
      // local. O bloqueio é individual: outros candidatos continuam elegíveis.
      if (_voluntarioTemRestricaoExplicitaParaLocal(vol, nomeLocal)) {
        debugPrint(
          '[ESCALA][OBSERVAÇÃO][BLOQUEIO LOCAL] ${vol.texto} não será usado '
              'em "$nomeLocal" porque sua observação individual contém uma '
              'restrição incompatível.',
        );
        return false;
      }

      final estaEmOrigemProibida = locaisOrigemProibidos.any((proibido) {
        return locaisJaEscalados.any(
              (jaEscalado) => _normalizar(jaEscalado) == _normalizar(proibido),
        );
      });
      if (estaEmOrigemProibida) {
        debugPrint(
          '[ESCALA][DEPENDÊNCIA][ORIGEM PROIBIDA] ${vol.texto} não pode '
              'preencher "$nomeLocal": já está em uma origem excluída '
              '($locaisJaEscalados).',
        );
        return false;
      }

      // Limite de acúmulo diário: uma função original + no máximo uma
      // função adicional. A segunda função adicional fica indisponível,
      // inclusive em locais que autorizam reaproveitamento por dependência.
      if (locaisJaEscalados.length >= 2) {
        debugPrint(
          '[ESCALA][REUTILIZAÇÃO][BLOQUEIO] ${vol.texto} não será selecionado para "$nomeLocal": '
              'já possui ${locaisJaEscalados.length} funções nesta data ($locaisJaEscalados). '
              'O limite é uma função original + uma adicional.',
        );
        return false;
      }

      // A pessoa já escalada em qualquer função nos PDFs anexados não pode
      // receber outra função nesta mesma data; em outro dia continua elegível.
      if (_voluntarioJaEstaEmEscalaPdf(vol.texto, diaAtual)) {
        debugPrint(
          '[ESCALA][PDF][BLOQUEIO] ${vol.texto} já consta em uma escala anexada em $diaAtual. '
              'Será considerado somente em outra data.',
        );
        return false;
      }

      // Ninguém pode preencher duas vagas do mesmo local com o próprio nome.
      if (locaisJaEscalados.any(
            (nome) => _normalizar(nome) == _normalizar(nomeLocal),
      )) {
        debugPrint(
          '[ESCALA][VAGA DUPLICADA] ${vol.texto} já está em "$nomeLocal" '
              'nesta data e não pode preencher outra vaga do mesmo local.',
        );
        return false;
      }

      if (!_respeitaLimiteMensal(
        voluntario: vol,
        mes: mesAtual,
        dia: diaAtual,
        datasEscaladasPorMes: datasEscaladasPorVoluntarioPorMes,
      )) {
        debugPrint(
          '[ESCALA][CANDIDATO][BLOQUEIO MENSAL] ${vol.texto} não pode '
              'preencher "$nomeLocal": atingiu o limite mensal.',
        );
        return false;
      }

      // A própria validação registra o motivo específico (disponibilidade,
      // turno, perfil ou observação), evitando o antigo log genérico que não
      // permitia saber por que uma pessoa recebia poucas atribuições.
      return _voluntarioPodeTrabalharNoDia(vol, diaSemanaAtual, local);
    }).toList();

    List<CheckBoxModeloVoluntario> elegiveisHoje;
    var selecionandoPlanoBFallback = false;
    if (ehLocalFazerEntrevista && locaisOrigemPermitidos.isNotEmpty) {
      // A prioridade principal é reaproveitar alguém que já esteja em
      // midia_culto (gravação do culto). Depois tentamos ADTL Kids e RESERVA.
      // Se alguém da gravação tiver restrição individual para a entrevista,
      // essa pessoa é descartada, mas a vaga pode ser preenchida por outro
      // voluntário elegível, mesmo que ele não esteja nas origens citadas.
      bool estaEmUmaOrigem(
          CheckBoxModeloVoluntario vol,
          List<String> origens,
          ) {
        if (origens.isEmpty) return false;
        final locaisDaPessoa =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return origens.any(
              (origem) => locaisDaPessoa.any(
                (localJaEscalado) =>
            _normalizar(localJaEscalado) == _normalizar(origem),
          ),
        );
      }

      final origensGravacaoCulto = locaisOrigemPermitidos.where((origem) {
        final origemNormalizada = _normalizar(origem);
        return origemNormalizada.contains('culto') &&
            !origemNormalizada.contains('entrevista');
      }).toList();
      final origensAdtlKids = locaisOrigemPermitidos.where((origem) {
        final origemNormalizada = _normalizar(origem);
        return origemNormalizada.contains('adtl') &&
            origemNormalizada.contains('kids');
      }).toList();
      final origensReserva = locaisOrigemPermitidos
          .where((origem) => _ehLocalReserva(origem))
          .toList();

      final candidatosDaGravacao = candidatosValidos
          .where((vol) => estaEmUmaOrigem(vol, origensGravacaoCulto))
          .toList();
      final candidatosDaAdtl = candidatosValidos
          .where((vol) => estaEmUmaOrigem(vol, origensAdtlKids))
          .toList();
      final candidatosDaReserva = candidatosValidos
          .where((vol) => estaEmUmaOrigem(vol, origensReserva))
          .toList();

      // Registra conflitos individuais em QUALQUER origem autorizada, não
      // somente na gravação do culto. Isso inclui, por exemplo, uma pessoa da
      // RESERVA cuja observação proíbe entrevistas.
      final candidatosDasOrigensComRestricao = listaVoluntarios.where((vol) {
        return estaEmUmaOrigem(vol, locaisOrigemPermitidos) &&
            _voluntarioTemRestricaoExplicitaParaLocal(vol, nomeLocal);
      }).map((vol) => vol.texto).toList();

      // Último recurso: pessoas que passaram por TODOS os filtros obrigatórios,
      // mas não estão na gravação do culto nem na reserva. A seleção normal já
      // esgotou a gravação, ADTL Kids e RESERVA antes de chegar a esta lista.
      // A gravação da entrevista também permanece excluída.
      bool estaForaDasOrigensCriticas(CheckBoxModeloVoluntario vol) {
        final locaisDaPessoa =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        final estaNaGravacaoCulto = locaisDaPessoa.any(
              (localJaEscalado) => origensGravacaoCulto.any(
                (origem) =>
            _normalizar(localJaEscalado) == _normalizar(origem),
          ),
        );
        final estaNaReserva = locaisDaPessoa.any(_ehLocalReserva);
        final estaGravandoEntrevista = locaisDaPessoa.any(
              (localJaEscalado) =>
          _tipoFuncaoEntrevista(localJaEscalado) == 'gravacao_entrevista',
        );
        return !estaNaGravacaoCulto &&
            !estaNaReserva &&
            !estaGravandoEntrevista;
      }

      final candidatosForaDasOrigensCriticas = candidatosValidos
          .where(estaForaDasOrigensCriticas)
          .toList();
      final candidatosLivresForaDasOrigensCriticas =
      candidatosForaDasOrigensCriticas.where((vol) {
        return (locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{})
            .isEmpty;
      }).toList();

      if (candidatosDasOrigensComRestricao.isNotEmpty) {
        debugPrint(
          '[ESCALA][ENTREVISTA][CONFLITO DE OBSERVAÇÕES] '
              'Os voluntários ${candidatosDasOrigensComRestricao.join(', ')} '
              'estão em uma origem indicada pelo local, mas possuem restrição '
              'individual para "$nomeLocal". Serão descartados individualmente.',
        );
      }

      if (candidatosDaGravacao.isNotEmpty) {
        // 1ª prioridade: alguém já escalado na gravação geral do culto.
        elegiveisHoje = candidatosDaGravacao;
        debugPrint(
          '[ESCALA][ENTREVISTA][PRIORIDADE GRAVAÇÃO DO CULTO] "$nomeLocal": '
              '${elegiveisHoje.map((v) => v.texto).toList()} são elegíveis e '
              'serão considerados antes de ADTL Kids ou RESERVA.',
        );
      } else if (candidatosDaAdtl.isNotEmpty) {
        // 2ª prioridade: alguém já escalado em ADTL Kids.
        elegiveisHoje = candidatosDaAdtl;
        debugPrint(
          '[ESCALA][ENTREVISTA][ORIGEM ADTL] "$nomeLocal": não há pessoa '
              'elegível na gravação do culto. Usando ADTL Kids: '
              '${elegiveisHoje.map((v) => v.texto).toList()}.',
        );
      } else if (candidatosDaReserva.isNotEmpty) {
        // 3ª prioridade: RESERVA continua sendo a alternativa normal antes
        // de procurar qualquer pessoa fora das origens previstas.
        elegiveisHoje = candidatosDaReserva;
        debugPrint(
          '[ESCALA][ENTREVISTA][RESERVA] "$nomeLocal": não há pessoa '
              'elegível na gravação do culto nem na ADTL Kids. Usando RESERVA: '
              '${elegiveisHoje.map((v) => v.texto).toList()}.',
        );
      } else if (candidatosLivresForaDasOrigensCriticas.isNotEmpty ||
          candidatosForaDasOrigensCriticas.isNotEmpty) {
        // 4ª e última prioridade: prefere primeiro alguém ainda livre. Só se
        // não houver pessoa livre considera alguém já escalado em outra função
        // não crítica (e que ainda esteja abaixo do limite diário de duas).
        // Nunca retira a pessoa da RESERVA nem reutiliza quem está na gravação
        // do culto ou gravando a própria entrevista.
        elegiveisHoje = candidatosLivresForaDasOrigensCriticas.isNotEmpty
            ? candidatosLivresForaDasOrigensCriticas
            : candidatosForaDasOrigensCriticas;
        debugPrint(
          '[ESCALA][ENTREVISTA][ULTIMO RECURSO FORA DAS ORIGENS] "$nomeLocal": '
              'gravação do culto, ADTL Kids e RESERVA não possuem candidato '
              'compatível. Mantendo bloqueios individuais e de PDF; buscando '
              'alguém fora da gravação do culto e da RESERVA '
              '(prioridade para voluntário livre): '
              '${elegiveisHoje.map((v) => v.texto).toList()}. '
              'Conflitos individuais nas origens=${candidatosDasOrigensComRestricao}.',
        );
      } else {
        elegiveisHoje = <CheckBoxModeloVoluntario>[];
        debugPrint(
          '[ESCALA][ENTREVISTA][SEM CANDIDATO] "$nomeLocal": gravação do culto, '
              'ADTL Kids, RESERVA e busca de último recurso não possuem pessoa '
              'que passe por todas as validações. Disponibilidade, observações, '
              'limite de duas funções, conflito de entrevista, bloqueios de PDF '
              'e limite mensal foram preservados.',
        );
      }
    } else if (ehLocalFazerEntrevista) {
      // Compatibilidade para locais de entrevista que não tenham uma origem
      // explícita cadastrada: mantém a seleção geral, mas respeita todos os
      // bloqueios individuais e o conflito entre gravação e condução.
      final livres = candidatosValidos.where((vol) {
        final locaisDaPessoa =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return locaisDaPessoa.isEmpty;
      }).toList();

      final jaEscaladosForaDaReserva = candidatosValidos.where((vol) {
        final locaisDaPessoa =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return locaisDaPessoa.isNotEmpty &&
            !locaisDaPessoa.any(_ehLocalReserva);
      }).toList();

      final jaEscaladosNaReserva = candidatosValidos.where((vol) {
        final locaisDaPessoa =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return locaisDaPessoa.length == 1 &&
            locaisDaPessoa.any(_ehLocalReserva);
      }).toList();

      if (livres.isNotEmpty) {
        elegiveisHoje = livres;
        debugPrint(
          '[ESCALA][ENTREVISTA][PRIORIDADE] "$nomeLocal": '
              '${livres.length} voluntário(s) livre(s) elegível(is). '
              'A reserva será mantida como última alternativa.',
        );
      } else if (jaEscaladosForaDaReserva.isNotEmpty) {
        elegiveisHoje = jaEscaladosForaDaReserva;
      } else if (jaEscaladosNaReserva.isNotEmpty) {
        elegiveisHoje = jaEscaladosNaReserva;
      } else {
        elegiveisHoje = <CheckBoxModeloVoluntario>[];
      }
    } else if (ehLocalDependente) {
      // Demais dependências continuam rígidas: a observação exige alguém
      // que já esteja escalado em uma das origens autorizadas.
      elegiveisHoje = candidatosValidos.where((vol) {
        final jaEscalados =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return locaisOrigemPermitidos.any(
              (origem) => jaEscalados.any(
                (jaEscalado) => _normalizar(jaEscalado) == _normalizar(origem),
          ),
        );
      }).toList();
    } else {
      // Regra padrão: sempre tentar primeiro alguém que ainda não foi escalado.
      final livres = candidatosValidos.where((vol) {
        return (locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{})
            .isEmpty;
      }).toList();

      if (livres.isNotEmpty) {
        elegiveisHoje = livres;
      } else if (permiteReutilizacaoSeNecessario) {
        // Plano B autorizado pelo texto do local: só chega aqui quando não
        // existe mais voluntário livre elegível para esta vaga.
        selecionandoPlanoBFallback = true;
        elegiveisHoje = candidatosValidos.where((vol) {
          return (locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{})
              .isNotEmpty;
        }).toList();
        if (elegiveisHoje.isNotEmpty) {
          debugPrint(
            '[ESCALA][RESERVA][PLANO B] "$nomeLocal": sem voluntários livres. '
                'Candidatos já escalados=${elegiveisHoje.map((v) => v.texto).toList()}.',
          );
        }
      } else {
        elegiveisHoje = <CheckBoxModeloVoluntario>[];
      }
    }

    if (ehLocalDependente || ehLocalFazerEntrevista) {
      debugPrint(
        '[ESCALA][DEPENDÊNCIA][RESUMO CANDIDATOS] "$nomeLocal": '
            'candidatos após filtros básicos=${candidatosValidos.map((v) => v.texto).toList()}; '
            'candidatos efetivamente utilizáveis=${elegiveisHoje.map((v) => v.texto).toList()}; '
            'origens aceitas=$locaisOrigemPermitidos; '
            'origens proibidas=$locaisOrigemProibidos.',
      );
    }

    if (elegiveisHoje.isEmpty) {
      return "Sem voluntário";
    }

    int compararCandidatos(
        CheckBoxModeloVoluntario a,
        CheckBoxModeloVoluntario b,
        ) {
      final prioridadeFuturaA = _prioridadeCoberturaFutura(
        voluntario: a,
        candidatosDoLocalAtual: elegiveisHoje,
        localAtual: local,
        locaisFuturos: locaisFuturos,
        vagasRestantesNesteLocal: vagasRestantesNesteLocal,
        diaSemanaAtual: diaSemanaAtual,
        diaAtual: diaAtual,
        dataAdicionadaManualmente: dataAdicionadaManualmente,
        locaisEscaladosPorVoluntario: locaisEscaladosPorVoluntario,
      );
      final prioridadeFuturaB = _prioridadeCoberturaFutura(
        voluntario: b,
        candidatosDoLocalAtual: elegiveisHoje,
        localAtual: local,
        locaisFuturos: locaisFuturos,
        vagasRestantesNesteLocal: vagasRestantesNesteLocal,
        diaSemanaAtual: diaSemanaAtual,
        diaAtual: diaAtual,
        dataAdicionadaManualmente: dataAdicionadaManualmente,
        locaisEscaladosPorVoluntario: locaisEscaladosPorVoluntario,
      );
      if (prioridadeFuturaA != prioridadeFuturaB) {
        return prioridadeFuturaA.compareTo(prioridadeFuturaB);
      }
      return _compararPrioridadeDistribuicao(
        a: a,
        b: b,
        nomeLocal: nomeLocal,
        indiceDataAtual: indiceDataAtual,
        ultimaDataEscaladaPorVoluntario: ultimaDataEscaladaPorVoluntario,
        contagemDiasEscalados: contagemDiasEscalados,
        contagemGeralEscalas: contagemGeralEscalas,
        contagemPorLocal: contagemPorLocal,
        nomesJaSelecionadosNesteLocal: nomesJaSelecionadosNesteLocal,
        contagemDuplasPorLocal: contagemDuplasPorLocal,
        ultimaDataDuplaPorLocal: ultimaDataDuplaPorLocal,
      );
    }

    // Exibe a carga somente dos candidatos que passaram por todas as regras.
    // Isso permite distinguir desequilíbrio do algoritmo de indisponibilidade
    // real do voluntário nas datas/locais restantes.
    final cargasElegiveis = elegiveisHoje
        .map(
          (vol) =>
      '${vol.texto}=carga_estimada:${contagemGeralEscalas[vol.texto] ?? 0}',
    )
        .toList();
    debugPrint(
      '[ESCALA][DISTRIBUIÇÃO][CARGA DOS CANDIDATOS] "$nomeLocal": '
          'carga estimada (1 ponto por data anterior no PDF + 1 por função gerada): '
          '${cargasElegiveis.join('; ')}.',
    );

    // No plano B, o equilíbrio global vem antes da preferência por RESERVA.
    // Assim, estar na reserva não faz uma pessoa muito escalada ser escolhida
    // repetidamente quando existe alguém elegível com carga bem menor.
    // RESERVA só desempata candidatos com carga e histórico equivalentes.
    elegiveisHoje.sort((a, b) {
      final comparacaoCarga = compararCandidatos(a, b);
      if (comparacaoCarga != 0) return comparacaoCarga;

      if (selecionandoPlanoBFallback) {
        final locaisA =
            locaisEscaladosPorVoluntario[a.texto] ?? const <String>{};
        final locaisB =
            locaisEscaladosPorVoluntario[b.texto] ?? const <String>{};
        final aReserva = locaisA.any(_ehLocalReserva);
        final bReserva = locaisB.any(_ehLocalReserva);
        if (aReserva != bReserva) return aReserva ? -1 : 1;
      }
      return 0;
    });

    final escolhido = elegiveisHoje.first;
    final menorCargaElegivel = elegiveisHoje
        .map((vol) => contagemGeralEscalas[vol.texto] ?? 0)
        .reduce((a, b) => a < b ? a : b);
    final cargaEscolhido = contagemGeralEscalas[escolhido.texto] ?? 0;
    if (cargaEscolhido > menorCargaElegivel) {
      final motivo = selecionandoPlanoBFallback
          ? 'a prioridade explícita da reserva no plano B'
          : 'a preservação de uma pessoa para dependência futura';
      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][EXCEÇÃO DE CARGA] "$nomeLocal": '
            '${escolhido.texto} tem $cargaEscolhido ponto(s) de carga estimada, enquanto '
            'a menor carga elegível é $menorCargaElegivel. Motivo: $motivo. '
            'Candidatos=$cargasElegiveis.',
      );
    }
    final ultimaDataEscolhido =
    ultimaDataEscaladaPorVoluntario[escolhido.texto];
    final distanciaEscolhido = ultimaDataEscolhido == null
        ? null
        : indiceDataAtual - ultimaDataEscolhido;
    final existeAlguemComCargaMenor = elegiveisHoje.any((vol) {
      return (contagemGeralEscalas[vol.texto] ?? 0) <
          (contagemGeralEscalas[escolhido.texto] ?? 0);
    });
    if (distanciaEscolhido != null &&
        distanciaEscolhido <= 2 &&
        !existeAlguemComCargaMenor) {
      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][INTERVALO CURTO] ${escolhido.texto} será '
            'escalado novamente em "$nomeLocal". Entre os candidatos elegíveis, '
            'não existe alternativa com carga comparativa menor; o descanso foi usado '
            'apenas depois do equilíbrio de funções e datas.',
      );
    }

    debugPrint(
      '[ESCALA][DISTRIBUIÇÃO][EQUILÍBRIO] ${escolhido.texto} escolhido para '
          '"$nomeLocal": carga comparativa estimada=${contagemGeralEscalas[escolhido.texto] ?? 0}, '
          'datas trabalhadas=${contagemDiasEscalados[escolhido.texto] ?? 0}, '
          'vezes neste local=${contagemPorLocal[escolhido.texto]?[nomeLocal] ?? 0}, '
          'distância desde a última escala=${distanciaEscolhido ?? 'nunca escalado'}.',
    );
    return escolhido.texto;
  }

  bool _voluntarioTemRestricaoExplicitaParaLocal(
      CheckBoxModeloVoluntario voluntario,
      String nomeLocal,
      ) {
    final regra = _regrasObservacoesIA[voluntario.texto];
    final localNormalizado = _normalizar(nomeLocal);

    final localProibido = regra?.locaisProibidos.any(
          (local) => _normalizar(local) == localNormalizado,
    ) ??
        false;
    final foraDosLocaisExclusivos =
        (regra?.locaisExclusivos.isNotEmpty ?? false) &&
            !(regra!.locaisExclusivos.any(
                  (local) => _normalizar(local) == localNormalizado,
            ));

    if (localProibido || foraDosLocaisExclusivos) return true;

    // Complemento para observações curtas: a proibição precisa mencionar
    // o local dentro da MESMA cláusula que contém a negação. Não basta a
    // observação mencionar entrevista e ter uma negação referente a outro
    // local (ex.: "não colocar na entrada; pode atuar nas entrevistas").
    final observacao = _normalizar(voluntario.observacao);
    final localEhEntrevista = localNormalizado.contains('entrevista');
    if (!localEhEntrevista || observacao.isEmpty) return false;

    return _dividirObservacaoPorEscopo(observacao).any((clausula) {
      return _observacaoMencionaLocal(clausula, nomeLocal) &&
          _clausulaIndicaNegacaoDeLocal(clausula);
    });
  }

  bool _voluntarioPodeTrabalharNoDia(
      CheckBoxModeloVoluntario vol,
      String diaSemanaAtual,
      CheckBoxModeloLocalTrabalho local,
      ) {
    String diasPermitidos = _normalizar(vol.diasDisponiveis);
    String obsVoluntario = _normalizar(vol.observacao);
    String diaLimpo = _normalizar(diaSemanaAtual);
    String localLimpo = _normalizar(local.nome);
    String diaIdentificado = _identificarDiaChave(diaLimpo);

    if (!_isDisponivelTodosOsDias(vol)) {
      if (diaIdentificado.isEmpty ||
          !diasPermitidos.contains(diaIdentificado)) {
        debugPrint(
          '[ESCALA][DISPONIBILIDADE][BLOQUEIO] ${vol.texto} não pode atuar '
              'em "${local.nome}" no dia "$diaSemanaAtual". Dias cadastrados="${vol.diasDisponiveis}".',
        );
        return false;
      }
    }

    if (!_localPermiteVoluntario(vol, local)) {
      return false;
    }

    final regraIA = _regrasObservacoesIA[vol.texto];
    // A numeração é identificada exclusivamente pelo nome do local.
    // Locais sem sufixo 01/02 são compartilhados/neutros para a regra de turno.
    final ehPrimeiroHorario = _localEhPrimeiroHorario(local.nome);
    final ehSegundoHorario = _localEhSegundoHorario(local.nome);
    final turnosBloqueados =
        regraIA?.turnosProibidos.map(_normalizar).toSet() ?? <String>{};
    final somenteSegundo =
        _somenteSegundoHorario(vol.observacao) ||
            (turnosBloqueados.contains('primeiro') &&
                !turnosBloqueados.contains('segundo'));
    final somentePrimeiro =
        _somentePrimeiroHorario(vol.observacao) ||
            (turnosBloqueados.contains('segundo') &&
                !turnosBloqueados.contains('primeiro'));

    // A restrição só bloqueia o turno oposto em locais numerados.
    // Locais sem 01/02 (oferta, reserva etc.) são neutros e continuam elegíveis.
    if (somenteSegundo && ehPrimeiroHorario) {
      debugPrint(
        '[ESCALA][TURNO] ${vol.texto} não pode ser escalado em "${local.nome}": '
            'observação exige somente o segundo horário; este local está '
            'identificado como primeiro horário.',
      );
      return false;
    }
    if (somentePrimeiro && ehSegundoHorario) {
      debugPrint(
        '[ESCALA][TURNO] ${vol.texto} não pode ser escalado em "${local.nome}": '
            'observação exige somente o primeiro horário; este local está '
            'identificado como segundo horário.',
      );
      return false;
    }

    if (regraIA != null) {
      if (diaIdentificado.isNotEmpty &&
          regraIA.diasProibidos.any(
                (d) => _normalizar(d).contains(diaIdentificado),
          )) {
        debugPrint(
          '[ESCALA][DIA][BLOQUEIO] ${vol.texto} não pode atuar em '
              '"${local.nome}" no dia "$diaSemanaAtual": dia expressamente proibido.',
        );
        return false;
      }

      if (regraIA.turnosProibidos.any(
            (t) => _normalizar(t).contains('primeiro'),
      ) &&
          ehPrimeiroHorario) {
        debugPrint(
          '[ESCALA][TURNO][BLOQUEIO] ${vol.texto} não pode atuar em '
              '"${local.nome}": a regra proíbe o primeiro horário.',
        );
        return false;
      }

      if (regraIA.turnosProibidos.any(
            (t) => _normalizar(t).contains('segundo'),
      ) &&
          ehSegundoHorario) {
        debugPrint(
          '[ESCALA][TURNO][BLOQUEIO] ${vol.texto} não pode atuar em '
              '"${local.nome}": a regra proíbe o segundo horário.',
        );
        return false;
      }

      if (regraIA.locaisProibidos.any((l) => _normalizar(l) == localLimpo)) {
        debugPrint(
          '[ESCALA][OBSERVAÇÃO][BLOQUEIO LOCAL] ${vol.texto} não pode atuar '
              'em "${local.nome}": local consta na lista de locais proibidos.',
        );
        return false;
      }

      if (regraIA.locaisExclusivos.isNotEmpty) {
        bool permitidoNaIA = regraIA.locaisExclusivos.any(
              (l) => _normalizar(l) == localLimpo,
        );
        if (!permitidoNaIA) {
          debugPrint(
            '[ESCALA][OBSERVAÇÃO][EXCLUSIVIDADE] ${vol.texto} não pode atuar '
                'em "${local.nome}": sua observação limita a atuação a '
                '${regraIA.locaisExclusivos}.',
          );
          return false;
        }
      }

      return true;
    }

    // Restrições pessoais vêm exclusivamente do campo Observação.
    // Categoria/perfil é avaliado separadamente por _localPermiteVoluntario,
    // usando os termos exigidos/proibidos cadastrados no próprio local.
    String textoPerfil = obsVoluntario;
    if (textoPerfil.contains('nao') ||
        textoPerfil.contains('exceto') ||
        textoPerfil.contains('fora') ||
        textoPerfil.contains('nunca') ||
        textoPerfil.contains('folga')) {
      if (diaIdentificado.isNotEmpty && textoPerfil.contains(diaIdentificado)) {
        debugPrint(
          '[ESCALA][OBSERVAÇÃO][BLOQUEIO DIA] ${vol.texto} não pode atuar '
              'em "${local.nome}" no dia "$diaSemanaAtual": observação pessoal="${vol.observacao}".',
        );
        return false;
      }
    }

    bool restricaoNaoPrimeiro =
        textoPerfil.contains('nao primeiro') ||
            textoPerfil.contains('nao_primeiro');
    bool restricaoSomentePrimeiro =
        textoPerfil.contains('somente primeiro') ||
            textoPerfil.contains('apenas primeiro') ||
            RegExp(r'\bso primeiro\b').hasMatch(textoPerfil);

    bool restricaoNaoSegundo =
        textoPerfil.contains('nao segundo') ||
            textoPerfil.contains('nao_segundo');
    bool restricaoSomenteSegundo =
        textoPerfil.contains('somente segundo') ||
            textoPerfil.contains('apenas segundo') ||
            RegExp(r'\bso segundo\b').hasMatch(textoPerfil);

    if (restricaoNaoPrimeiro && ehPrimeiroHorario) {
      debugPrint('[ESCALA][TURNO][BLOQUEIO] ${vol.texto}: observação proíbe o primeiro horário em "${local.nome}".');
      return false;
    }
    if (restricaoNaoSegundo && ehSegundoHorario) {
      debugPrint('[ESCALA][TURNO][BLOQUEIO] ${vol.texto}: observação proíbe o segundo horário em "${local.nome}".');
      return false;
    }
    if (restricaoSomentePrimeiro && !ehPrimeiroHorario) {
      debugPrint('[ESCALA][TURNO][EXCLUSIVIDADE] ${vol.texto}: observação permite somente o primeiro horário; local="${local.nome}".');
      return false;
    }
    if (restricaoSomenteSegundo && !ehSegundoHorario) {
      debugPrint('[ESCALA][TURNO][EXCLUSIVIDADE] ${vol.texto}: observação permite somente o segundo horário; local="${local.nome}".');
      return false;
    }

    // Não há bloqueio local por interseção genérica de palavras. Essa regra
    // confundia o termo da categoria (por exemplo, "mídia") com o alvo de uma
    // observação negativa sobre outro local (por exemplo, "não colocar na entrada").
    // Proibições locais são aplicadas pelas listas tipadas de regraIA e pelo
    // parser local com escopo de cláusula.

    if (_temRestricaoLocalExclusivo(vol)) {
      // A decisão usa apenas a observação pessoal; categoria/perfil não cria
      // exclusividade de local.
      // Uma exclusividade só autoriza os locais citados na MESMA cláusula.
      // Não procure palavras em toda a observação: uma cláusula posterior
      // poderia citar outra atividade e liberar indevidamente o local atual.
      final clausulasObservacao =
      _dividirObservacaoPorEscopo(textoPerfil);
      final permitidoNaClausula = clausulasObservacao.any((clausula) {
        return _clausulaIndicaExclusividadeDeLocal(clausula) &&
            _observacaoMencionaLocal(clausula, local.nome);
      });

      if (!permitidoNaClausula) {
        debugPrint(
          '[ESCALA][OBSERVAÇÃO][EXCLUSIVIDADE] ${vol.texto} não pode atuar '
              'em "${local.nome}": observação pessoal restringe os locais aceitos.',
        );
        return false;
      }
    }

    return true;
  }

  Future<void> chamarCadastroItens() async {
    try {
      await _atualizarEtapaCarregamento('Salvando a escala no Firebase...');
      final colecaoEscalas = FirebaseFirestore.instance
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase);

      // O próprio add() retorna a referência e o ID do documento criado.
      final documentoEscala = await colecaoEscalas.add({
        nomeDocumentoFireBase: nomeEscalaFormatada,
      });
      idDocumento = documentoEscala.id;

      for (int indice = 0; indice < escalaSorteada.length; indice++) {
        await _atualizarEtapaCarregamento(
          'Salvando dados: dia ${indice + 1} de ${escalaSorteada.length}...',
        );
        final linha = escalaSorteada[indice];
        await cadastrarItens(linha.entries.toList(), idDocumento);
      }

      if (!mounted) return;
      await _atualizarEtapaCarregamento(
        'Escala salva com sucesso! Abrindo os detalhes...',
      );
      if (!mounted) return;

      MetodosAuxiliares.exibirMensagens(
        Constantes.tipoNotificacaoSucesso,
        Textos.notificacaoSucesso,
        context,
      );
      limparListaDados();
      redirecionarProximaTela();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro('Erro ao criar a escala: $e');
    }
  }

  void chamarExibirMensagemErro(String erro) {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoErro,
      erro,
      context,
    );
  }

  Future<void> cadastrarItens(
      List<MapEntry<String, dynamic>> escala,
      String idDocumentoFirebase,
      ) async {
    final colecaoDados = FirebaseFirestore.instance
        .collection(nomeColecaoUsuariosFireBase)
        .doc(uidUsuario)
        .collection(nomeColecaoFireBase)
        .doc(idDocumentoFirebase)
        .collection(Constantes.fireBaseDadosCadastrados);

    await colecaoDados.add(criarMapComTodosOsDados(escala));
  }

  void limparListaDados() {
    PassarPegarDados.passarNomesLocaisTrabalho([]);
    PassarPegarDados.passarNomesVoluntarios([]);
    PassarPegarDados.passarIntervaloTrabalho([]);
    PassarPegarDados.passarDiasSemana([]);
    PassarPegarDados.passarHorarioSemanaDefinido("");
    PassarPegarDados.passarHorarioFinalSemanaDefinido("");
  }

  void redirecionarProximaTela() {
    Map<String, dynamic> dados = {};
    dados[Constantes.rotaArgumentoNomeEscala] = nomeEscalaFormatada;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] = idDocumento;
    Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        Constantes.rotaTelaEscalaDetalhada,
        arguments: dados,
      );
    });
  }

  Map<String, dynamic> criarMapComTodosOsDados(
      List<MapEntry<String, dynamic>> escala,
      ) {
    Map<String, dynamic> itemFinal = {};
    for (var element in escala) {
      itemFinal[element.key] = element.value;
    }
    return itemFinal;
  }

  Future<void> chamarFazerSorteio() async {
    final formulario = validacaoFormulario.currentState;
    if (formulario == null || !formulario.validate()) return;

    if (uidUsuario.trim().isEmpty) {
      chamarExibirMensagemErro(
        'Não foi possível identificar o usuário para salvar a escala.',
      );
      return;
    }

    setState(() {
      nomeEscalaFormatada =
          nomeEscala.text.trim().replaceAll(RegExp(r'\s+'), '_').toLowerCase();
      etapaCarregamento = 'Preparando a geração da escala...';
      avisoGeminiCarregamento = '';
      exibirWidgetCarregamento = true;
    });

    recuperarHorarioDefinidoInicioTrabalho();

    try {
      await fazerSorteio();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro('Erro ao gerar a escala: $e');
    }
  }

}
