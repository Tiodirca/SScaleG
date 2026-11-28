import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:sscaleg/modelo/check_box_modelo_local_trabalho.dart';
import 'package:sscaleg/modelo/check_box_modelo_voluntario.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';
import 'package:sscaleg/widgets/widget_ajustar_horario.dart';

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
  // Limite máximo de datas distintas em que o voluntário pode ser escalado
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
      if (valor is! List) return const [];
      return valor
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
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
  });

  factory _RegraLocalIA.fromJson(Map<String, dynamic> json) {
    List<String> parseLista(dynamic valor) {
      if (valor is! List) return const [];
      return valor
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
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
      vagasQuandoCondicaoAtendida:
      parseQuantidade(json['vagasQuandoCondicaoAtendida']),
      vagasQuandoCondicaoNaoAtendida:
      parseQuantidade(json['vagasQuandoCondicaoNaoAtendida']),
    );
  }
}

class _TelaCarregamentoEscala extends StatelessWidget {
  final String etapa;
  final String avisoGemini;

  const _TelaCarregamentoEscala({
    required this.etapa,
    this.avisoGemini = '',
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 54,
                  height: 54,
                  child: CircularProgressIndicator(strokeWidth: 4),
                ),
                const SizedBox(height: 28),
                Text(
                  'Gerando sua escala',
                  textAlign: TextAlign.center,
                  style: tema.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    etapa,
                    key: ValueKey<String>(etapa),
                    textAlign: TextAlign.center,
                    style: tema.textTheme.bodyLarge?.copyWith(
                      color: Colors.black87,
                      height: 1.4,
                    ),
                  ),
                ),
                if (avisoGemini.trim().isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7E6),
                      border: Border.all(color: const Color(0xFFFFD27A)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: Color(0xFF946200),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            avisoGemini,
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: const Color(0xFF6D4C00),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Aguarde enquanto concluímos esta etapa.',
                  textAlign: TextAlign.center,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TelaGerarEscala extends StatefulWidget {
  const TelaGerarEscala({super.key});

  @override
  State<TelaGerarEscala> createState() => _TelaGerarEscalaState();
}

class _TelaGerarEscalaState extends State<TelaGerarEscala> {
  static const String _geminiApiKeyEnv =
  String.fromEnvironment('GEMINI_API_KEY');
  static const String _geminiApiKeyLocal = '';
  // Ordem padrão para observações de locais, que podem conter dependências
  // e condições: Flash 3.8 primeiro, Flash-Lite como fallback rápido.
  // Para observações curtas de voluntários, a chamada inverte a ordem e usa
  // Flash-Lite primeiro, conforme os resultados corretos vistos nos logs.
  static const List<String> _modelosGemini = [
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
  ];

  String get _geminiApiKey =>
      _geminiApiKeyEnv.trim().isNotEmpty ? _geminiApiKeyEnv : _geminiApiKeyLocal;

  bool exibirWidgetCarregamento = false;
  String etapaCarregamento = 'Preparando a geração da escala...';
  String avisoGeminiCarregamento = '';
  int _consultasGeminiConcluidas = 0;
  int _consultasGeminiComFallback = 0;
  final validacaoFormulario = GlobalKey<FormState>();
  Estilo estilo = Estilo();
  String idDocumento = "";

  List<String> intervaloTrabalho = List<String>.from(
    PassarPegarDados.recuperarIntervaloTrabalho(),
  );

  List<CheckBoxModeloLocalTrabalho> locaisSorteioVoluntarios =
  List<CheckBoxModeloLocalTrabalho>.from(
    PassarPegarDados.recuperarNomesLocaisTrabalho(),
  );

  List<CheckBoxModeloVoluntario> nomeVoluntarios =
  List<CheckBoxModeloVoluntario>.from(
    PassarPegarDados.recuperarNomesVoluntarios(),
  );

  TextEditingController nomeEscala = TextEditingController(text: "");
  Random random = Random();
  List<Map<String, dynamic>> escalaSorteada = [];
  String horarioSemana = "";
  String nomeEscalaFormatada = "";
  String horarioFinalSemana = "";
  String uidUsuario = "";
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoEscalas;
  String nomeDocumentoFireBase = Constantes.fireBaseDocumentoNomeEscalas;

  Map<String, _RegraObservacaoIA> _regrasObservacoesIA = {};
  Map<String, _RegraLocalIA> _regrasLocaisIA = {};

  @override
  void initState() {
    super.initState();
    final infoUsuario = PassarPegarDados.recuperarInformacoesUsuario();
    if (infoUsuario.isNotEmpty) {
      uidUsuario = infoUsuario.entries.first.value.toString();
    }

    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [SystemUiOverlay.bottom],
      ),
    );
  }

  @override
  void dispose() {
    nomeEscala.dispose();
    super.dispose();
  }

  void recuperarHorarioDefinidoInicioTrabalho() {
    final horarioInicioSemana =
    PassarPegarDados.recuperarHorarioSemanaDefinido();
    final horarioInicioFinalSemana =
    PassarPegarDados.recuperarHorarioFinalSemanaDefinido();
    final horarioTrocaTurnoSemana =
    PassarPegarDados.recuperarHorarioTrocaTurnoSemanaDefinido();
    final horarioTrocaTurnoFinalSemana =
    PassarPegarDados.recuperarHorarioTrocaTurnoFinalSemanaDefinido();

    horarioSemana = horarioTrocaTurnoSemana.isNotEmpty
        ? '$horarioInicioSemana$horarioTrocaTurnoSemana'
        : horarioInicioSemana;

    horarioFinalSemana = horarioTrocaTurnoFinalSemana.isNotEmpty
        ? '$horarioInicioFinalSemana$horarioTrocaTurnoFinalSemana'
        : horarioInicioFinalSemana;
  }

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
          _normalizar(selecionado.nome) == _normalizar(origem),
        );
      });
      final quantidade = condicaoAtendida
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

  // Imprime textos longos em blocos para facilitar a visualização no console.
  void _debugGemini(String titulo, Object? dados) {
    debugPrint('\n========== $titulo ==========');

    final String texto = dados is String
        ? dados
        : JsonEncoder.withIndent('  ').convert(dados);

    const int tamanhoBloco = 800;
    for (int inicio = 0; inicio < texto.length; inicio += tamanhoBloco) {
      final int fim = (inicio + tamanhoBloco < texto.length)
          ? inicio + tamanhoBloco
          : texto.length;
      debugPrint(texto.substring(inicio, fim));
    }
  }

  /// Atualiza a mensagem visível durante a geração da escala.
  /// A pequena pausa permite que o Flutter pinte a nova etapa antes
  /// de iniciar a próxima operação assíncrona ou processamento.
  Future<void> _atualizarEtapaCarregamento(String etapa) async {
    if (!mounted) return;

    setState(() {
      etapaCarregamento = etapa;
    });
    debugPrint('[ESCALA][ETAPA] $etapa');

    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  void _adicionarAvisoGemini(String mensagem) {
    final texto = mensagem.trim();
    if (texto.isEmpty) return;

    final avisosAtuais = avisoGeminiCarregamento
        .split('\n\n')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    if (avisosAtuais.contains(texto)) return;

    avisosAtuais.add(texto);
    if (mounted) {
      setState(() {
        avisoGeminiCarregamento = avisosAtuais.join('\n\n');
      });
    }
    debugPrint('[GEMINI][AVISO] $texto');
  }

  void _registrarConsultaGemini(Map<String, dynamic>? resultado) {
    if (_geminiApiKey.trim().isEmpty) return;
    if (resultado != null) {
      _consultasGeminiConcluidas++;
    } else {
      _consultasGeminiComFallback++;
      _adicionarAvisoGemini(
        'O Gemini não conseguiu analisar uma ou mais observações. '
            'Para esses casos, o aplicativo está utilizando a interpretação local.',
      );
    }
  }

  void _atualizarResumoUsoGemini() {
    // Quando não há observações úteis, as próprias etapas de voluntários e
    // locais exibem avisos específicos informando que a consulta foi pulada.
    // Quando a API falha, _registrarConsultaGemini já mostra o aviso durante
    // o processamento, sem aguardar o fim do sorteio.
    if (_geminiApiKey.trim().isEmpty) return;
    if (_consultasGeminiConcluidas == 0 && _consultasGeminiComFallback == 0) {
      debugPrint('[GEMINI] Nenhuma consulta foi necessária nesta geração.');
    }
  }

  Future<Map<String, dynamic>?> _chamarGeminiJson(
      String prompt, {
        bool priorizarVelocidade = false,
      }) async {
    if (_geminiApiKey.trim().isEmpty) {
      debugPrint(
        '[GEMINI] API key não configurada. Será usada a interpretação local das observações.',
      );
      return null;
    }

    // As observações pessoais costumam ser classificações curtas (dias,
    // turno e frequência). Os logs do projeto mostraram o Flash-Lite acertando
    // esses exemplos, então ele vem primeiro nesse caso. Observações de locais
    // podem conter dependências e condições; nelas priorizamos o Flash 3.8.
    final modelos = priorizarVelocidade
        ? const <String>['gemini-3.5-flash-lite', 'gemini-3.8-flash']
        : _modelosGemini;
    debugPrint(
      '[GEMINI] Estratégia de consulta: ${modelos.join(" -> ")}; '
          'timeout Flash-Lite=10s; Flash 3.8=14s; thinking reduzido; '
          'priorizarVelocidade=$priorizarVelocidade.',
    );

    for (int indiceModelo = 0; indiceModelo < modelos.length; indiceModelo++) {
      final modelo = modelos[indiceModelo];
      final ehFlash38 = modelo == 'gemini-3.8-flash';
      // O Flash 3.8 recebe uma segunda tentativa apenas em 503/429. Timeout
      // vai imediatamente ao outro modelo para não prender a tela.
      final maxTentativas = ehFlash38 ? 2 : 1;
      final timeoutSegundos = ehFlash38 ? 14 : 10;

      for (int tentativa = 1; tentativa <= maxTentativas; tentativa++) {
        try {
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
                    'text': 'Você é um classificador rigoroso de regras para escala de voluntários. Extraia todas as restrições explícitas, principalmente turno exclusivo, frequência por mês, dias indisponíveis e locais permitidos/proibidos. Não trate preferência como proibição. Não invente regras. Antes de responder, confira se cada regra do texto foi representada na chave JSON correta. Retorne somente JSON válido.'
                  }
                ]
              },
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
                // Mantém a temperatura padrão recomendada para Gemini 3.x.
                // A redução de latência é feita pelo nível de pensamento:
                // LOW no Flash 3.8 e MINIMAL no Flash-Lite.
                'thinkingConfig': {
                  'thinkingLevel': ehFlash38 ? 'LOW' : 'MINIMAL',
                },
              },
            }),
          )
              .timeout(Duration(seconds: timeoutSegundos));

          if (response.statusCode != 200) {
            _debugGemini(
              'ERRO NA RESPOSTA HTTP DO GEMINI',
              {
                'modelo': modelo,
                'tentativa': tentativa,
                'statusCode': response.statusCode,
                'body': response.body,
              },
            );

            final erroTemporario = <int>{408, 429, 500, 502, 503, 504}
                .contains(response.statusCode);

            if (erroTemporario && tentativa < maxTentativas) {
              final espera = Duration(
                milliseconds: 700 + random.nextInt(500),
              );
              debugPrint(
                '[GEMINI] Erro temporário. Nova tentativa em ${espera.inMilliseconds} ms.',
              );
              await _atualizarEtapaCarregamento(
                'O Gemini está temporariamente ocupado. Tentando novamente...',
              );
              await Future.delayed(espera);
              continue;
            }

            // Falhas de disponibilidade/endpoint do modelo permitem avançar
            // para a próxima opção. Erros de autenticação não serão mascarados.
            if (response.statusCode == 401 || response.statusCode == 403) {
              _adicionarAvisoGemini(
                'A chave do Gemini foi recusada (HTTP ${response.statusCode}). '
                    'Confira a chave e as permissões do projeto. O aplicativo '
                    'continuará com a interpretação local quando possível.',
              );
              return null;
            }
            if (indiceModelo < modelos.length - 1) {
              final proximoModelo = modelos[indiceModelo + 1];
              debugPrint(
                '[GEMINI] Não foi possível usar $modelo. Tentando $proximoModelo.',
              );
              await _atualizarEtapaCarregamento(
                'O modelo $modelo não respondeu corretamente. Tentando $proximoModelo...',
              );
              break;
            }

            return null;
          }

          final dynamic decodedBody = jsonDecode(response.body);
          if (decodedBody is! Map<String, dynamic>) {
            _debugGemini(
              'RESPOSTA DO GEMINI EM FORMATO INESPERADO',
              response.body,
            );
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final candidates = decodedBody['candidates'];
          if (candidates is! List || candidates.isEmpty) {
            _debugGemini('GEMINI NÃO RETORNOU CANDIDATOS', decodedBody);
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final firstCandidate = candidates.first;
          if (firstCandidate is! Map) {
            _debugGemini(
              'CANDIDATO DO GEMINI EM FORMATO INVÁLIDO',
              firstCandidate,
            );
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final content = firstCandidate['content'];
          final parts = content is Map ? content['parts'] : null;
          if (parts is! List || parts.isEmpty || parts.first is! Map) {
            _debugGemini('RESPOSTA DO GEMINI SEM TEXTO', decodedBody);
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          final rawText = (parts.first as Map)['text']?.toString().trim() ?? '';
          if (rawText.isEmpty) {
            _debugGemini('GEMINI RETORNOU TEXTO VAZIO', decodedBody);
            if (indiceModelo < modelos.length - 1) break;
            return null;
          }

          _debugGemini('TEXTO BRUTO RETORNADO PELO GEMINI ($modelo)', rawText);

          final cleanJson = rawText
              .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'^```\s*'), '')
              .replaceAll(RegExp(r'\s*```$'), '')
              .trim();

          final dynamic parsed = jsonDecode(cleanJson);
          if (parsed is Map<String, dynamic>) {
            return parsed;
          }

          _debugGemini('JSON DO GEMINI NÃO É UM OBJETO', parsed);
          if (indiceModelo < modelos.length - 1) break;
          return null;
        } on TimeoutException catch (e, stackTrace) {
          debugPrint(
            '[GEMINI] Timeout no modelo $modelo (tentativa $tentativa): $e',
          );
          debugPrintStack(stackTrace: stackTrace);

          // Não repete uma solicitação que já demorou demais. Vai direto
          // para o modelo alternativo, quando ainda houver um disponível.
          if (indiceModelo < modelos.length - 1) {
            debugPrint(
              '[GEMINI] Timeout em $modelo. Próxima opção: ${modelos[indiceModelo + 1]}.',
            );
            await _atualizarEtapaCarregamento(
              'A consulta ao $modelo demorou demais. Tentando ${modelos[indiceModelo + 1]}...',
            );
            break;
          }
          return null;
        } on FormatException catch (e, stackTrace) {
          debugPrint('[GEMINI] Resposta não contém JSON válido em $modelo: $e');
          debugPrintStack(stackTrace: stackTrace);
          if (indiceModelo < modelos.length - 1) break;
          return null;
        } catch (e, stackTrace) {
          debugPrint('[GEMINI] Falha na chamada HTTP com $modelo: $e');
          debugPrintStack(stackTrace: stackTrace);
          if (indiceModelo < modelos.length - 1) break;
          return null;
        }
      }
    }

    debugPrint(
      '[GEMINI] Todos os modelos falharam. As regras serão extraídas localmente quando possível.',
    );
    return null;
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
    if (RegExp(r'\b(pelo menos|ao menos|no minimo|no minimo de)\b')
        .hasMatch(texto)) {
      return null;
    }

    const numeros = <String, int>{
      'uma': 1, 'um': 1, '1': 1,
      'duas': 2, 'dois': 2, '2': 2,
      'tres': 3, '3': 3,
      'quatro': 4, '4': 4,
      'cinco': 5, '5': 5,
      'seis': 6, '6': 6,
      'sete': 7, '7': 7,
      'oito': 8, '8': 8,
      'nove': 9, '9': 9,
      'dez': 10, '10': 10,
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
    if (RegExp(r'\bnao\s+(?:e\s+)?(?:somente|apenas|so)\b')
        .hasMatch(texto)) {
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
    if (RegExp(r'\bnao\s+(?:e\s+)?(?:somente|apenas|so)\b')
        .hasMatch(texto)) {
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

  /// O sufixo numérico do NOME do local define o horário:
  /// 01 = primeiro horário; 02 = segundo horário.
  /// Exemplos: pulpito_01, recepcao_01, Púlpito 01; pulpito_02, etc.
  /// Não inclui observações/dias no texto analisado, pois isso impedia que
  /// o número final fosse reconhecido.
  bool _localEhPrimeiroHorario(String nomeLocal) {
    final nome = _normalizar(nomeLocal);
    return RegExp(r'(?:^|[\s_-])(?:01|1|1o|1º|primeiro)$')
        .hasMatch(nome);
  }

  bool _localEhSegundoHorario(String nomeLocal) {
    final nome = _normalizar(nomeLocal);
    return RegExp(r'(?:^|[\s_-])(?:02|2|2o|2º|segundo)$')
        .hasMatch(nome);
  }

  /// Converte "01/11/2026 domingo" em chaves de mês e dia.
  Map<String, String>? _extrairChavesCalendario(String textoData) {
    final texto = textoData.trim();
    final br = RegExp(r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\b')
        .firstMatch(texto);
    if (br != null) {
      final dia = int.tryParse(br.group(1)!);
      final mes = int.tryParse(br.group(2)!);
      final ano = int.tryParse(br.group(3)!);
      if (dia == null || mes == null || ano == null ||
          mes < 1 || mes > 12 || dia < 1 || dia > 31) {
        return null;
      }
      final mesChave = '$ano-${mes.toString().padLeft(2, '0')}';
      final diaChave = '$mesChave-${dia.toString().padLeft(2, '0')}';
      return {'mes': mesChave, 'dia': diaChave};
    }

    final iso = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b')
        .firstMatch(texto);
    if (iso != null) {
      final ano = int.tryParse(iso.group(1)!);
      final mes = int.tryParse(iso.group(2)!);
      final dia = int.tryParse(iso.group(3)!);
      if (dia == null || mes == null || ano == null ||
          mes < 1 || mes > 12 || dia < 1 || dia > 31) {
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
    final limite =
        _regrasObservacoesIA[voluntario.texto]?.maximoEscalasPorMes;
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
      'local', 'locais', 'equipe', 'grupo', 'para', 'com', 'dos', 'das',
      'por', 'uma', 'uns', 'umas', 'servir', 'fazer',
    };
    final termos = nome
        .split(RegExp(r'\s+'))
        .where((termo) => termo.length >= 4 && !ignorar.contains(termo));

    return termos.any((termo) => RegExp(
      '\\b${RegExp.escape(termo)}s?\\b',
    ).hasMatch(textoNormalizado));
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

    final locaisMencionados = todosLocais
        .where((candidato) =>
    _normalizar(candidato.nome) != _normalizar(localDestino.nome) &&
        _textoMencionaLocal(trechoCondicao, candidato.nome))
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

    final diasProibidos = temCompromissoOuIndisponibilidade &&
        !mencionaDisponibilidadePositiva
        ? diasMencionados
        : <String>[];

    final turnoPrimeiroProibido =
        _somenteSegundoHorario(texto) ||
            RegExp(r'\bnao\b.{0,35}\b(primeiro|1o|1º)\b')
                .hasMatch(texto) ||
            texto.contains('nao primeiro') ||
            texto.contains('nao no primeiro');

    final turnoSegundoProibido =
        _somentePrimeiroHorario(texto) ||
            RegExp(r'\bnao\b.{0,35}\b(segundo|2o|2º)\b')
                .hasMatch(texto) ||
            texto.contains('nao segundo') ||
            texto.contains('nao no segundo');

    final maximoEscalasPorMes = _extrairLimiteEscalasPorMes(texto);

    final temNegacao = texto.contains('nao') ||
        texto.contains('exceto') ||
        texto.contains('proibido') ||
        texto.contains('nunca');
    final temExclusividade = texto.contains('somente') ||
        texto.contains('apenas') ||
        RegExp(r'\bso\b').hasMatch(texto);

    final locaisExclusivos = <String>[];
    final locaisProibidos = <String>[];
    for (final local in locais) {
      final nomeNormalizado = _normalizar(local.nome);
      if (nomeNormalizado.isEmpty ||
          !_textoMencionaLocal(texto, local.nome)) {
        continue;
      }
      if (temExclusividade) {
        locaisExclusivos.add(local.nome);
      } else if (temNegacao) {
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

    final temExclusividade = texto.contains('somente') ||
        texto.contains('apenas') ||
        texto.contains('exclusivamente') ||
        RegExp(r'\bso\b').hasMatch(texto);

    final temNegacao = texto.contains('nao') ||
        texto.contains('exceto') ||
        texto.contains('fora') ||
        texto.contains('nunca') ||
        texto.contains('proibido');

    final diasPermitidos = temExclusividade
        ? diasMencionados
        : <String>[];
    // Em frases como "somente no domingo; nos demais dias não escalar",
    // domingo é permitido, não pode aparecer simultaneamente como proibido.
    final diasPermitidosNorm = diasPermitidos.map(_normalizar).toSet();
    final diasProibidos = temNegacao
        ? diasMencionados
        .where((dia) => !diasPermitidosNorm.contains(_normalizar(dia)))
        .toList()
        : <String>[];

    final regraVagasCondicional = _detectarVagasCondicionaisLocalmente(
      texto: texto,
      localDestino: local,
      todosLocais: todosLocais,
    );

    int? vagas;
    final matchVagas = RegExp(
      r'\b(?:precisa|necessita|exige)\s+(?:de\s+)?0*(\d+)\s*(?:pessoas|voluntarios|vagas)?\b',
    ).firstMatch(texto) ??
        RegExp(r'\b0*(\d+)\s+(?:pessoas|voluntarios|vagas)\b')
            .firstMatch(texto);

    if (regraVagasCondicional == null && matchVagas != null) {
      final quantidade = int.tryParse(matchVagas.group(1) ?? '');
      if (quantidade != null && quantidade > 0) vagas = quantidade;
    } else if (regraVagasCondicional == null &&
        RegExp(r'\b(duas|dois)\s+(pessoas|voluntarios|vagas)\b')
            .hasMatch(texto)) {
      vagas = 2;
    } else if (regraVagasCondicional == null &&
        RegExp(r'\b(uma|um)\s+(pessoa|voluntario|vaga)\b')
            .hasMatch(texto)) {
      vagas = 1;
    }

    final turnoPrimeiroProibido = texto.contains('nao primeiro') ||
        texto.contains('nao no primeiro') ||
        texto.contains('somente segundo') ||
        texto.contains('apenas segundo') ||
        RegExp(r'\bso segundo\b').hasMatch(texto);

    final turnoSegundoProibido = texto.contains('nao segundo') ||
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
      vagasQuandoCondicaoAtendida:
      regraVagasCondicional?.vagasQuandoAtendida,
      vagasQuandoCondicaoNaoAtendida:
      regraVagasCondicional?.vagasQuandoNaoAtendida,
    );
  }

  /// Reconhece uma exclusão explícita para quem ficará responsável por
  /// gravar/fazer a entrevista. Esta restrição prevalece sobre qualquer origem
  /// permitida identificada na mesma observação.
  bool _observacaoExcluiGravacaoEntrevista(String textoOriginal) {
    final texto = _normalizar(textoOriginal);
    final mencionaEntrevista = RegExp(r'\bentrevista\b').hasMatch(texto);
    final mencionaGravacao =
    RegExp(r'\b(gravar|gravacao|gravando)\b').hasMatch(texto);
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

    return todosLocais.where((candidato) {
      if (_normalizar(candidato.nome) == _normalizar(localDestino.nome)) {
        return false;
      }
      final nome = _normalizar(candidato.nome);
      final descricao = _normalizar(
        '${candidato.nome} ${candidato.observacaoLocal}',
      );
      final ehEntrevista = nome.contains('entrevista') ||
          descricao.contains('entrevista');
      final ehGravacao = nome.contains('gravacao') ||
          nome.contains('gravar') ||
          descricao.contains('gravacao') ||
          descricao.contains('gravar');
      return ehEntrevista && ehGravacao;
    }).map((local) => local.nome).toList();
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
    final excluiEntrevista =
    _observacaoExcluiGravacaoEntrevista(textoNorm);
    final mencionaAdtlKids = textoNorm.contains('adtl') &&
        RegExp(r'\bkids\b').hasMatch(textoNorm);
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

      final ehEntrevista = nome.contains('entrevista') ||
          descricao.contains('entrevista');
      final ehGravacao = nome.contains('gravacao') ||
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
          'midia', 'local', 'locais', 'equipe', 'grupo', 'para', 'com',
          'dos', 'das', 'por', 'uma', 'uns', 'umas', 'servir', 'fazer',
          'que', 'esta', 'escalado', 'escalada', 'pessoa', 'alguem',
          'voluntario', 'gravando', 'gravar', 'gravacao', 'trabalhando',
          'atuando', 'entrevista',
        };
        final termos = nome
            .split(RegExp(r'\s+'))
            .where((termo) => termo.length >= 4 && !ignorar.contains(termo))
            .toList();
        if (termos.isNotEmpty && termos.every((termo) =>
            RegExp('\\b${RegExp.escape(termo)}\\b').hasMatch(textoNorm))) {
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
        regra.vagasQuandoCondicaoNaoAtendida != null;
  }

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
    final voluntariosComObs = voluntarios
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
- Para contextualizar horários: nome de local terminado em 01 corresponde ao primeiro horário; nome terminado em 02 corresponde ao segundo horário. Não confunda esse sufixo com dias ou quantidade de vagas.
- Não invente nomes de locais. Quando citar um local, use exatamente um dos nomes cadastrados.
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

        _debugGemini(
          'OBSERVAÇÃO DO VOLUNTÁRIO ANALISADA',
          {
            'voluntario': vol.texto,
            'observacaoOriginal': vol.observacao,
            'locaisDisponiveis': nomesLocais,
            'promptEnviado': temChaveGemini ? prompt : 'Gemini sem chave; será usado fallback local.',
          },
        );

        final parsedMap = temChaveGemini
            ? await _chamarGeminiJson(prompt, priorizarVelocidade: true)
            : null;
        _registrarConsultaGemini(parsedMap);
        final regraFallback = _interpretarVoluntarioLocalmente(vol, locais);
        final regraGemini = parsedMap == null
            ? null
            : _RegraObservacaoIA.fromJson(parsedMap);

        // Mantém as regras retornadas pelo Gemini e complementa campos vazios
        // com regras locais conservadoras, inclusive quando a API falha.
        final limitesMensais = <int>[
          if (regraGemini?.maximoEscalasPorMes != null)
            regraGemini!.maximoEscalasPorMes!,
          if (regraFallback.maximoEscalasPorMes != null)
            regraFallback.maximoEscalasPorMes!,
        ];
        // Se IA e parser local discordarem, prevalece o limite mais restritivo.
        final maximoEscalasPorMes = limitesMensais.isEmpty
            ? null
            : limitesMensais.reduce((a, b) => a < b ? a : b);

        final regraConvertida = _RegraObservacaoIA(
          locaisExclusivos: regraGemini != null && regraGemini.locaisExclusivos.isNotEmpty
              ? regraGemini.locaisExclusivos
              : regraFallback.locaisExclusivos,
          locaisProibidos: regraGemini != null && regraGemini.locaisProibidos.isNotEmpty
              ? regraGemini.locaisProibidos
              : regraFallback.locaisProibidos,
          diasProibidos: <String>{
            if (regraGemini != null) ...regraGemini.diasProibidos,
            ...regraFallback.diasProibidos,
          }.toList(),
          turnosProibidos: (_somenteSegundoHorario(vol.observacao) ||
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
            'origem': parsedMap == null ? 'fallback_local' : 'gemini_com_complemento_local',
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
    final locaisComObs = locais.where((local) {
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
        final catalogoLocais = locais.map((item) => {
          'nome': item.nome,
          'observacao': '${item.observacaoLocal} ${item.diasLocalObservacao}'.trim(),
        }).toList();

        final prompt = '''
Analise a observação de um local de trabalho em uma escala e retorne APENAS um JSON válido.
Nome do local de destino: "${local.nome}"
Observação original do local de destino: "$obsCompleta"
Catálogo completo dos locais (nome e observação): ${jsonEncode(catalogoLocais)}

IMPORTANTE:
- A observação pode estar no formato snake_case. Interprete cada "_" como espaço.
- No catálogo, nome de local terminado em 01 identifica o primeiro horário; terminado em 02 identifica o segundo horário. Considere somente o NOME do local para essa classificação, nunca texto complementar.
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
- "locaisOrigemProibidos": locais dos quais NÃO se deve escolher a pessoa. Ex.: "não colocar quem irá gravar a entrevista" e existir "midia_entrevista_gravacao" => ["midia_entrevista_gravacao"]. Essa exclusão tem prioridade sobre a lista de origens permitidas.
- Para a frase "ADTL Kids ou gravação do culto ou reserva do culto", associe ADTL Kids ao local que contenha "adtl" e "kids"; gravação do culto ao local que contenha "culto" e NÃO contenha "entrevista"; e reserva do culto ao local que contenha "reserva".

Retorne exatamente estas chaves: vagas, locaisCondicaoVagas, vagasQuandoCondicaoAtendida, vagasQuandoCondicaoNaoAtendida, diasPermitidos, diasProibidos, turnosProibidos, termosExigidosPerfil, termosProibidosPerfil, locaisOrigemPermitidos, locaisOrigemProibidos.
''';

        _debugGemini(
          'OBSERVAÇÃO DO LOCAL ANALISADA',
          {
            'local': local.nome,
            'observacaoOriginal': obsCompleta,
            'promptEnviado': temChaveGemini ? prompt : 'Gemini sem chave; será usado fallback local.',
          },
        );

        final parsedMap = temChaveGemini
            ? await _chamarGeminiJson(prompt)
            : null;
        _registrarConsultaGemini(parsedMap);
        final regraFallback = _interpretarLocalLocalmente(local, locais);
        final regraGemini = parsedMap == null
            ? null
            : _RegraLocalIA.fromJson(parsedMap);

        final nomesLocaisValidos = {
          for (final item in locais) _normalizar(item.nome): item.nome,
        };

        // O Gemini só pode autorizar repetição se o próprio texto original
        // expressar que a pessoa já está atuando em outra atividade.
        // Isso bloqueia a interpretação equivocada de condições de vagas.
        final observacaoCompletaLocal =
            '${local.observacaoLocal} ${local.diasLocalObservacao}';
        final reutilizacaoFoiSolicitada =
        _textoIndicaReutilizacaoExplicita(observacaoCompletaLocal);
        final textoObservacaoLocalNormalizado =
        _normalizar(observacaoCompletaLocal);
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
            .where((nome) =>
        _normalizar(nome) != _normalizar(local.nome))
            .where((nome) {
          final nomeNorm = _normalizar(nome);
          return nomeNorm.contains('entrevista') &&
              (nomeNorm.contains('gravacao') ||
                  nomeNorm.contains('gravar'));
        })
            .toSet()
            : <String>{};
        final locaisOrigemInterpretados = reutilizacaoFoiSolicitada
            ? candidatosLocaisOrigem
            .map((nome) => nomesLocaisValidos[_normalizar(nome)])
            .whereType<String>()
            .where((nome) {
          if (_normalizar(nome) == _normalizar(local.nome)) {
            return false;
          }
          if (locaisOrigemProibidosInterpretados.any(
                (proibido) => _normalizar(proibido) == _normalizar(nome),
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
                  textoObservacaoLocalNormalizado.contains('adtl') &&
                  textoObservacaoLocalNormalizado.contains('kids')) ||
              (nome.toLowerCase().contains('culto') &&
                  !nome.toLowerCase().contains('entrevista') &&
                  textoObservacaoLocalNormalizado.contains('gravacao') &&
                  textoObservacaoLocalNormalizado.contains('culto')) ||
              (nome.toLowerCase().contains('reserva') &&
                  textoObservacaoLocalNormalizado.contains('reserva'));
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
        final locaisCondicaoVagasInterpretados = locaisCondicaoVagasBrutos
            .map((nome) => nomesLocaisValidos[_normalizar(nome)])
            .whereType<String>()
            .where((nome) => _normalizar(nome) != _normalizar(local.nome))
            .toList();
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

        final diasPermitidosFinais = <String>{
          if (regraGemini != null) ...regraGemini.diasPermitidos,
          ...regraFallback.diasPermitidos,
        }.toList();
        final diasPermitidosFinaisNorm =
        diasPermitidosFinais.map(_normalizar).toSet();
        final diasProibidosFinais = <String>{
          if (regraGemini != null) ...regraGemini.diasProibidos,
          ...regraFallback.diasProibidos,
        }.where((dia) =>
        !diasPermitidosFinaisNorm.contains(_normalizar(dia))).toList();

        final regraConvertida = _RegraLocalIA(
          // Uma regra condicional sempre prevalece sobre a quantidade fixa
          // que o Gemini eventualmente tenha inferido incorretamente.
          vagas: possuiRegraVagasCondicionais
              ? null
              : regraGemini?.vagas ?? regraFallback.vagas,
          diasPermitidos: diasPermitidosFinais,
          diasProibidos: diasProibidosFinais,
          turnosProibidos: <String>{
            if (regraGemini != null) ...regraGemini.turnosProibidos,
            ...regraFallback.turnosProibidos,
          }.toList(),
          termosExigidosPerfil: regraGemini != null && regraGemini.termosExigidosPerfil.isNotEmpty
              ? regraGemini.termosExigidosPerfil
              : regraFallback.termosExigidosPerfil,
          termosProibidosPerfil: regraGemini != null && regraGemini.termosProibidosPerfil.isNotEmpty
              ? regraGemini.termosProibidosPerfil
              : regraFallback.termosProibidosPerfil,
          locaisOrigemPermitidos: locaisOrigemInterpretados,
          locaisOrigemProibidos: locaisOrigemProibidosInterpretados.toList(),
          locaisCondicaoVagas: locaisCondicaoVagasInterpretados,
          vagasQuandoCondicaoAtendida: vagasCondicionaisAtendida,
          vagasQuandoCondicaoNaoAtendida: vagasCondicionaisNaoAtendida,
        );

        if (_regraLocalTemDados(regraConvertida)) {
          mapaLocais[local.nome] = regraConvertida;
        }

        debugPrint(
          '[ESCALA][DEPENDÊNCIA] Local=${local.nome}; '
              'reutilizacaoSolicitada=$reutilizacaoFoiSolicitada; '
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
              'locaisCondicaoVagas': regraConvertida.locaisCondicaoVagas,
              'vagasQuandoCondicaoAtendida':
              regraConvertida.vagasQuandoCondicaoAtendida,
              'vagasQuandoCondicaoNaoAtendida':
              regraConvertida.vagasQuandoCondicaoNaoAtendida,
            },
            'origem': parsedMap == null ? 'fallback_local' : 'gemini_com_complemento_local',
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
            'vagasQuandoCondicaoAtendida':
            fallback.vagasQuandoCondicaoAtendida,
            'vagasQuandoCondicaoNaoAtendida':
            fallback.vagasQuandoCondicaoNaoAtendida,
          });
        }
      }
    }

    return mapaLocais;
  }

  bool _temRestricaoLocalExclusivo(CheckBoxModeloVoluntario vol) {
    final regraIA = _regrasObservacoesIA[vol.texto];
    if (regraIA != null && regraIA.locaisExclusivos.isNotEmpty) {
      return true;
    }

    String textoPerfil =
    _normalizar("${vol.observacao} ${vol.categoriaVoluntario}");

    bool temTermoExclusivo = textoPerfil.contains('somente') ||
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
    final obsLocalNorm =
    _normalizar("${local.observacaoLocal} ${local.diasLocalObservacao}");

    if (regraLocal != null) {
      if (regraLocal.diasPermitidos.isNotEmpty) {
        if (diaIdentificado.isEmpty) return false;
        final bateuPermitido = regraLocal.diasPermitidos
            .any((d) => _normalizar(d).contains(diaIdentificado));
        if (!bateuPermitido) return false;
      }

      if (diaIdentificado.isNotEmpty &&
          regraLocal.diasProibidos
              .any((d) => _normalizar(d).contains(diaIdentificado))) {
        return false;
      }

      if (regraLocal.turnosProibidos
          .any((t) => _normalizar(t).contains('primeiro')) &&
          ehPrimeiroHorario) {
        return false;
      }

      if (regraLocal.turnosProibidos
          .any((t) => _normalizar(t).contains('segundo')) &&
          ehSegundoHorario) {
        return false;
      }

      return true;
    }

    if (!_textoPossuiObservacaoUtil(obsLocalNorm)) return true;

    final diasMencionados = _extrairDiasDoTexto(obsLocalNorm);

    final temNegacao = obsLocalNorm.contains('nao') ||
        obsLocalNorm.contains('exceto') ||
        obsLocalNorm.contains('fora') ||
        obsLocalNorm.contains('nunca');

    final temExclusividade = obsLocalNorm.contains('somente') ||
        obsLocalNorm.contains('apenas') ||
        RegExp(r'\bso\b').hasMatch(obsLocalNorm);

    if (diaIdentificado.isNotEmpty && diasMencionados.isNotEmpty) {
      if (temExclusividade) {
        // "Somente domingo; nos demais dias não escalar" permite domingo.
        if (!diasMencionados.contains(diaIdentificado)) return false;
      } else if (temNegacao && diasMencionados.contains(diaIdentificado)) {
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

    final perfilNorm =
    _normalizar("${vol.observacao} ${vol.categoriaVoluntario}");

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
        final origens = regra?.locaisOrigemPermitidos ?? const <String>[];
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
          "Verifique se há voluntários, locais e datas cadastrados.");
      return;
    }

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

    _debugGemini(
      'RESUMO FINAL DAS REGRAS APLICADAS NO SORTEIO',
      {
        'quantidadeVoluntariosComRegrasIA': _regrasObservacoesIA.length,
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
            },
        },
      },
    );

    final voluntariosEmbaralhados =
    List<CheckBoxModeloVoluntario>.from(nomeVoluntarios)..shuffle(random);

    Map<String, int> contagemGeralEscalas = {
      for (var v in voluntariosEmbaralhados) v.texto: 0
    };

    Map<String, Map<String, int>> contagemPorLocal = {
      for (var v in voluntariosEmbaralhados) v.texto: {}
    };

    // Datas únicas por voluntário e mês. Uma reutilização autorizada em outro
    // local na mesma data continua contando como uma única escala mensal.
    final Map<String, Map<String, Set<String>>> datasEscaladasPorVoluntarioPorMes = {};

    await _atualizarEtapaCarregamento('Organizando a ordem dos locais...');
    final locaisEmOrdem = _ordenarLocaisPorDependencia(
      locaisSorteioVoluntarios,
    );

    await _atualizarEtapaCarregamento('Realizando o sorteio dos voluntários...');
    for (int indiceData = 0;
    indiceData < intervaloTrabalho.length;
    indiceData++) {
      final datas = intervaloTrabalho[indiceData];
      final chavesCalendario = _extrairChavesCalendario(datas);
      final mesAtual = chavesCalendario?['mes'] ?? '';
      final diaAtual = chavesCalendario?['dia'] ?? '';
      if (chavesCalendario == null && _regrasObservacoesIA.values.any(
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

        // A classificação do horário usa exclusivamente o nome do local.
        // Ex.: pulpito_01 = primeiro; pulpito_02 = segundo.
        final ehPrimeiroHorario = _localEhPrimeiroHorario(local.nome);
        final ehSegundoHorario = _localEhSegundoHorario(local.nome);
        debugPrint(
          '[ESCALA][TURNO][LOCAL] ${local.nome} => '
              '${ehPrimeiroHorario ? "PRIMEIRO" : ehSegundoHorario ? "SEGUNDO" : "SEM SUFIXO DE HORÁRIO"}',
        );

        final localAberto = _localPermiteDiaETurno(
          local: local,
          diaIdentificado: diaIdentificado,
          ehPrimeiroHorario: ehPrimeiroHorario,
          ehSegundoHorario: ehSegundoHorario,
        );

        if (!localAberto) {
          // O local fechado/indisponível recebe um único marcador, mesmo
          // quando a configuração informa duas ou mais vagas.
          resultadosPorLocal[nomeLocal] = 'Sem voluntário';
          continue;
        }

        if (ehLocalDependente) {
          debugPrint(
            '[ESCALA] Local "$nomeLocal" permite reutilizar voluntário já escalado em pelo menos um destes locais: $locaisOrigemPermitidos. '
                'Origens proibidas: ${regraDependencia?.locaisOrigemProibidos ?? const <String>[]}',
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
          );

          if (escolhido == 'Sem voluntário') {
            // Não repete o texto para cada vaga vazia. Se uma vaga ficou sem
            // candidato, registra o marcador apenas uma vez e encerra o loop.
            if (!selecionadosNesteLocal.contains('Sem voluntário')) {
              selecionadosNesteLocal.add('Sem voluntário');
            }
            if (ehLocalDependente && vaga == 0) {
              debugPrint(
                '[ESCALA] Nenhum voluntário elegível para "$nomeLocal". '
                    'É necessário que alguém já esteja escalado em pelo menos um destes locais: $locaisOrigemPermitidos, e também cumpra as demais restrições.',
              );
            }
            break;
          }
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

          if (ehLocalDependente) {
            final origensQueJustificaram = locaisOrigemPermitidos.where((origem) =>
                (locaisEscaladosPorVoluntario[escolhido] ?? <String>{})
                    .any((jaEscalado) =>
                _normalizar(jaEscalado) == _normalizar(origem))).toList();
            debugPrint(
              '[ESCALA] REUTILIZAÇÃO AUTORIZADA: "$escolhido" foi selecionado para "$nomeLocal". '
                  'Já estava escalado em: $origensQueJustificaram. Não consta em origem proibida.',
            );
          }
        }

        resultadosPorLocal[nomeLocal] = selecionadosNesteLocal.join(' e ');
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
  }) {
    final String nomeLocal = local.nome;

    final regraLocal = _regrasLocaisIA[nomeLocal];
    final locaisOrigemPermitidos =
        regraLocal?.locaisOrigemPermitidos ?? const <String>[];
    final locaisOrigemProibidos =
        regraLocal?.locaisOrigemProibidos ?? const <String>[];
    final ehLocalDependente = locaisOrigemPermitidos.isNotEmpty;

    if (ehLocalDependente) {
      final bloqueadosPelaOrigem = listaVoluntarios.where((vol) {
        final locaisJaEscalados =
            locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};
        return locaisOrigemProibidos.any((proibido) =>
            locaisJaEscalados.any((jaEscalado) =>
            _normalizar(jaEscalado) == _normalizar(proibido)));
      }).map((vol) => vol.texto).toList();
      debugPrint(
        '[ESCALA][DEPENDÊNCIA] Avaliando "$nomeLocal"; '
            'origens aceitas=$locaisOrigemPermitidos; '
            'origens proibidas=$locaisOrigemProibidos; '
            'voluntários bloqueados pelas origens proibidas=$bloqueadosPelaOrigem',
      );
    }

    List<CheckBoxModeloVoluntario> elegiveisHoje = listaVoluntarios.where((vol) {
      final locaisJaEscalados =
          locaisEscaladosPorVoluntario[vol.texto] ?? const <String>{};

      // Uma origem explicitamente proibida sempre prevalece, mesmo se o
      // voluntário também estiver escalado em uma das origens permitidas.
      final estaEmOrigemProibida = locaisOrigemProibidos.any((proibido) {
        return locaisJaEscalados.any(
              (jaEscalado) => _normalizar(jaEscalado) == _normalizar(proibido),
        );
      });
      if (estaEmOrigemProibida) return false;

      // Ninguém pode ocupar duas vagas do mesmo local.
      if (locaisJaEscalados.any(
            (nome) => _normalizar(nome) == _normalizar(nomeLocal),
      )) {
        return false;
      }

      if (ehLocalDependente) {
        // Exceção controlada: permite reutilizar somente quem já foi
        // escalado em pelo menos um local de origem reconhecido pela IA.
        final jaEstaEmUmaOrigem = locaisOrigemPermitidos.any((origem) {
          return locaisJaEscalados.any(
                (jaEscalado) => _normalizar(jaEscalado) == _normalizar(origem),
          );
        });
        if (!jaEstaEmUmaOrigem) return false;
      } else if (locaisJaEscalados.isNotEmpty) {
        // Regra normal: não repetir voluntário em locais diferentes no dia.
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

    if (elegiveisHoje.isEmpty) {
      return "Sem voluntário";
    }

    // Voluntários com limite mensal que ainda não foram escalados neste mês
    // ganham prioridade no início de cada novo mês. Isso evita que a contagem
    // global do período os deixe esquecidos nos meses seguintes.
    final aindaNaoEscaladosNesteMes = elegiveisHoje.where((vol) {
      final limite = _regrasObservacoesIA[vol.texto]?.maximoEscalasPorMes;
      if (limite == null || mesAtual.isEmpty || diaAtual.isEmpty) return false;
      final datasDoMes = datasEscaladasPorVoluntarioPorMes[vol.texto]?[mesAtual] ??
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

    List<CheckBoxModeloVoluntario> nuncaEscalados = elegiveisHoje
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
      if (diaIdentificado.isEmpty || !diasPermitidos.contains(diaIdentificado)) {
        return false;
      }
    }

    if (!_localPermiteVoluntario(vol, local)) {
      return false;
    }

    final regraIA = _regrasObservacoesIA[vol.texto];
    // Horário é identificado pelo sufixo do nome do local, nunca pelo texto
    // da observação: 01 = primeiro e 02 = segundo.
    final ehPrimeiroHorario = _localEhPrimeiroHorario(local.nome);
    final ehSegundoHorario = _localEhSegundoHorario(local.nome);
    final turnosBloqueados = regraIA?.turnosProibidos
        .map(_normalizar)
        .toSet() ??
        <String>{};
    final somenteSegundo = _somenteSegundoHorario(vol.observacao) ||
        (turnosBloqueados.contains('primeiro') &&
            !turnosBloqueados.contains('segundo'));
    final somentePrimeiro = _somentePrimeiroHorario(vol.observacao) ||
        (turnosBloqueados.contains('segundo') &&
            !turnosBloqueados.contains('primeiro'));

    // Uma restrição exclusiva exige que o local identifique explicitamente
    // o turno. Um local sem marcador 01/02 não é tratado como segundo horário.
    if (somenteSegundo && !ehSegundoHorario) {
      debugPrint(
        '[ESCALA][TURNO] ${vol.texto} não pode ser escalado em "${local.nome}": '
            'observação exige somente o segundo horário e o local não está '
            'identificado como segundo horário.',
      );
      return false;
    }
    if (somentePrimeiro && !ehPrimeiroHorario) {
      debugPrint(
        '[ESCALA][TURNO] ${vol.texto} não pode ser escalado em "${local.nome}": '
            'observação exige somente o primeiro horário e o local não está '
            'identificado como primeiro horário.',
      );
      return false;
    }

    if (regraIA != null) {
      if (diaIdentificado.isNotEmpty &&
          regraIA.diasProibidos
              .any((d) => _normalizar(d).contains(diaIdentificado))) {
        return false;
      }

      if (regraIA.turnosProibidos
          .any((t) => _normalizar(t).contains('primeiro')) &&
          ehPrimeiroHorario) {
        return false;
      }

      if (regraIA.turnosProibidos
          .any((t) => _normalizar(t).contains('segundo')) &&
          ehSegundoHorario) {
        return false;
      }

      if (regraIA.locaisProibidos
          .any((l) => _normalizar(l) == localLimpo)) {
        return false;
      }

      if (regraIA.locaisExclusivos.isNotEmpty) {
        bool permitidoNaIA = regraIA.locaisExclusivos
            .any((l) => _normalizar(l) == localLimpo);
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

    bool restricaoNaoPrimeiro = textoPerfil.contains('nao primeiro') ||
        textoPerfil.contains('nao_primeiro');
    bool restricaoSomentePrimeiro = textoPerfil.contains('somente primeiro') ||
        textoPerfil.contains('apenas primeiro') ||
        RegExp(r'\bso primeiro\b').hasMatch(textoPerfil);

    bool restricaoNaoSegundo = textoPerfil.contains('nao segundo') ||
        textoPerfil.contains('nao_segundo');
    bool restricaoSomenteSegundo = textoPerfil.contains('somente segundo') ||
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

      List<String> palavrasLocalAtual = localLimpo
          .split(RegExp(r'\s+'))
          .where((p) => p.length > 2)
          .toList();

      for (String palavra in palavrasLocalAtual) {
        if (textoPerfil.contains(palavra)) {
          bateuComLocalAtual = true;
          break;
        }
      }

      if (!bateuComLocalAtual) {
        if ((localLimpo.contains('oferta') || localLimpo.contains('recolher')) &&
            (textoPerfil.contains('oferta') || textoPerfil.contains('recolher'))) {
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
      await _atualizarEtapaCarregamento(
        'Salvando a escala no Firebase...',
      );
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
      nomeEscalaFormatada = nomeEscala.text
          .trim()
          .replaceAll(RegExp(r'\s+'), '_')
          .toLowerCase();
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

  @override
  Widget build(BuildContext context) {
    double larguraTela = MediaQuery.of(context).size.width;
    double alturaTela = MediaQuery.of(context).size.height;
    return Theme(
      data: estilo.estiloGeral,
      child: GestureDetector(
        onTap: () {
          FocusScope.of(context).requestFocus(FocusNode());
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (exibirWidgetCarregamento) {
              return _TelaCarregamentoEscala(
                etapa: etapaCarregamento,
                avisoGemini: avisoGeminiCarregamento,
              );
            } else {
              return Scaffold(
                appBar: AppBar(
                  title: Text(Textos.btnCriarEscala),
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      PassarPegarDados.passarIntervaloTrabalho([]);
                      Navigator.pushReplacementNamed(
                        context,
                        Constantes.rotaTelaSelecaoIntervaloTrabalho,
                      );
                    },
                    icon: const Icon(Icons.arrow_back_ios),
                  ),
                ),
                body: Container(
                  color: Colors.white,
                  width: larguraTela,
                  height: alturaTela,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10.0),
                          child: Text(
                            Textos.telaGerarEscalaDescricao,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                        Column(
                          children: [
                            Form(
                              key: validacaoFormulario,
                              child: SizedBox(
                                width: Platform.isWindows ? 300 : 200,
                                child: TextFormField(
                                  decoration: InputDecoration(
                                    hintText: Textos.labelTextFieldCampo,
                                  ),
                                  controller: nomeEscala,
                                  onFieldSubmitted: (value) {
                                    chamarFazerSorteio();
                                  },
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return Textos.erroCampoVazio;
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ),
                            WidgetAjustarHorario(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                bottomNavigationBar: Container(
                  color: Colors.white,
                  height: 100,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 100,
                        height: 40,
                        child: FloatingActionButton(
                          heroTag: null, // Evita conflito de Hero com outros FloatingActionButtons.
                          onPressed: () {
                            chamarFazerSorteio();
                          },
                          child: Text(
                            Textos.btnCriarEscala,
                            style: const TextStyle(color: Colors.black),
                          ),
                        ),
                      ),
                      BarraNavegacao(),
                    ],
                  ),
                ),
              );
            }
          },
        ),
      ),
    );
  }
}
