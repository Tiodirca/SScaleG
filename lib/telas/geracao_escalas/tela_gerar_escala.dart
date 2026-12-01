import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:sscaleg/Uteis/paleta_cores.dart';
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

part '../../modelo/regras_ia_modelo.dart';
part '../../widgets/tela_carregamento_escala.dart';
part 'package:sscaleg/uteis/geracao_escala/etapas_carregamento_mixin.dart';

part '../../uteis/geracao_escala/integracao_gemini_mixin.dart';
part '../../uteis/geracao_escala/log_escala_mixin.dart';
part '../../uteis/geracao_escala/pdf_escalas_mixin.dart';
part '../../uteis/geracao_escala/regras_ia_mixin.dart';
part '../../uteis/geracao_escala/regras_logica_mixin.dart';
part '../../uteis/geracao_escala/motor_sorteio_mixin.dart';


class TelaGerarEscala extends StatefulWidget {
  const TelaGerarEscala({super.key});

  @override
  State<TelaGerarEscala> createState() => _TelaGerarEscalaState();
}

abstract class _TelaGerarEscalaBase extends State<TelaGerarEscala> {
  // A chave é recebida do arquivo env.json por --dart-define-from-file.
  // Ela não deve ser escrita diretamente neste arquivo Dart.
  // Getters de instância: os geracao_escala acessam essas configurações pela
  // cadeia de composição do State. Membros static não são herdados como
  // propriedades de instância e causavam referências não resolvidas.
  String get _geminiApiKey => const String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  // Estratégias por tipo de análise: Flash-Lite é mais rápido para regras
  // pessoais simples; Flash recebe observações de locais mais complexas.
  List<String> get _modelosGeminiRapidos => const [
    'gemini-3.5-flash-lite',
    'gemini-3.8-flash',
  ];

  List<String> get _modelosGeminiPrecisos => const [
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
  ];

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
        ? '$horarioInicioSemana $horarioTrocaTurnoSemana'
        : horarioInicioSemana;

    horarioFinalSemana =
    horarioTrocaTurnoFinalSemana.isNotEmpty
        ? '$horarioInicioFinalSemana $horarioTrocaTurnoFinalSemana'
        : horarioInicioFinalSemana;
  }

  // Implementação provisória para os tipos intermediários da cadeia de geracao_escala.
  // A tela real sobrescreve
  @override
  Widget build(BuildContext context) {
    throw UnimplementedError(
      'O build deve ser implementado na classe concreta _TelaGerarEscalaState.',
    );
  }
}

// Cadeia de composição: cada mixin acrescenta uma responsabilidade ao State.
// A ordem garante que os módulos de nível superior possam reutilizar os
// recursos dos módulos anteriores sem duplicar lógica.
class _TelaComLog = _TelaGerarEscalaBase with _LogEscalaMixin;
class _TelaComEtapas = _TelaComLog with _EtapasCarregamentoMixin;
class _TelaComGemini = _TelaComEtapas with _IntegracaoGeminiMixin;
class _TelaComRegrasLogicas = _TelaComGemini with _RegrasLogicaMixin;
class _TelaComRegrasIA = _TelaComRegrasLogicas with _RegrasIAMixin;
class _TelaComPdf = _TelaComRegrasIA with _PdfEscalasMixin;
class _TelaComMotor = _TelaComPdf with _MotorSorteioMixin;

class _TelaGerarEscalaState extends _TelaComMotor {
  @override
  Widget build(BuildContext context) {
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
