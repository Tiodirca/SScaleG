import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:syncfusion_flutter_pdf/pdf.dart';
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

class _TelaCarregamentoEscala extends StatelessWidget {
  final String etapa;
  final String avisoGemini;

  const _TelaCarregamentoEscala({required this.etapa, this.avisoGemini = ''});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      (constraints.maxHeight - 40)
                          .clamp(0.0, constraints.maxHeight)
                          .toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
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
                                border: Border.all(
                                  color: const Color(0xFFFFD27A),
                                ),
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
              ),
            );
          },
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
  static const String _geminiApiKeyEnv = String.fromEnvironment(
    'GEMINI_API_KEY',
  );
  static const String _geminiApiKeyLocal = '';

  // Estratégias por tipo de análise: Flash-Lite é mais rápido para regras
  // pessoais simples; Flash 3.8 recebe observações de locais, que costumam
  // conter dependências e condições mais complexas. Ambos têm fallback.
  static const List<String> _modelosGeminiRapidos = [
    'gemini-3.5-flash-lite',
    'gemini-3.8-flash',
  ];
  static const List<String> _modelosGeminiPrecisos = [
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
  ];

  String get _geminiApiKey =>
      _geminiApiKeyEnv.trim().isNotEmpty
          ? _geminiApiKeyEnv
          : _geminiApiKeyLocal;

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

  // PDFs anexados representam escalas de outras funções. O bloqueio é por
  // data exata (yyyy-MM-dd) e nome do voluntário, nunca pelo mês inteiro.
  final List<PlatformFile> _arquivosEscalasPdf = [];

  List<String> get nomesArquivosPdf =>
      _arquivosEscalasPdf.map((arquivo) => arquivo.name).toList();
  final Map<String, Set<String>> _voluntariosJaEscaladosEmPdfPorData = {};

  // Datas em que a resposta visual informou existir função/local, mas não
  // conseguiu associar nenhum nome cadastrado. São exibidas para revisão.
  final Set<String> _datasComFuncaoSemNomeNaRespostaGemini = {};

  // Guarda leituras anteriores do mesmo conteúdo enquanto esta tela estiver
  // aberta. Se o Gemini omitir um nome em uma nova geração, preservamos a
  // associação já confirmada para o mesmo arquivo (mesma assinatura).
  final Map<String, Map<String, Set<String>>>
  _historicoBloqueiosPdfPorAssinatura = {};
  int _quantidadeConflitosEncontradosNosPdfs = 0;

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

    horarioSemana =
        horarioTrocaTurnoSemana.isNotEmpty
            ? '$horarioInicioSemana$horarioTrocaTurnoSemana'
            : horarioInicioSemana;

    horarioFinalSemana =
        horarioTrocaTurnoFinalSemana.isNotEmpty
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

  // Converte valores usados nos logs para tipos aceitos pelo JSON.
  // Set não é serializável diretamente pelo jsonEncode; também convertemos
  // outros Iterable para List para que um erro de log nunca interrompa o sorteio.
  dynamic _prepararDadoParaLog(Object? valor) {
    if (valor == null || valor is String || valor is num || valor is bool) {
      return valor;
    }
    if (valor is DateTime) return valor.toIso8601String();
    if (valor is Map) {
      return <String, dynamic>{
        for (final entrada in valor.entries)
          entrada.key.toString(): _prepararDadoParaLog(entrada.value),
      };
    }
    if (valor is Iterable) {
      return valor.map(_prepararDadoParaLog).toList();
    }
    return valor.toString();
  }

  // Imprime textos longos em blocos para facilitar a visualização no console.
  // A serialização do log é protegida: falha ao registrar dados nunca deve
  // ser confundida com falha da consulta ao Gemini.
  void _debugGemini(String titulo, Object? dados) {
    debugPrint('\n========== $titulo ==========');

    late final String texto;
    if (dados is String) {
      texto = dados;
    } else {
      try {
        texto = JsonEncoder.withIndent(
          '  ',
        ).convert(_prepararDadoParaLog(dados));
      } catch (erro) {
        texto =
            '$dados\n[AVISO] Não foi possível formatar os dados do log: $erro';
      }
    }

    const int tamanhoBloco = 800;
    for (int inicio = 0; inicio < texto.length; inicio += tamanhoBloco) {
      final int fim =
          (inicio + tamanhoBloco < texto.length)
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

    final avisosAtuais =
        avisoGeminiCarregamento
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
    bool priorizarVelocidade = true,
  }) async {
    if (_geminiApiKey.trim().isEmpty) {
      debugPrint(
        '[GEMINI] API key não configurada. Será usada a interpretação local das observações.',
      );
      return null;
    }

    final modelos =
        priorizarVelocidade ? _modelosGeminiRapidos : _modelosGeminiPrecisos;
    debugPrint(
      '[GEMINI] Estratégia=${priorizarVelocidade ? 'velocidade' : 'interpretação detalhada'}; '
      'ordem de modelos=$modelos.',
    );

    for (int indiceModelo = 0; indiceModelo < modelos.length; indiceModelo++) {
      final modelo = modelos[indiceModelo];
      // No máximo uma repetição rápida no modelo principal em erros HTTP
      // temporários. Timeout troca imediatamente para o modelo alternativo.
      final maxTentativas = indiceModelo == 0 ? 2 : 1;
      final timeoutSegundos = modelo == 'gemini-3.5-flash-lite' ? 10 : 14;
      final thinkingLevel =
          modelo == 'gemini-3.5-flash-lite' ? 'MINIMAL' : 'LOW';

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
                        'text':
                            'Você é um classificador rigoroso de regras para escala de voluntários. Extraia todas as restrições explícitas, principalmente turno exclusivo, frequência por mês, dias indisponíveis e locais permitidos/proibidos. Não trate preferência como proibição. Não invente regras. Antes de responder, confira se cada regra do texto foi representada na chave JSON correta. Retorne somente JSON válido.',
                      },
                    ],
                  },
                  'contents': [
                    {
                      'parts': [
                        {'text': prompt},
                      ],
                    },
                  ],
                  'generationConfig': {
                    'responseMimeType': 'application/json',
                    // O JSON esperado é pequeno. Limitar tokens e esforço de
                    // pensamento reduz a latência sem retirar os campos exigidos.
                    'maxOutputTokens': 2048,
                    'thinkingConfig': {'thinkingLevel': thinkingLevel},
                  },
                }),
              )
              .timeout(Duration(seconds: timeoutSegundos));

          if (response.statusCode != 200) {
            _debugGemini('ERRO NA RESPOSTA HTTP DO GEMINI', {
              'modelo': modelo,
              'tentativa': tentativa,
              'statusCode': response.statusCode,
              'body': response.body,
            });

            final erroTemporario = <int>{
              408,
              429,
              500,
              502,
              503,
              504,
            }.contains(response.statusCode);

            if (erroTemporario && tentativa < maxTentativas) {
              final espera = Duration(
                milliseconds: 1500 + random.nextInt(1000),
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

          final cleanJson =
              rawText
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
          // Se "somente" se refere ao horário e a observação libera os demais
          // locais, não aceitar locaisExclusivos inventados pela IA.
          locaisExclusivos:
              exclusividadeEhSomenteDeHorario
                  ? const <String>[]
                  : (regraGemini != null &&
                          regraGemini.locaisExclusivos.isNotEmpty
                      ? regraGemini.locaisExclusivos
                      : regraFallback.locaisExclusivos),
          locaisProibidos:
              regraGemini != null && regraGemini.locaisProibidos.isNotEmpty
                  ? regraGemini.locaisProibidos
                  : regraFallback.locaisProibidos,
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

        final diasPermitidosInterpretados =
            <String>{
              if (regraGemini != null) ...regraGemini.diasPermitidos,
              ...regraFallback.diasPermitidos,
            }.toList();
        final diasPermitidosNormalizados =
            diasPermitidosInterpretados.map(_normalizar).toSet();
        // Se o Gemini devolver o mesmo dia em permitido e proibido, a
        // indicação explícita de funcionamento exclusivo prevalece.
        final diasProibidosInterpretados =
            <String>{
                  if (regraGemini != null) ...regraGemini.diasProibidos,
                  ...regraFallback.diasProibidos,
                }
                .where(
                  (dia) =>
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

  CheckBoxModeloVoluntario? _localizarVoluntarioPorNomePdf(
    String nomeEncontrado,
  ) {
    final nomeNormalizado = _normalizarTextoComparacaoPdf(nomeEncontrado);
    if (nomeNormalizado.isEmpty) return null;

    final correspondenciaCompleta =
        nomeVoluntarios.where((voluntario) {
          return _normalizarTextoComparacaoPdf(voluntario.texto) ==
              nomeNormalizado;
        }).toList();
    if (correspondenciaCompleta.length == 1) {
      return correspondenciaCompleta.first;
    }
    if (correspondenciaCompleta.length > 1) return null;

    // Muitos PDFs exibem apenas o primeiro nome. Só aceitamos essa forma
    // quando ele identifica um único voluntário cadastrado no aplicativo.
    final primeiroNome = nomeNormalizado.split(' ').first;
    final candidatosMesmoPrimeiroNome =
        nomeVoluntarios.where((voluntario) {
          final nomeCadastrado = _normalizarTextoComparacaoPdf(
            voluntario.texto,
          );
          return nomeCadastrado.split(' ').first == primeiroNome;
        }).toList();
    if (candidatosMesmoPrimeiroNome.length == 1) {
      return candidatosMesmoPrimeiroNome.first;
    }
    return null;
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
      chamarExibirMensagemErro('Não foi possível anexar os PDFs: $e');
    }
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
      for (final local in locaisEmOrdem) {
        final nomeLocal = local.nome;
        final vagasLocal = _extrairVagasLocal(local);
        final diaIdentificado = _identificarDiaChave(diaSemanaAtual);
        final regraDependencia = _regrasLocaisIA[nomeLocal];
        final locaisOrigemPermitidos =
            regraDependencia?.locaisOrigemPermitidos ?? const <String>[];
        final ehLocalDependente = locaisOrigemPermitidos.isNotEmpty;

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

        if (ehLocalDependente) {
          debugPrint(
            '[ESCALA] Local "$nomeLocal" exige voluntário já escalado em uma origem: $locaisOrigemPermitidos. '
            'Origens proibidas: ${regraDependencia?.locaisOrigemProibidos ?? const <String>[]}',
          );
        }
        if (permiteReutilizacaoSeNecessario) {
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
            permiteReutilizacaoSeNecessario: permiteReutilizacaoSeNecessario,
          );

          if (escolhido == 'Sem voluntário') {
            // Uma única marcação representa todas as vagas que faltaram.
            // Isso evita "Sem voluntário e Sem voluntário" na tela.
            selecionadosNesteLocal.add('Sem voluntário');
            if (ehLocalDependente && vaga == 0) {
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

          if (ehLocalDependente) {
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
    bool permiteReutilizacaoSeNecessario = false,
  }) {
    final String nomeLocal = local.nome;

    final regraLocal = _regrasLocaisIA[nomeLocal];
    final locaisOrigemPermitidos =
        regraLocal?.locaisOrigemPermitidos ?? const <String>[];
    final locaisOrigemProibidos =
        regraLocal?.locaisOrigemProibidos ?? const <String>[];
    final ehLocalDependente = locaisOrigemPermitidos.isNotEmpty;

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
    if (ehLocalDependente) {
      // Dependência rígida: a observação exige alguém de uma origem específica.
      elegiveisHoje =
          candidatosValidos.where((vol) {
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
      final livres =
          candidatosValidos
              .where(
                (vol) =>
                    (locaisEscaladosPorVoluntario[vol.texto] ??
                            const <String>{})
                        .isEmpty,
              )
              .toList();

      if (livres.isNotEmpty) {
        elegiveisHoje = livres;
      } else if (permiteReutilizacaoSeNecessario) {
        // Plano B autorizado pelo texto do local: só chega aqui quando não
        // existe mais voluntário livre elegível para esta vaga.
        selecionandoPlanoBFallback = true;
        elegiveisHoje =
            candidatosValidos
                .where(
                  (vol) =>
                      (locaisEscaladosPorVoluntario[vol.texto] ??
                              const <String>{})
                          .isNotEmpty,
                )
                .toList();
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
            // Primeira reutilização: prioriza a reserva. Depois que uma pessoa
            // da reserva já foi aproveitada nesta oferta, prioriza outra pessoa
            // que esteja em um local diferente da reserva.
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
          if (limite == null || mesAtual.isEmpty || diaAtual.isEmpty)
            return false;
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

  @override
  Widget build(BuildContext context) {
    double larguraTela = MediaQuery.of(context).size.width;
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
              // Nesta tela não precisamos de transições Hero. Desativá-las
              // evita colisões de tags vindas de botões flutuantes na
              // navegação inferior ou em widgets filhos.
              return HeroMode(
                enabled: false,
                child: Scaffold(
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
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 10.0,
                            ),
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
                                      if (value == null ||
                                          value.trim().isEmpty) {
                                        return Textos.erroCampoVazio;
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                              ),
                              Container(
                                margin: EdgeInsets.only(top: 10),
                                child: ElevatedButton.icon(
                                  onPressed: _selecionarEscalasPdf,
                                  icon: const Icon(Icons.picture_as_pdf),
                                  label: Text(
                                    nomesArquivosPdf.isEmpty
                                        ? 'Anexar Escalas em PDF (Opcional)'
                                        : 'PDFs anexados (${nomesArquivosPdf.length})',
                                  ),
                                ),
                              ),
                              if (nomesArquivosPdf.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12.0,
                                    vertical: 8.0,
                                  ),
                                  child: Text(
                                    'Arquivos: ${nomesArquivosPdf.join(', ')}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: _removerTodosPdfs,
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  label: const Text('Remover todos os PDFs'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.red.shade700,
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                  ),
                                ),
                              ],
                              WidgetAjustarHorario(),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  bottomNavigationBar: Container(
                    color: Colors.white,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 140,
                          height: 40,
                          child: FloatingActionButton(
                            onPressed: chamarFazerSorteio,
                            child: Text(
                              Textos.btnCriarEscala,
                              style: TextStyle(color: Colors.black),
                            ),
                          ),
                        ),
                        BarraNavegacao(),
                      ],
                    ),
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
