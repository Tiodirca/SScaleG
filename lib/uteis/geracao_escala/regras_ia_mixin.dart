part of '../../telas/geracao_escalas/tela_gerar_escala.dart';

mixin _RegrasIAMixin on _TelaComRegrasLogicas {
  Future<Map<String, _RegraObservacaoIA>> _interpretarObservacoesComGemini(
      List<CheckBoxModeloVoluntario> voluntarios,
      List<CheckBoxModeloLocalTrabalho> locais,
      ) async {
    await _atualizarEtapaCarregamento(
      'Validando observações dos voluntários...',
    );
    final Map<String, _RegraObservacaoIA> mapaRegras = {};
    final temChaveGemini = _geminiApiKey.trim().isNotEmpty;

    if (!temChaveGemini) {
      debugPrint(
        '[GEMINI] Sem chave configurada. As observações dos voluntários serão analisadas localmente.',
      );
    }

    for (final vol in voluntarios.where(
          (v) => !_textoPossuiObservacaoUtil(v.observacao),
    )) {
      debugPrint(
        '[GEMINI] VOLUNTÁRIO IGNORADO (sem observação útil): ${vol.texto} | Observação: "${vol.observacao}"',
      );
    }

    final nomesLocais = locais.map((l) => l.nome).toList();
    final voluntariosComObs =
    voluntarios
        .where((v) => _textoPossuiObservacaoUtil(v.observacao))
        .toList();

    if (temChaveGemini && voluntariosComObs.isEmpty) {
      _adicionarAvisoGemini(
        'O Gemini não será consultado para os voluntários: nenhum deles possui '
            'uma observação útil cadastrada. Essa etapa será ignorada.',
      );
      await _atualizarEtapaCarregamento(
        'Nenhuma observação útil de voluntário. Pulando consulta ao Gemini...',
      );
    }

    for (int indice = 0; indice < voluntariosComObs.length; indice++) {
      final vol = voluntariosComObs[indice];
      if (temChaveGemini) {
        await _atualizarEtapaCarregamento(
          'Consultando o Gemini: voluntário ${indice + 1} de '
              '${voluntariosComObs.length} — ${vol.texto}...',
        );
      } else {
        await _atualizarEtapaCarregamento(
          'Interpretando observação localmente: voluntário '
              '${indice + 1} de ${voluntariosComObs.length} — ${vol.texto}...',
        );
      }
      try {
        final prompt = '''
Analise a observação de um voluntário para escala de trabalho e retorne APENAS um JSON válido.
Locais cadastrados disponíveis: ${jsonEncode(nomesLocais)}
Observação original do voluntário: "${vol.observacao.trim()}"
Dias de disponibilidade cadastrados: "${vol.diasDisponiveis}"
Categoria/perfil cadastrado: "${vol.categoriaVoluntario}"

IMPORTANTE:
- As regras de frequência mensal e turno devem ser extraídas da observação original. Use os dias e a categoria apenas como contexto; não invente restrições que não estejam escritas.
- A observação pode estar no formato snake_case. Interprete cada "_" como espaço.
- A categoria/perfil é apenas contexto. Nunca transforme o nome da categoria em restrição pessoal.
- Não invente nomes de locais. Quando citar um local, use exatamente um dos nomes cadastrados.
- Relacione cada proibição ao local mencionado na mesma frase/cláusula; não espalhe uma negação para outros locais citados em outra cláusula.
- Diferencie uma preferência de uma proibição. Só marque restrições quando o texto indicar que a pessoa não pode ou não deve ser escalada naquela condição.

Regras para preencher o JSON:
- "locaisExclusivos": lista com APENAS nomes exatos dos locais cadastrados quando a pessoa só pode atuar naquele(s) local(is). Caso contrário, []. Exemplo: "somente nas ofertas" e existir o local "recolher_oferta" => ["recolher_oferta"].
- "locaisProibidos": lista com APENAS nomes exatos dos locais cadastrados que a pessoa não pode fazer. Caso contrário, [].
- "diasProibidos": compromissos recorrentes que impeçam a presença, como "faz curso na sexta", "tem aula quarta" ou "estuda aos domingos", devem gerar o respectivo dia. Ex.: "faz_curso_na_sexta" => ["sexta"].
- "turnosProibidos": lista com "primeiro" ou "segundo" que a pessoa NÃO pode cumprir. Não transforme "preferencialmente no segundo" ou "se possível no segundo" em exclusividade. Se disser "não somente no segundo", não marque exclusividade. Exemplos obrigatórios: "somente no segundo horário" => ["primeiro"]; "devem ser somente escalados no segundo horário" => ["primeiro"]; "apenas segundo turno" => ["primeiro"]; "somente no primeiro horário" => ["segundo"]. Se a observação disser "não pode no primeiro", retorne ["primeiro"].
- "maximoEscalasPorMes": número máximo de DATAS distintas em que a pessoa pode ser escalada em cada mês. Exemplos: "uma vez por mês", "uma vez no mês", "uma vez ao mês", "uma escala mensal" ou "mensalmente" => 1; "duas vezes por mês" ou "2 vezes no mês" => 2; "3 vezes por mês" => 3. Se não houver limite mensal explícito, null.
- Interprete "uma vez por mês" como no máximo uma data diferente em cada mês. Duas funções no mesmo dia contam como uma única data mensal.
- Não confunda "pelo menos uma vez por mês" com limite máximo; nesse caso retorne null.
- Não ignore restrições de horário ou frequência por parecerem detalhes secundários. Se houver mais de uma regra na observação, extraia TODAS.
Retorne exatamente estas chaves: locaisExclusivos, locaisProibidos, diasProibidos, turnosProibidos, maximoEscalasPorMes.
''';

        _debugGemini('OBSERVAÇÃO DO VOLUNTÁRIO ANALISADA', {
          'voluntario': vol.texto,
          'observacaoOriginal': vol.observacao,
          'locaisDisponiveis': nomesLocais,
          'promptEnviado':
          temChaveGemini
              ? prompt
              : 'Gemini sem chave; será usado fallback local.',
        });

        final parsedMap =
        temChaveGemini
            ? await _chamarGeminiJson(prompt, priorizarVelocidade: true)
            : null;
        _registrarConsultaGemini(parsedMap);
        final regraFallback = _interpretarVoluntarioLocalmente(vol, locais);
        final regraGemini =
        parsedMap == null ? null : _RegraObservacaoIA.fromJson(parsedMap);

        // Mantém as regras retornadas pelo Gemini e complementa campos vazios
        // com regras locais conservadoras, inclusive quando a API falha.
        final limitesMensais = <int>[
          if (regraGemini?.maximoEscalasPorMes != null)
            regraGemini!.maximoEscalasPorMes!,
          if (regraFallback.maximoEscalasPorMes != null)
            regraFallback.maximoEscalasPorMes!,
        ];
        // Se IA e parser local discordarem, prevalece o limite mais restritivo.
        final maximoEscalasPorMes =
        limitesMensais.isEmpty
            ? null
            : limitesMensais.reduce((a, b) => a < b ? a : b);

        final exclusividadeEhSomenteDeHorario =
            (_somentePrimeiroHorario(vol.observacao) ||
                _somenteSegundoHorario(vol.observacao)) &&
                RegExp(
                  r'\b(pode|podera|tambem pode)\b.{0,45}\b(nos demais locais|em outros locais|nos outros locais|demais locais)\b',
                ).hasMatch(_normalizar(vol.observacao));

        final regraConvertida = _RegraObservacaoIA(
          // Restrições de local são decididas pelo parser local determinístico,
          // que relaciona a proibição/exclusividade à mesma cláusula que cita
          // a atividade. A IA pode confundir a categoria (ex.: "Mídia") com o
          // alvo da observação (ex.: "não colocar na entrada"). Por segurança,
          // não usamos listas de locais inferidas pelo Gemini.
          locaisExclusivos:
          exclusividadeEhSomenteDeHorario
              ? const <String>[]
              : regraFallback.locaisExclusivos,
          locaisProibidos: regraFallback.locaisProibidos,
          diasProibidos:
          <String>{
            if (regraGemini != null) ...regraGemini.diasProibidos,
            ...regraFallback.diasProibidos,
          }.toList(),
          turnosProibidos:
          (_somenteSegundoHorario(vol.observacao) ||
              _somentePrimeiroHorario(vol.observacao))
              ? regraFallback.turnosProibidos
              : <String>{
            if (regraGemini != null) ...regraGemini.turnosProibidos,
            ...regraFallback.turnosProibidos,
          }.toList(),
          maximoEscalasPorMes: maximoEscalasPorMes,
        );

        if (_regraVoluntarioTemDados(regraConvertida)) {
          mapaRegras[vol.texto] = regraConvertida;
        }

        _debugGemini(
          parsedMap == null
              ? 'FALLBACK LOCAL - VOLUNTÁRIO: ${vol.texto}'
              : 'RESULTADO DO GEMINI + VALIDAÇÃO LOCAL - VOLUNTÁRIO: ${vol.texto}',
          {
            'jsonRetornadoPeloGemini': parsedMap,
            'regrasIdentificadasLocalmente': {
              'locaisExclusivos': regraFallback.locaisExclusivos,
              'locaisProibidos': regraFallback.locaisProibidos,
              'diasProibidos': regraFallback.diasProibidos,
              'turnosProibidos': regraFallback.turnosProibidos,
              'maximoEscalasPorMes': regraFallback.maximoEscalasPorMes,
            },
            'regrasRealmenteAplicadasNoSorteio': {
              'locaisExclusivos': regraConvertida.locaisExclusivos,
              'locaisProibidos': regraConvertida.locaisProibidos,
              'diasProibidos': regraConvertida.diasProibidos,
              'turnosProibidos': regraConvertida.turnosProibidos,
              'maximoEscalasPorMes': regraConvertida.maximoEscalasPorMes,
            },
            'origem':
            parsedMap == null
                ? 'fallback_local'
                : 'gemini_com_complemento_local',
          },
        );
      } catch (e, stackTrace) {
        debugPrint('[GEMINI] Erro ao interpretar voluntário ${vol.texto}: $e');
        debugPrintStack(stackTrace: stackTrace);
        final fallback = _interpretarVoluntarioLocalmente(vol, locais);
        if (_regraVoluntarioTemDados(fallback)) {
          mapaRegras[vol.texto] = fallback;
          _debugGemini('FALLBACK LOCAL APÓS EXCEÇÃO - ${vol.texto}', {
            'diasProibidos': fallback.diasProibidos,
            'locaisExclusivos': fallback.locaisExclusivos,
            'locaisProibidos': fallback.locaisProibidos,
            'turnosProibidos': fallback.turnosProibidos,
            'maximoEscalasPorMes': fallback.maximoEscalasPorMes,
          });
        }
      }
    }

    return mapaRegras;
  }

  Future<Map<String, _RegraLocalIA>> _interpretarLocaisComGemini(
      List<CheckBoxModeloLocalTrabalho> locais,
      ) async {
    await _atualizarEtapaCarregamento(
      'Validando observações dos locais de trabalho...',
    );
    final Map<String, _RegraLocalIA> mapaLocais = {};
    final temChaveGemini = _geminiApiKey.trim().isNotEmpty;
    final locaisComObs =
    locais.where((local) {
      final observacao =
      '${local.observacaoLocal} ${local.diasLocalObservacao}'.trim();
      return _textoPossuiObservacaoUtil(observacao);
    }).toList();
    int indiceLocal = 0;

    if (temChaveGemini && locaisComObs.isEmpty) {
      _adicionarAvisoGemini(
        'O Gemini não será consultado para os locais: nenhum local possui '
            'uma observação útil cadastrada. Essa etapa será ignorada.',
      );
      await _atualizarEtapaCarregamento(
        'Nenhuma observação útil nos locais. Pulando consulta ao Gemini...',
      );
    }

    if (!temChaveGemini) {
      debugPrint(
        '[GEMINI] Sem chave configurada. As observações dos locais serão analisadas localmente.',
      );
    }

    for (final local in locais) {
      final obsCompleta =
      '${local.observacaoLocal} ${local.diasLocalObservacao}'.trim();
      if (!_textoPossuiObservacaoUtil(obsCompleta)) {
        debugPrint(
          '[GEMINI] LOCAL IGNORADO (sem observação útil): ${local.nome} | Observação: "$obsCompleta"',
        );
        continue;
      }

      indiceLocal++;
      if (temChaveGemini) {
        await _atualizarEtapaCarregamento(
          'Consultando o Gemini: local $indiceLocal de '
              '${locaisComObs.length} — ${local.nome}...',
        );
      } else {
        await _atualizarEtapaCarregamento(
          'Interpretando observação localmente: local $indiceLocal de '
              '${locaisComObs.length} — ${local.nome}...',
        );
      }

      try {
        final catalogoLocais =
        locais
            .map(
              (item) => {
            'nome': item.nome,
            'observacao':
            '${item.observacaoLocal} ${item.diasLocalObservacao}'
                .trim(),
          },
        )
            .toList();

        final prompt = '''
Analise a observação de um local de trabalho em uma escala e retorne APENAS um JSON válido.
Nome do local de destino: "${local.nome}"
Observação original do local de destino: "$obsCompleta"
Catálogo completo dos locais (nome e observação): ${jsonEncode(catalogoLocais)}

IMPORTANTE:
- A observação pode estar no formato snake_case. Interprete cada "_" como espaço.
- "somente aos domingos" significa diasPermitidos=["domingo"].
- Não invente dias, turnos, vagas, requisitos ou nomes de locais.
- Use os nomes exatamente como aparecem no catálogo.
- Diferencie requisitos do perfil pessoal de dependência entre escalas do mesmo dia.

Regras para preencher o JSON:
- "vagas": número inteiro de pessoas necessárias quando for uma quantidade fixa (ex.: "precisa de 02 pessoas" => 2). Se a quantidade depender de uma condição, deixe null.
- "locaisCondicaoVagas": locais do catálogo cuja presença na lista de locais selecionados altera a quantidade de vagas. Ex.: "se um dos locais selecionados for recepção, escalar somente uma pessoa; caso contrário, 02 pessoas" => ["recepcao_01", "recepcao_02"].
- "vagasQuandoCondicaoAtendida": quantidade usada quando pelo menos um local de "locaisCondicaoVagas" estiver entre os locais selecionados. No exemplo da recepção, 1.
- "vagasQuandoCondicaoNaoAtendida": quantidade usada quando nenhum local de "locaisCondicaoVagas" estiver selecionado. No exemplo da recepção, 2.
- Se não houver condição de quantidade, use [] para "locaisCondicaoVagas" e null para as duas quantidades condicionais.
- IMPORTANTE: uma condição sobre quais locais foram selecionados NÃO significa reutilizar voluntários.
- "diasPermitidos": dias exclusivos de funcionamento (ex.: ["domingo"]). Se funcionar em qualquer dia da escala, [].
- "diasProibidos": dias em que o local não deve ser escalado.
- "turnosProibidos": "primeiro" ou "segundo" quando o local não se aplica àquele turno.
- "termosExigidosPerfil": requisitos claros de experiência, função ou vínculo que precisam constar no perfil/observação do voluntário. Caso contrário, [].
- "termosProibidosPerfil": termos no perfil que impedem a alocação. Caso contrário, [].
- "locaisOrigemPermitidos": use SOMENTE quando a observação exigir uma pessoa que já está atuando em outra atividade no mesmo dia. Exemplo: "escalar alguém que está gravando o culto" e existir "midia_culto" => ["midia_culto"].
- Não use "locaisOrigemPermitidos" para frases como "se recepção estiver selecionada, usar uma pessoa"; isso é apenas condição de quantidade de vagas.
- Se a observação não exigir explicitamente uma pessoa que já esteja em atividade em outro local, retorne [].
- Não coloque o próprio local de destino em "locaisOrigemPermitidos".
- "locaisOrigemProibidos": locais dos quais NÃO se deve escolher a pessoa. Ex.: "não colocar quem irá gravar a entrevista" e existir "midia_entrevista_gravacao" => ["midia_entrevista_gravacao"]. Essa exclusão tem prioridade sobre qualquer reutilização.
- "midia_fazer_entrevista" e "midia_entrevista_gravacao" acontecem simultaneamente e DEVEM ter pessoas diferentes. Nunca escale a mesma pessoa nas duas funções, independentemente da ordem do sorteio.
- "permiteReutilizacaoSeNecessario": true SOMENTE quando o texto autorizar explicitamente usar alguém já escalado em outro local como PLANO B por falta de voluntários livres. Exemplo: "pode escalar quem está na reserva e outra pessoa que estiver em outro local" => true. Se houver voluntários livres, eles sempre têm prioridade; não repita pessoas sem necessidade. Se a observação não permitir explicitamente essa exceção, false.
- Quando permiteReutilizacaoSeNecessario=true e houver um local chamado "reserva", processe a reserva antes deste local. No plano B, priorize primeiro uma pessoa da reserva e, para a outra vaga, uma pessoa de outro local. Nunca escolha a mesma pessoa duas vezes no local de destino.
- Uma condição sobre quantidade de vagas ou locais selecionados NÃO autoriza reutilizar voluntários.
- Para a frase "ADTL Kids ou gravação do culto ou reserva do culto", associe ADTL Kids ao local que contenha "adtl" e "kids"; gravação do culto ao local que contenha "culto" e NÃO contenha "entrevista"; e reserva do culto ao local que contenha "reserva".

Retorne exatamente estas chaves: vagas, locaisCondicaoVagas, vagasQuandoCondicaoAtendida, vagasQuandoCondicaoNaoAtendida, diasPermitidos, diasProibidos, turnosProibidos, termosExigidosPerfil, termosProibidosPerfil, locaisOrigemPermitidos, locaisOrigemProibidos, permiteReutilizacaoSeNecessario.
''';

        _debugGemini('OBSERVAÇÃO DO LOCAL ANALISADA', {
          'local': local.nome,
          'observacaoOriginal': obsCompleta,
          'promptEnviado':
          temChaveGemini
              ? prompt
              : 'Gemini sem chave; será usado fallback local.',
        });

        final parsedMap =
        temChaveGemini
            ? await _chamarGeminiJson(prompt, priorizarVelocidade: false)
            : null;
        _registrarConsultaGemini(parsedMap);
        final regraFallback = _interpretarLocalLocalmente(local, locais);
        final regraGemini =
        parsedMap == null ? null : _RegraLocalIA.fromJson(parsedMap);

        final nomesLocaisValidos = {
          for (final item in locais) _normalizar(item.nome): item.nome,
        };

        // O Gemini só pode autorizar repetição se o próprio texto original
        // expressar que a pessoa já está atuando em outra atividade.
        // Isso bloqueia a interpretação equivocada de condições de vagas.
        final observacaoCompletaLocal =
            '${local.observacaoLocal} ${local.diasLocalObservacao}';
        final permiteReutilizacaoPlanoBNoTexto =
        _textoPermiteReutilizacaoSeNecessario(observacaoCompletaLocal);
        final reutilizacaoFoiSolicitada =
            !permiteReutilizacaoPlanoBNoTexto &&
                _textoIndicaReutilizacaoExplicita(observacaoCompletaLocal);
        final textoObservacaoLocalNormalizado = _normalizar(
          observacaoCompletaLocal,
        );
        final candidatosLocaisOrigem = <String>{
          if (regraGemini != null) ...regraGemini.locaisOrigemPermitidos,
          ...regraFallback.locaisOrigemPermitidos,
        };
        final candidatosLocaisOrigemProibidos = <String>{
          if (regraGemini != null) ...regraGemini.locaisOrigemProibidos,
          ...regraFallback.locaisOrigemProibidos,
        };
        final exclusaoGravacaoEntrevistaExplicita =
        _observacaoExcluiGravacaoEntrevista(observacaoCompletaLocal);
        final locaisOrigemProibidosInterpretados =
        exclusaoGravacaoEntrevistaExplicita
            ? candidatosLocaisOrigemProibidos
            .map((nome) => nomesLocaisValidos[_normalizar(nome)])
            .whereType<String>()
            .where(
              (nome) => _normalizar(nome) != _normalizar(local.nome),
        )
            .where((nome) {
          final nomeNorm = _normalizar(nome);
          return nomeNorm.contains('entrevista') &&
              (nomeNorm.contains('gravacao') ||
                  nomeNorm.contains('gravar'));
        })
            .toSet()
            : <String>{};
        final locaisOrigemInterpretados =
        reutilizacaoFoiSolicitada
            ? candidatosLocaisOrigem
            .map((nome) => nomesLocaisValidos[_normalizar(nome)])
            .whereType<String>()
            .where((nome) {
          if (_normalizar(nome) == _normalizar(local.nome)) {
            return false;
          }
          if (locaisOrigemProibidosInterpretados.any(
                (proibido) =>
            _normalizar(proibido) == _normalizar(nome),
          )) {
            return false;
          }
          final origem = locais.firstWhere(
                (item) => _normalizar(item.nome) == _normalizar(nome),
          );
          return _textoMencionaLocal(
            textoObservacaoLocalNormalizado,
            nome,
          ) ||
              _textoMencionaLocal(
                textoObservacaoLocalNormalizado,
                origem.observacaoLocal,
              ) ||
              (nome.toLowerCase().contains('adtl') &&
                  nome.toLowerCase().contains('kids') &&
                  textoObservacaoLocalNormalizado.contains(
                    'adtl',
                  ) &&
                  textoObservacaoLocalNormalizado.contains(
                    'kids',
                  )) ||
              (nome.toLowerCase().contains('culto') &&
                  !nome.toLowerCase().contains('entrevista') &&
                  textoObservacaoLocalNormalizado.contains(
                    'gravacao',
                  ) &&
                  textoObservacaoLocalNormalizado.contains(
                    'culto',
                  )) ||
              (nome.toLowerCase().contains('reserva') &&
                  textoObservacaoLocalNormalizado.contains(
                    'reserva',
                  ));
        })
            .toList()
            : <String>[];

        // Quando o parser local reconhece a condição com segurança, ele é a
        // fonte prioritária. Assim, uma lista extra inventada pela IA não
        // muda a regra que foi encontrada diretamente no texto.
        final locaisCondicaoVagasBrutos =
        regraFallback.locaisCondicaoVagas.isNotEmpty
            ? regraFallback.locaisCondicaoVagas
            : (regraGemini?.locaisCondicaoVagas ?? const <String>[]);
        final locaisCondicaoVagasInterpretados = <String>{};
        for (final nomeBruto in locaisCondicaoVagasBrutos) {
          final nomeNormalizado = _normalizar(nomeBruto);
          final nomeExato = nomesLocaisValidos[nomeNormalizado];
          if (nomeExato != null) {
            if (_normalizar(nomeExato) != _normalizar(local.nome)) {
              locaisCondicaoVagasInterpretados.add(nomeExato);
            }
            continue;
          }

          // Gemini pode retornar a raiz da função (ex.: "recepcao"), mas
          // o cadastro pode ter locais numerados (ex.: "recepcao_01").
          final correspondentes =
          locais
              .where(
                (item) =>
                _localCorrespondeCondicaoVagas(nomeBruto, item.nome),
          )
              .where(
                (item) => _normalizar(item.nome) != _normalizar(local.nome),
          )
              .map((item) => item.nome)
              .toList();
          if (correspondentes.isNotEmpty) {
            locaisCondicaoVagasInterpretados.addAll(correspondentes);
          } else if (nomeNormalizado.length >= 4) {
            // Mesmo sem recepção selecionada, preservar o alias permite
            // avaliar a condição como NÃO atendida e aplicar as 2 vagas.
            locaisCondicaoVagasInterpretados.add(nomeNormalizado);
          }
        }
        final vagasCondicionaisAtendida =
            regraFallback.vagasQuandoCondicaoAtendida ??
                regraGemini?.vagasQuandoCondicaoAtendida;
        final vagasCondicionaisNaoAtendida =
            regraFallback.vagasQuandoCondicaoNaoAtendida ??
                regraGemini?.vagasQuandoCondicaoNaoAtendida;
        final possuiRegraVagasCondicionais =
            locaisCondicaoVagasInterpretados.isNotEmpty &&
                vagasCondicionaisAtendida != null &&
                vagasCondicionaisNaoAtendida != null;

        final diasProibidosLocaisExplicitos =
        regraFallback.diasProibidos.map(_normalizar).toSet();
        final diasPermitidosInterpretados =
        <String>{
          if (regraGemini != null) ...regraGemini.diasPermitidos,
          ...regraFallback.diasPermitidos,
        }
        // Uma proibição explícita do próprio texto do local prevalece
        // sobre a seleção complementar de dias.
            .where(
              (dia) =>
          !diasProibidosLocaisExplicitos.contains(_normalizar(dia)),
        )
            .toList();
        final diasPermitidosNormalizados =
        diasPermitidosInterpretados.map(_normalizar).toSet();
        // Uma whitelist do cadastro vence uma negação inferida pelo Gemini,
        // exceto quando o parser local confirmou que o dia foi proibido
        // diretamente no texto da observação.
        final diasProibidosInterpretados =
        <String>{
          if (regraGemini != null) ...regraGemini.diasProibidos,
          ...regraFallback.diasProibidos,
        }
            .where(
              (dia) =>
          diasProibidosLocaisExplicitos.contains(_normalizar(dia)) ||
              !diasPermitidosNormalizados.contains(_normalizar(dia)),
        )
            .toList();

        final regraConvertida = _RegraLocalIA(
          // Uma regra condicional sempre prevalece sobre a quantidade fixa
          // que o Gemini eventualmente tenha inferido incorretamente.
          vagas:
          possuiRegraVagasCondicionais
              ? null
              : regraGemini?.vagas ?? regraFallback.vagas,
          diasPermitidos: diasPermitidosInterpretados,
          diasProibidos: diasProibidosInterpretados,
          turnosProibidos:
          <String>{
            if (regraGemini != null) ...regraGemini.turnosProibidos,
            ...regraFallback.turnosProibidos,
          }.toList(),
          termosExigidosPerfil:
          regraGemini != null && regraGemini.termosExigidosPerfil.isNotEmpty
              ? regraGemini.termosExigidosPerfil
              : regraFallback.termosExigidosPerfil,
          termosProibidosPerfil:
          regraGemini != null &&
              regraGemini.termosProibidosPerfil.isNotEmpty
              ? regraGemini.termosProibidosPerfil
              : regraFallback.termosProibidosPerfil,
          locaisOrigemPermitidos: locaisOrigemInterpretados,
          locaisOrigemProibidos: locaisOrigemProibidosInterpretados.toList(),
          locaisCondicaoVagas: locaisCondicaoVagasInterpretados.toList(),
          vagasQuandoCondicaoAtendida: vagasCondicionaisAtendida,
          vagasQuandoCondicaoNaoAtendida: vagasCondicionaisNaoAtendida,
          // A autorização precisa estar expressa no texto original; não
          // permitir que uma inferência isolada do Gemini libere duplicidade.
          permiteReutilizacaoSeNecessario:
          permiteReutilizacaoPlanoBNoTexto ||
              regraFallback.permiteReutilizacaoSeNecessario,
        );

        if (_regraLocalTemDados(regraConvertida)) {
          mapaLocais[local.nome] = regraConvertida;
        }

        debugPrint(
          '[ESCALA][DEPENDÊNCIA] Local=${local.nome}; '
              'dependenciaRígida=$reutilizacaoFoiSolicitada; '
              'permiteReutilizacaoPlanoB=${regraConvertida.permiteReutilizacaoSeNecessario}; '
              'origensPermitidas=$locaisOrigemInterpretados; '
              'origensProibidas=${locaisOrigemProibidosInterpretados.toList()}',
        );
        _debugGemini(
          parsedMap == null
              ? 'FALLBACK LOCAL - LOCAL: ${local.nome}'
              : 'RESULTADO DO GEMINI + VALIDAÇÃO LOCAL - LOCAL: ${local.nome}',
          {
            'jsonRetornadoPeloGemini': parsedMap,
            'regrasIdentificadasLocalmente': {
              'vagas': regraFallback.vagas,
              'diasPermitidos': regraFallback.diasPermitidos,
              'diasProibidos': regraFallback.diasProibidos,
              'turnosProibidos': regraFallback.turnosProibidos,
              'locaisOrigemPermitidos': regraFallback.locaisOrigemPermitidos,
              'locaisOrigemProibidos': regraFallback.locaisOrigemProibidos,
              'locaisCondicaoVagas': regraFallback.locaisCondicaoVagas,
              'vagasQuandoCondicaoAtendida':
              regraFallback.vagasQuandoCondicaoAtendida,
              'vagasQuandoCondicaoNaoAtendida':
              regraFallback.vagasQuandoCondicaoNaoAtendida,
              'permiteReutilizacaoSeNecessario':
              regraFallback.permiteReutilizacaoSeNecessario,
            },
            'validacaoReutilizacaoExplicita': reutilizacaoFoiSolicitada,
            'regrasRealmenteAplicadasNoSorteio': {
              'vagas': regraConvertida.vagas,
              'diasPermitidos': regraConvertida.diasPermitidos,
              'diasProibidos': regraConvertida.diasProibidos,
              'turnosProibidos': regraConvertida.turnosProibidos,
              'termosExigidosPerfil': regraConvertida.termosExigidosPerfil,
              'termosProibidosPerfil': regraConvertida.termosProibidosPerfil,
              'locaisOrigemPermitidos': regraConvertida.locaisOrigemPermitidos,
              'locaisOrigemProibidos': regraConvertida.locaisOrigemProibidos,
              'permiteReutilizacaoSeNecessario':
              regraConvertida.permiteReutilizacaoSeNecessario,
              'locaisCondicaoVagas': regraConvertida.locaisCondicaoVagas,
              'vagasQuandoCondicaoAtendida':
              regraConvertida.vagasQuandoCondicaoAtendida,
              'vagasQuandoCondicaoNaoAtendida':
              regraConvertida.vagasQuandoCondicaoNaoAtendida,
            },
            'origem':
            parsedMap == null
                ? 'fallback_local'
                : 'gemini_com_complemento_local',
          },
        );
      } catch (e, stackTrace) {
        debugPrint('[GEMINI] Erro ao interpretar local ${local.nome}: $e');
        debugPrintStack(stackTrace: stackTrace);
        final fallback = _interpretarLocalLocalmente(local, locais);
        if (_regraLocalTemDados(fallback)) {
          mapaLocais[local.nome] = fallback;
          _debugGemini('FALLBACK LOCAL APÓS EXCEÇÃO - ${local.nome}', {
            'vagas': fallback.vagas,
            'diasPermitidos': fallback.diasPermitidos,
            'diasProibidos': fallback.diasProibidos,
            'turnosProibidos': fallback.turnosProibidos,
            'locaisOrigemPermitidos': fallback.locaisOrigemPermitidos,
            'locaisOrigemProibidos': fallback.locaisOrigemProibidos,
            'locaisCondicaoVagas': fallback.locaisCondicaoVagas,
            'vagasQuandoCondicaoAtendida': fallback.vagasQuandoCondicaoAtendida,
            'vagasQuandoCondicaoNaoAtendida':
            fallback.vagasQuandoCondicaoNaoAtendida,
            'permiteReutilizacaoSeNecessario':
            fallback.permiteReutilizacaoSeNecessario,
          });
        }
      }
    }

    return mapaLocais;
  }


}
