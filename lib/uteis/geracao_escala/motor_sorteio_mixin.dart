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

    // Datas únicas por voluntário e mês. Uma reutilização autorizada em outro
    // local na mesma data continua contando como uma única escala mensal.
    final Map<String, Map<String, Set<String>>>
    datasEscaladasPorVoluntarioPorMes = {};

    // Memória temporária da última data em que cada voluntário foi escalado.
    // Guarda todos os locais em que atuou naquela data, para evitar que um
    // voluntário com disponibilidade restrita caia sempre na mesma função.
    // A memória existe somente durante esta geração e é atualizada ao fim
    // de cada data, nunca entre vagas do mesmo dia.
    final Map<String, Set<String>> ultimosLocaisPorVoluntario = {};

    await _atualizarEtapaCarregamento('Organizando a ordem dos locais...');
    final locaisEmOrdem = _ordenarLocaisPorDependencia(
      locaisSorteioVoluntarios,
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
      for (
      int indiceLocal = 0;
      indiceLocal < locaisEmOrdem.length;
      indiceLocal++
      ) {
        final local = locaisEmOrdem[indiceLocal];
        // Só considera como alternativa um local que ainda será processado
        // nesta data. Assim, o voluntário não é retirado de uma vaga já
        // preenchida anteriormente no mesmo dia.
        final locaisRestantesNoDia =
        locaisEmOrdem.skip(indiceLocal + 1).toList();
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
            mesAtual: mesAtual,
            diaAtual: diaAtual,
            datasEscaladasPorVoluntarioPorMes:
            datasEscaladasPorVoluntarioPorMes,
            ultimosLocaisPorVoluntario: ultimosLocaisPorVoluntario,
            locaisRestantesNoDia: locaisRestantesNoDia,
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

      // Atualiza a memória somente depois de terminar todas as funções
      // desta data. Na próxima data elegível, o mesmo voluntário será
      // direcionado preferencialmente a outro local. Depois de atuar nesse
      // novo local, a referência anterior é substituída; assim, a repetição
      // volta a ser permitida na ocorrência seguinte.
      for (final entry in locaisEscaladosPorVoluntario.entries) {
        final chaveVoluntario = _normalizar(entry.key);
        if (chaveVoluntario.isNotEmpty && entry.value.isNotEmpty) {
          ultimosLocaisPorVoluntario[chaveVoluntario] =
          Set<String>.from(entry.value);
        }
      }

      escalaSorteada.add(linha);
    }

    await _atualizarEtapaCarregamento(
      'Sorteio concluído. Salvando a escala...',
    );
    await chamarCadastroItens();
  }

  /// Verifica se o voluntário restrito pode ser aproveitado em outro local
  /// ainda não processado nesta mesma data, respeitando disponibilidade,
  /// observações, dependências, PDF, limite mensal e conflitos de entrevista.
  bool _possuiOutroLocalElegivelNoDia({
    required CheckBoxModeloVoluntario voluntario,
    required List<CheckBoxModeloLocalTrabalho> locaisRestantesNoDia,
    required String diaSemanaAtual,
    required String mesAtual,
    required String diaAtual,
    required Map<String, Set<String>> locaisEscaladosPorVoluntario,
    required Map<String, Map<String, Set<String>>>
    datasEscaladasPorVoluntarioPorMes,
  }) {
    final locaisJaEscalados =
        locaisEscaladosPorVoluntario[voluntario.texto] ?? const <String>{};

    if (locaisJaEscalados.length >= 2) return false;

    final diaIdentificado = _identificarDiaChave(diaSemanaAtual);

    for (final outroLocal in locaisRestantesNoDia) {
      final nomeOutroLocalNormalizado = _normalizar(outroLocal.nome);

      if (locaisJaEscalados.any(
            (nome) => _normalizar(nome) == nomeOutroLocalNormalizado,
      )) {
        continue;
      }

      if (_extrairVagasLocal(outroLocal) <= 0) continue;

      final abertoNoDia = _localPermiteDiaETurno(
        local: outroLocal,
        diaIdentificado: diaIdentificado,
        ehPrimeiroHorario: _localEhPrimeiroHorario(outroLocal.nome),
        ehSegundoHorario: _localEhSegundoHorario(outroLocal.nome),
      );
      if (!abertoNoDia) continue;

      if (!_voluntarioPodeTrabalharNoDia(
        voluntario,
        diaSemanaAtual,
        outroLocal,
      )) {
        continue;
      }

      if (_voluntarioJaEstaEmEscalaPdf(voluntario.texto, diaAtual)) {
        continue;
      }

      if (!_respeitaLimiteMensal(
        voluntario: voluntario,
        mes: mesAtual,
        dia: diaAtual,
        datasEscaladasPorMes: datasEscaladasPorVoluntarioPorMes,
      )) {
        continue;
      }

      final regraOutroLocal = _regrasLocaisIA[outroLocal.nome];
      final origensProibidas =
          regraOutroLocal?.locaisOrigemProibidos ?? const <String>[];
      final temOrigemProibida = origensProibidas.any(
            (proibido) => locaisJaEscalados.any(
              (jaEscalado) => _normalizar(jaEscalado) == _normalizar(proibido),
        ),
      );
      if (temOrigemProibida) continue;

      if (_conflitaComOutraFuncaoDeEntrevista(
        localDestino: outroLocal.nome,
        locaisJaEscalados: locaisJaEscalados,
      )) {
        continue;
      }

      final origensPermitidas =
          regraOutroLocal?.locaisOrigemPermitidos ?? const <String>[];
      final ehFazerEntrevista =
          _tipoFuncaoEntrevista(outroLocal.nome) == 'fazer_entrevista';

      // Dependências rígidas continuam sendo respeitadas. A entrevista é
      // exceção: suas origens são preferência, e não exigência.
      if (!ehFazerEntrevista && origensPermitidas.isNotEmpty) {
        final possuiOrigem = origensPermitidas.any(
              (origem) => locaisJaEscalados.any(
                (jaEscalado) => _normalizar(jaEscalado) == _normalizar(origem),
          ),
        );
        if (!possuiOrigem) continue;
      }

      return true;
    }

    return false;
  }

  String _escolherVoluntarioEquilibrado({
    required List<CheckBoxModeloVoluntario> listaVoluntarios,
    required String diaSemanaAtual,
    required CheckBoxModeloLocalTrabalho local,
    required Map<String, Set<String>> locaisEscaladosPorVoluntario,
    required Map<String, int> contagemGeralEscalas,
    required Map<String, Map<String, int>> contagemPorLocal,
    required String mesAtual,
    required String diaAtual,
    required Map<String, Map<String, Set<String>>>
    datasEscaladasPorVoluntarioPorMes,
    required Map<String, Set<String>> ultimosLocaisPorVoluntario,
    required List<CheckBoxModeloLocalTrabalho> locaisRestantesNoDia,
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

    // Evita repetir o mesmo local em ocorrências consecutivas para quem
    // possui disponibilidade limitada (por exemplo, somente aos domingos).
    // A regra é uma preferência: só afasta o candidato desta vaga quando
    // existe outro local compatível que ainda será sorteado nesta data.
    if (elegiveisHoje.isNotEmpty && locaisRestantesNoDia.isNotEmpty) {
      final tamanhoOriginal = elegiveisHoje.length;
      final candidatosComRotacao = elegiveisHoje.where((vol) {
        if (_isDisponivelTodosOsDias(vol)) return true;

        final locaisAnteriores =
            ultimosLocaisPorVoluntario[_normalizar(vol.texto)] ??
                const <String>{};
        final repetiriaLocal = locaisAnteriores.any(
              (localAnterior) => _normalizar(localAnterior) == _normalizar(nomeLocal),
        );

        if (!repetiriaLocal) return true;

        // Se ele já recebeu nesta data uma função em um local diferente dos
        // locais da última data, a alternância já aconteceu. Não o devolve
        // depois para o local antigo como uma segunda função no mesmo dia.
        final locaisJaHoje =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        final jaAlternouNestaData = locaisJaHoje.any(
              (localHoje) => !locaisAnteriores.any(
                (localAnterior) =>
            _normalizar(localAnterior) == _normalizar(localHoje),
          ),
        );
        if (jaAlternouNestaData) {
          debugPrint(
            '[ESCALA][DISTRIBUIÇÃO][ALTERNÂNCIA] ${vol.texto} já foi '
                'direcionado a outro local nesta data ($locaisJaHoje); não será '
                'repetido em "$nomeLocal".',
          );
          return false;
        }

        final possuiAlternativa = _possuiOutroLocalElegivelNoDia(
          voluntario: vol,
          locaisRestantesNoDia: locaisRestantesNoDia,
          diaSemanaAtual: diaSemanaAtual,
          mesAtual: mesAtual,
          diaAtual: diaAtual,
          locaisEscaladosPorVoluntario: locaisEscaladosPorVoluntario,
          datasEscaladasPorVoluntarioPorMes:
          datasEscaladasPorVoluntarioPorMes,
        );

        if (possuiAlternativa) {
          debugPrint(
            '[ESCALA][DISTRIBUIÇÃO][ALTERNÂNCIA] ${vol.texto} não será '
                'repetido em "$nomeLocal" nesta ocorrência, pois já atuou nesse '
                'local na última data e possui outra opção compatível. '
                'Locais anteriores: $locaisAnteriores.',
          );
          return false;
        }

        debugPrint(
          '[ESCALA][DISTRIBUIÇÃO][REPETIÇÃO PERMITIDA] ${vol.texto} '
              'poderá permanecer em "$nomeLocal": não há outro local elegível '
              'disponível nesta data.',
        );
        return true;
      }).toList();

      elegiveisHoje = candidatosComRotacao;
      if (elegiveisHoje.isEmpty && tamanhoOriginal > 0) {
        debugPrint(
          '[ESCALA][DISTRIBUIÇÃO][FALLBACK] Todos os candidatos desta vaga '
              'foram direcionados a outros locais compatíveis. O sorteio tentará '
              'aproveitá-los nos locais seguintes desta mesma data.',
        );
      }
    }

    if (elegiveisHoje.isEmpty) {
      return "Sem voluntário";
    }

    // No plano B, preservar rigorosamente a ordem de contingência:
    // primeiro alguém marcado como RESERVA e, para a vaga seguinte,
    // alguém que já esteja em outro local. O limite mensal já foi validado
    // em candidatosValidos; reutilização na mesma data não cria nova data.
    if (selecionandoPlanoBFallback) {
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
      aindaNaoEscaladosNesteMes.sort((a, b) {
        final qtdA = contagemGeralEscalas[a.texto] ?? 0;
        final qtdB = contagemGeralEscalas[b.texto] ?? 0;
        if (qtdA != qtdB) return qtdA.compareTo(qtdB);
        final localA = contagemPorLocal[a.texto]?[nomeLocal] ?? 0;
        final localB = contagemPorLocal[b.texto]?[nomeLocal] ?? 0;
        return localA.compareTo(localB);
      });
      final escolhidoMensal = aindaNaoEscaladosNesteMes.first;
      debugPrint(
        '[ESCALA][FREQUÊNCIA] Priorizando ${escolhidoMensal.texto}: '
            'limite mensal de ${_regrasObservacoesIA[escolhidoMensal.texto]!.maximoEscalasPorMes} '
            'data(s), ainda não escalado em $mesAtual.',
      );
      return escolhidoMensal.texto;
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

        bool aLocalExclusivo = _temRestricaoLocalExclusivo(a);
        bool bLocalExclusivo = _temRestricaoLocalExclusivo(b);
        if (aLocalExclusivo && !bLocalExclusivo) return -1;
        if (!aLocalExclusivo && bLocalExclusivo) return 1;

        bool aRestricaoDia = !_isDisponivelTodosOsDias(a);
        bool bRestricaoDia = !_isDisponivelTodosOsDias(b);
        if (aRestricaoDia && !bRestricaoDia) return -1;
        if (!aRestricaoDia && bRestricaoDia) return 1;

        return 0;
      });
      return nuncaEscalados.first.texto;
    }

    elegiveisHoje.sort((a, b) {
      int qtdGeralA = contagemGeralEscalas[a.texto] ?? 0;
      int qtdGeralB = contagemGeralEscalas[b.texto] ?? 0;

      if (qtdGeralA != qtdGeralB) {
        return qtdGeralA.compareTo(qtdGeralB);
      }

      int qtdLocalA = contagemPorLocal[a.texto]?[nomeLocal] ?? 0;
      int qtdLocalB = contagemPorLocal[b.texto]?[nomeLocal] ?? 0;
      if (qtdLocalA != qtdLocalB) {
        return qtdLocalA.compareTo(qtdLocalB);
      }

      bool aRestrito =
          _temRestricaoLocalExclusivo(a) || !_isDisponivelTodosOsDias(a);
      bool bRestrito =
          _temRestricaoLocalExclusivo(b) || !_isDisponivelTodosOsDias(b);
      if (aRestrito && !bRestrito) return -1;
      if (!aRestrito && bRestrito) return 1;

      return 0;
    });

    return elegiveisHoje.first.texto;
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
