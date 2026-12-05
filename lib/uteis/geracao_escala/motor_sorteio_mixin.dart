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
      int indiceData,
      ) {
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
        independentes.add(local);
      }
    }

    if (independentes.length > 1) {
      // Os locais principais alternam a ordem. Reserva continua depois deles
      // e antes dos locais que podem reutilizar alguém da reserva.
      final deslocamento = indiceData % independentes.length;
      final rotacionados = <CheckBoxModeloLocalTrabalho>[
        ...independentes.skip(deslocamento),
        ...independentes.take(deslocamento),
      ];

      final ordemPreferencial = <CheckBoxModeloLocalTrabalho>[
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
      ...independentes,
      ...reservas,
      ...dependentes,
    ]);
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
      // A ordem é recalculada por data para não consumir sempre os mesmos
      // voluntários restritos nas primeiras colunas.
      final locaisEmOrdem = _ordenarLocaisParaData(
        locaisSorteioVoluntarios,
        indiceData,
      );
      final chavesCalendario = _extrairChavesCalendario(datas);
      final mesAtual = chavesCalendario?['mes'] ?? '';
      final diaAtual = chavesCalendario?['dia'] ?? '';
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
      String diaSemanaAtual = _extrairDiaSemanaConstante(datas);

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
      for (final local in locaisEmOrdem) {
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

        final localAberto = _localPermiteDiaETurno(
          local: local,
          diaIdentificado: diaIdentificado,
          ehPrimeiroHorario: ehPrimeiroHorario,
          ehSegundoHorario: ehSegundoHorario,
        );

        if (!localAberto) {
          resultadosPorLocal[nomeLocal] = 'Sem voluntário';
          continue;
        }

        if (ehLocalFazerEntrevista) {
          debugPrint(
            '[ESCALA][ENTREVISTA] "$nomeLocal": as origens indicadas na observação '
                'serão tratadas como preferência, não como exigência. O sorteio '
                'buscará primeiro voluntário livre, depois alguém já escalado fora '
                'da reserva e, por último, alguém da reserva. Quem grava a entrevista '
                'continua inelegível para conduzi-la.',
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

    await _atualizarEtapaCarregamento(
      'Sorteio concluído. Salvando a escala...',
    );
    await chamarCadastroItens();
  }

  /// Compara candidatos aplicando uma distribuição global mais homogênea.
  ///
  /// Ordem de prioridade (depois dos filtros obrigatórios):
  /// 1. Evitar intervalo curto de até uma data intermediária sem escala,
  ///    quando houver outro candidato elegível (preferência, nunca bloqueio).
  /// 2. Preferir quem menos atuou neste local ao longo de toda a geração.
  /// 3. Preferir quem trabalhou em menos datas distintas no período.
  /// 4. Desempatar pela menor quantidade total de funções.
  int _compararPrioridadeDistribuicao({
    required CheckBoxModeloVoluntario a,
    required CheckBoxModeloVoluntario b,
    required String nomeLocal,
    required int indiceDataAtual,
    required Map<String, int> ultimaDataEscaladaPorVoluntario,
    required Map<String, int> contagemDiasEscalados,
    required Map<String, int> contagemGeralEscalas,
    required Map<String, Map<String, int>> contagemPorLocal,
  }) {
    final ultimaDataA = ultimaDataEscaladaPorVoluntario[a.texto];
    final ultimaDataB = ultimaDataEscaladaPorVoluntario[b.texto];

    // Evita intervalo curto de até uma data intermediária sem escala.
    // Exemplo: 06/12 -> 09/12 (não escalado) -> 11/12. Nesse caso, a
    // distância na sequência de datas é 2, e outro candidato com descanso
    // maior deve ter preferência. Nunca é um bloqueio absoluto.
    final distanciaA = ultimaDataA == null
        ? 9999
        : indiceDataAtual - ultimaDataA;
    final distanciaB = ultimaDataB == null
        ? 9999
        : indiceDataAtual - ultimaDataB;
    final aEmIntervaloCurto = ultimaDataA != null && distanciaA <= 2;
    final bEmIntervaloCurto = ultimaDataB != null && distanciaB <= 2;

    if (aEmIntervaloCurto != bEmIntervaloCurto) {
      return aEmIntervaloCurto ? 1 : -1;
    }
    if (aEmIntervaloCurto && bEmIntervaloCurto &&
        distanciaA != distanciaB) {
      // Entre dois candidatos com descanso curto, escolhe quem está há
      // mais datas sem trabalhar.
      return distanciaB.compareTo(distanciaA);
    }

    final usosLocalA = contagemPorLocal[a.texto]?[nomeLocal] ?? 0;
    final usosLocalB = contagemPorLocal[b.texto]?[nomeLocal] ?? 0;
    if (usosLocalA != usosLocalB) {
      return usosLocalA.compareTo(usosLocalB);
    }

    final diasA = contagemDiasEscalados[a.texto] ?? 0;
    final diasB = contagemDiasEscalados[b.texto] ?? 0;
    if (diasA != diasB) {
      return diasA.compareTo(diasB);
    }

    final funcoesA = contagemGeralEscalas[a.texto] ?? 0;
    final funcoesB = contagemGeralEscalas[b.texto] ?? 0;
    return funcoesA.compareTo(funcoesB);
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

      final estaEmOrigemProibida = locaisOrigemProibidos.any((proibido) {
        return locaisJaEscalados.any(
              (jaEscalado) => _normalizar(jaEscalado) == _normalizar(proibido),
        );
      });
      if (estaEmOrigemProibida) return false;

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
        return false;
      }

      if (!_respeitaLimiteMensal(
        voluntario: vol,
        mes: mesAtual,
        dia: diaAtual,
        datasEscaladasPorMes: datasEscaladasPorVoluntarioPorMes,
      )) {
        return false;
      }

      return _voluntarioPodeTrabalharNoDia(vol, diaSemanaAtual, local);
    }).toList();

    List<CheckBoxModeloVoluntario> elegiveisHoje;
    var selecionandoPlanoBFallback = false;
    if (ehLocalFazerEntrevista) {
      // REGRA ESPECIAL DA ENTREVISTA:
      // A pessoa que conduz a entrevista pode vir do conjunto geral de
      // voluntários, não apenas das origens citadas pela observação do local.
      // Prioridade: (1) voluntário livre; (2) alguém já escalado fora da
      // reserva, com apenas uma função; (3) alguém da reserva, também com
      // apenas uma função. Os filtros anteriores já preservaram disponibilidade,
      // bloqueio de PDF, limite mensal, máximo de duas funções e conflito com a gravação.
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
        debugPrint(
          '[ESCALA][ENTREVISTA][PRIORIDADE] "$nomeLocal": não há voluntários '
              'livres elegíveis. Serão considerados voluntários já escalados '
              'fora da reserva: ${elegiveisHoje.map((v) => v.texto).toList()}.',
        );
      } else if (jaEscaladosNaReserva.isNotEmpty) {
        elegiveisHoje = jaEscaladosNaReserva;
        debugPrint(
          '[ESCALA][ENTREVISTA][RESERVA] "$nomeLocal": não há voluntários '
              'livres nem elegíveis fora da reserva. A reserva será utilizada: '
              '${elegiveisHoje.map((v) => v.texto).toList()}.',
        );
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
          final reservaJaUsadaNesteLocal = listaVoluntarios.any((vol) {
            final locaisDaPessoa =
                locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
            return locaisDaPessoa.any(
                  (nome) => _normalizar(nome) == _normalizar(nomeLocal),
            ) &&
                locaisDaPessoa.any(_ehLocalReserva);
          });
          elegiveisHoje.sort((a, b) {
            final locaisA =
                locaisEscaladosPorVoluntario[a.texto] ?? const <String>{};
            final locaisB =
                locaisEscaladosPorVoluntario[b.texto] ?? const <String>{};
            final aReserva = locaisA.any(_ehLocalReserva);
            final bReserva = locaisB.any(_ehLocalReserva);
            if (!reservaJaUsadaNesteLocal) {
              if (aReserva && !bReserva) return -1;
              if (!aReserva && bReserva) return 1;
            } else {
              if (!aReserva && bReserva) return -1;
              if (aReserva && !bReserva) return 1;
            }
            final qtdA = contagemGeralEscalas[a.texto] ?? 0;
            final qtdB = contagemGeralEscalas[b.texto] ?? 0;
            return qtdA.compareTo(qtdB);
          });
          debugPrint(
            '[ESCALA][RESERVA][PLANO B] "$nomeLocal": sem voluntários livres. '
                'Candidatos já escalados=${elegiveisHoje.map((v) => v.texto).toList()}.',
          );
        }
      } else {
        elegiveisHoje = <CheckBoxModeloVoluntario>[];
      }
    }

    // A memória histórica não remove nem adia candidatos para locais futuros.
    // Ela é usada apenas como critério de preferência na seleção abaixo.
    // Assim, nunca transforma uma vaga preenchível em "Sem voluntário".

    if (elegiveisHoje.isEmpty) {
      return "Sem voluntário";
    }

    // No plano B, preservar rigorosamente a ordem de contingência:
    // primeiro alguém marcado como RESERVA e, para a vaga seguinte,
    // alguém que já esteja em outro local. O limite mensal já foi validado
    // em candidatosValidos; reutilização na mesma data não cria nova data.
    if (selecionandoPlanoBFallback) {
      elegiveisHoje.sort((a, b) {
        final locaisA = locaisEscaladosPorVoluntario[a.texto] ?? const <String>{};
        final locaisB = locaisEscaladosPorVoluntario[b.texto] ?? const <String>{};
        final aReserva = locaisA.any(_ehLocalReserva);
        final bReserva = locaisB.any(_ehLocalReserva);
        if (aReserva && !bReserva) return -1;
        if (!aReserva && bReserva) return 1;
        return _compararPrioridadeDistribuicao(
          a: a,
          b: b,
          nomeLocal: nomeLocal,
          indiceDataAtual: indiceDataAtual,
          ultimaDataEscaladaPorVoluntario: ultimaDataEscaladaPorVoluntario,
          contagemDiasEscalados: contagemDiasEscalados,
          contagemGeralEscalas: contagemGeralEscalas,
          contagemPorLocal: contagemPorLocal,
        );
      });
      return elegiveisHoje.first.texto;
    }

    // Voluntários com limite mensal que ainda não foram escalados neste mês
    // ganham prioridade no início de cada novo mês. Isso evita que a contagem
    // global do período os deixe esquecidos nos meses seguintes.
    final aindaNaoEscaladosNesteMes =
    elegiveisHoje.where((vol) {
      final limite = _regrasObservacoesIA[vol.texto]?.maximoEscalasPorMes;
      if (limite == null || mesAtual.isEmpty || diaAtual.isEmpty) {
        return false;
      }
      final datasDoMes =
          datasEscaladasPorVoluntarioPorMes[vol.texto]?[mesAtual] ??
              const <String>{};
      return !datasDoMes.contains(diaAtual) && datasDoMes.length < limite;
    }).toList();

    if (aindaNaoEscaladosNesteMes.isNotEmpty) {
      aindaNaoEscaladosNesteMes.sort((a, b) =>
          _compararPrioridadeDistribuicao(
            a: a,
            b: b,
            nomeLocal: nomeLocal,
            indiceDataAtual: indiceDataAtual,
            ultimaDataEscaladaPorVoluntario: ultimaDataEscaladaPorVoluntario,
            contagemDiasEscalados: contagemDiasEscalados,
            contagemGeralEscalas: contagemGeralEscalas,
            contagemPorLocal: contagemPorLocal,
          ));
      final escolhidoMensal = aindaNaoEscaladosNesteMes.first;
      debugPrint(
        '[ESCALA][FREQUÊNCIA] Priorizando ${escolhidoMensal.texto}: '
            'limite mensal de ${_regrasObservacoesIA[escolhidoMensal.texto]!.maximoEscalasPorMes} '
            'data(s), ainda não escalado em $mesAtual.',
      );
      return escolhidoMensal.texto;
    }

    // Corrige o efeito de "prender" uma pessoa em um único local:
    // antes de escolher alguém completamente novo, prioriza candidatos que
    // já apareceram em apenas 1 ou 2 locais diferentes e ainda não trabalharam
    // no local atual. Assim, quem ficou restrito às ofertas/entradas/púlpito
    // recebe oportunidade real de atuar em outro local compatível.
    final candidatosParaDiversificar = elegiveisHoje.where((vol) {
      final historico = contagemPorLocal[vol.texto] ?? const <String, int>{};
      final locaisDistintos = historico.values.where((qtd) => qtd > 0).length;
      final vezesNesteLocal = historico[nomeLocal] ?? 0;
      final ultimaData = ultimaDataEscaladaPorVoluntario[vol.texto];
      final possuiDescansoMinimo =
          ultimaData == null || (indiceDataAtual - ultimaData) > 2;
      return locaisDistintos > 0 &&
          locaisDistintos <= 2 &&
          vezesNesteLocal == 0 &&
          possuiDescansoMinimo;
    }).toList();

    if (candidatosParaDiversificar.isNotEmpty) {
      candidatosParaDiversificar.sort((a, b) {
        final historicoA =
            contagemPorLocal[a.texto] ?? const <String, int>{};
        final historicoB =
            contagemPorLocal[b.texto] ?? const <String, int>{};
        final locaisA = historicoA.values.where((qtd) => qtd > 0).length;
        final locaisB = historicoB.values.where((qtd) => qtd > 0).length;
        if (locaisA != locaisB) {
          return locaisA.compareTo(locaisB);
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
        );
      });

      final escolhidoParaDiversificar = candidatosParaDiversificar.first;
      final locaisAnteriores = (contagemPorLocal[
      escolhidoParaDiversificar.texto] ??
          const <String, int>{})
          .entries
          .where((item) => item.value > 0)
          .map((item) => item.key)
          .toList();
      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][DIVERSIFICAÇÃO DE LOCAL] '
            '${escolhidoParaDiversificar.texto} será priorizado em "$nomeLocal". '
            'Até agora atuou somente em $locaisAnteriores; há uma oportunidade '
            'compatível para ampliar a variedade de funções.',
      );
      return escolhidoParaDiversificar.texto;
    }

    List<CheckBoxModeloVoluntario> nuncaEscalados =
    elegiveisHoje
        .where((vol) => (contagemGeralEscalas[vol.texto] ?? 0) == 0)
        .toList();

    if (nuncaEscalados.isNotEmpty) {
      nuncaEscalados.sort((a, b) {
        final aLimiteMensal =
            _regrasObservacoesIA[a.texto]?.maximoEscalasPorMes != null;
        final bLimiteMensal =
            _regrasObservacoesIA[b.texto]?.maximoEscalasPorMes != null;
        if (aLimiteMensal && !bLimiteMensal) return -1;
        if (!aLimiteMensal && bLimiteMensal) return 1;

        final aLocalExclusivo = _temRestricaoLocalExclusivo(a);
        final bLocalExclusivo = _temRestricaoLocalExclusivo(b);
        if (aLocalExclusivo && !bLocalExclusivo) return -1;
        if (!aLocalExclusivo && bLocalExclusivo) return 1;

        final aRestricaoDia = !_isDisponivelTodosOsDias(a);
        final bRestricaoDia = !_isDisponivelTodosOsDias(b);
        if (aRestricaoDia && !bRestricaoDia) return -1;
        if (!aRestricaoDia && bRestricaoDia) return 1;

        return _compararPrioridadeDistribuicao(
          a: a,
          b: b,
          nomeLocal: nomeLocal,
          indiceDataAtual: indiceDataAtual,
          ultimaDataEscaladaPorVoluntario: ultimaDataEscaladaPorVoluntario,
          contagemDiasEscalados: contagemDiasEscalados,
          contagemGeralEscalas: contagemGeralEscalas,
          contagemPorLocal: contagemPorLocal,
        );
      });
      return nuncaEscalados.first.texto;
    }

    final haviaAlternativaComDescanso = elegiveisHoje.any((vol) {
      final ultima = ultimaDataEscaladaPorVoluntario[vol.texto];
      return ultima == null || (indiceDataAtual - ultima) > 2;
    });

    elegiveisHoje.sort((a, b) => _compararPrioridadeDistribuicao(
      a: a,
      b: b,
      nomeLocal: nomeLocal,
      indiceDataAtual: indiceDataAtual,
      ultimaDataEscaladaPorVoluntario: ultimaDataEscaladaPorVoluntario,
      contagemDiasEscalados: contagemDiasEscalados,
      contagemGeralEscalas: contagemGeralEscalas,
      contagemPorLocal: contagemPorLocal,
    ));

    final escolhido = elegiveisHoje.first;
    final ultimaDataEscolhido =
    ultimaDataEscaladaPorVoluntario[escolhido.texto];
    final distanciaEscolhido = ultimaDataEscolhido == null
        ? null
        : indiceDataAtual - ultimaDataEscolhido;
    if (!haviaAlternativaComDescanso &&
        distanciaEscolhido != null &&
        distanciaEscolhido <= 2) {
      debugPrint(
        '[ESCALA][DISTRIBUIÇÃO][INTERVALO CURTO INEVITÁVEL] '
            '${escolhido.texto} será escalado novamente em "$nomeLocal" porque '
            'todos os candidatos elegíveis trabalharam em uma das duas datas '
            'anteriores da escala. As restrições obrigatórias foram mantidas.',
      );
    }

    debugPrint(
      '[ESCALA][DISTRIBUIÇÃO][EQUILÍBRIO] ${escolhido.texto} escolhido para '
          '"$nomeLocal": datas trabalhadas no período=${contagemDiasEscalados[escolhido.texto] ?? 0}, '
          'vezes neste local=${contagemPorLocal[escolhido.texto]?[nomeLocal] ?? 0}, '
          'funções no período=${contagemGeralEscalas[escolhido.texto] ?? 0}, '
          'distância desde a última escala=${distanciaEscolhido ?? 'nunca escalado'}.',
    );
    return escolhido.texto;
  }

  bool _voluntarioPodeTrabalharNoDia(
      CheckBoxModeloVoluntario vol,
      String diaSemanaAtual,
      CheckBoxModeloLocalTrabalho local,
      ) {
    String diasPermitidos = _normalizar(vol.diasDisponiveis);
    String obsVoluntario = _normalizar(vol.observacao);
    String categoriaVol = _normalizar(vol.categoriaVoluntario);
    String diaLimpo = _normalizar(diaSemanaAtual);
    String localLimpo = _normalizar(local.nome);
    String diaIdentificado = _identificarDiaChave(diaLimpo);

    if (!_isDisponivelTodosOsDias(vol)) {
      if (diaIdentificado.isEmpty ||
          !diasPermitidos.contains(diaIdentificado)) {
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
        return false;
      }

      if (regraIA.turnosProibidos.any(
            (t) => _normalizar(t).contains('primeiro'),
      ) &&
          ehPrimeiroHorario) {
        return false;
      }

      if (regraIA.turnosProibidos.any(
            (t) => _normalizar(t).contains('segundo'),
      ) &&
          ehSegundoHorario) {
        return false;
      }

      if (regraIA.locaisProibidos.any((l) => _normalizar(l) == localLimpo)) {
        return false;
      }

      if (regraIA.locaisExclusivos.isNotEmpty) {
        bool permitidoNaIA = regraIA.locaisExclusivos.any(
              (l) => _normalizar(l) == localLimpo,
        );
        if (!permitidoNaIA) {
          return false;
        }
      }

      return true;
    }

    String textoPerfil = "$obsVoluntario $categoriaVol";
    if (textoPerfil.contains('nao') ||
        textoPerfil.contains('exceto') ||
        textoPerfil.contains('fora') ||
        textoPerfil.contains('nunca') ||
        textoPerfil.contains('folga')) {
      if (diaIdentificado.isNotEmpty && textoPerfil.contains(diaIdentificado)) {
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

    if (restricaoNaoPrimeiro && ehPrimeiroHorario) return false;
    if (restricaoNaoSegundo && ehSegundoHorario) return false;
    if (restricaoSomentePrimeiro && !ehPrimeiroHorario) return false;
    if (restricaoSomenteSegundo && !ehSegundoHorario) return false;

    if (textoPerfil.contains('nao') ||
        textoPerfil.contains('exceto') ||
        textoPerfil.contains('fora') ||
        textoPerfil.contains('nunca')) {
      List<String> palavrasLocal = localLimpo.split(RegExp(r'\s+'));
      for (String palavra in palavrasLocal) {
        if (palavra.length > 2 && textoPerfil.contains(palavra)) {
          return false;
        }
      }
    }

    if (_temRestricaoLocalExclusivo(vol)) {
      bool bateuComLocalAtual = false;

      List<String> palavrasLocalAtual =
      localLimpo.split(RegExp(r'\s+')).where((p) => p.length > 2).toList();

      for (String palavra in palavrasLocalAtual) {
        if (textoPerfil.contains(palavra)) {
          bateuComLocalAtual = true;
          break;
        }
      }

      if (!bateuComLocalAtual) {
        if ((localLimpo.contains('oferta') ||
            localLimpo.contains('recolher')) &&
            (textoPerfil.contains('oferta') ||
                textoPerfil.contains('recolher'))) {
          bateuComLocalAtual = true;
        } else if (localLimpo.contains('sentinela') &&
            textoPerfil.contains('sentinela')) {
          bateuComLocalAtual = true;
        } else if (localLimpo.contains('portaria') &&
            textoPerfil.contains('portaria')) {
          bateuComLocalAtual = true;
        } else if (localLimpo.contains('altar') &&
            textoPerfil.contains('altar')) {
          bateuComLocalAtual = true;
        }
      }

      if (!bateuComLocalAtual) {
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
