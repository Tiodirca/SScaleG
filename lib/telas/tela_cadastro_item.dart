import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';
import 'package:sscaleg/widgets/widget_opcoes_data.dart';

@immutable
class TelaCadastroItem extends StatefulWidget {
  const TelaCadastroItem({
    super.key,
    required this.nomeTabela,
    required this.idTabelaSelecionada,
  });

  final String nomeTabela;
  final String idTabelaSelecionada;

  @override
  State<TelaCadastroItem> createState() => _TelaCadastroItemState();
}

class _TelaCadastroItemState extends State<TelaCadastroItem> {
  Estilo estilo = Estilo();
  bool exibirTelaCarregamento = false;
  bool exibirTelaOpcaoData = false;
  String horarioTroca = "";
  bool exibirTrocaTurno = false;
  bool exibirWidgetCarregamento = false;
  // Impede que dois toques rápidos iniciem gravações simultâneas.
  bool _salvando = false;
  // Protege também quando a primeira gravação termina antes do segundo toque.
  Map<String, dynamic>? _ultimoCadastroConcluido;
  DateTime? _ultimoCadastroConcluidoEm;
  String nomeDigitado = "";
  String dataFormatada = "";
  int contadorTimerPicker = 0;
  Map itensRecebidosCabecalhoLinha = {};
  Map<dynamic, dynamic> itemDigitado = {};
  TimeOfDay? horarioTimePicker = const TimeOfDay(hour: 19, minute: 00);
  DateTime dataSelecionada = DateTime.now();
  final _formKeyFormulario = GlobalKey<FormState>();
  String uidUsuario = "";
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoEscalas;
  String nomeDocumentoFireBase = Constantes.fireBaseDadosCadastrados;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.immersiveSticky,
      overlays: [SystemUiOverlay.bottom],
    );

    uidUsuario =
        PassarPegarDados.recuperarInformacoesUsuario().entries.first.value;
    dataFormatada = "${formatarData(dataSelecionada)} ";
    recuperarHorarioTroca();
    carregarCampos();
  }

  void carregarCampos() {
    itensRecebidosCabecalhoLinha = Map.from(PassarPegarDados.recuperarItens());
    itensRecebidosCabecalhoLinha.removeWhere((key, value) {
      return key.toString().contains(Constantes.editar);
    });
    itensRecebidosCabecalhoLinha.removeWhere((key, value) {
      return key.toString().contains(Constantes.excluir);
    });
    carregarLabelCampos();
  }

  void carregarLabelCampos() {
    setState(() {
      itensRecebidosCabecalhoLinha.forEach((key, value) {
        if (!(key.toString().contains(Constantes.dataCulto) ||
            key.toString().contains(Constantes.horarioTrabalho))) {
          itemDigitado[key.toString()] = value.toString();
        }
      });
    });
  }

  Widget botoesSwitch(String label, bool valorBotao) => Row(
    children: [
      Text(label),
      Switch(
        inactiveThumbColor: PaletaCores.corAzulEscuro,
        value: valorBotao,
        onChanged: (bool valor) {
          setState(() {
            exibirTrocaTurno = !exibirTrocaTurno;
            recuperarHorarioTroca();
          });
        },
      ),
    ],
  );

  @override
  void dispose() {
    PassarPegarDados.passarDataComComplemento("");
    PassarPegarDados.passarCamposItem([]);
    super.dispose();
  }

  void redirecionarTelaCadastroNovoCampo() {
    if (!mounted) return;
    var dados = <String, dynamic>{};
    PassarPegarDados.passarItens(Map.from(itensRecebidosCabecalhoLinha));
    PassarPegarDados.passarIdAtualizarSelecionado("");
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    dados[Constantes.rotaArgumentoTipoTelaAnteriorCadastroCampoNovo] =
        Constantes.tipoTelaAnteriorCadastroItem;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaCadastroCampoNovo,
      arguments: dados,
    );
  }

  void redirecionarTelaRemoverCampos() {
    if (!mounted) return;
    var dados = <String, dynamic>{};
    PassarPegarDados.passarItens(Map.from(itensRecebidosCabecalhoLinha));
    PassarPegarDados.passarIdAtualizarSelecionado("");
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    dados[Constantes.rotaArgumentoTipoTelaAnteriorCadastroCampoNovo] =
        Constantes.tipoTelaAnteriorCadastroItem;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaRemoverCampos,
      arguments: dados,
    );
  }

  Future<void> recuperarHorarioTroca() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String horarioSemana =
        prefs.getString(Constantes.sharePreferencesAjustarHorarioSemana) ?? '';
    String horarioFinalSemana =
        prefs.getString(Constantes.sharePreferencesAjustarHorarioFinalSemana) ??
            '';
    String horarioTrocaTurnoSemana =
        prefs.getString(Constantes.sharePreferencesTrocaHorarioSemana) ?? '';
    String horarioTrocaTurnoFinalSemana =
        prefs.getString(Constantes.sharePreferencesTrocaHorarioFinalSemana) ??
            '';
    if (!mounted) return;
    if (dataFormatada.contains(Constantes.diaSabado.toLowerCase()) ||
        dataFormatada.contains(Constantes.diaDomingo.toLowerCase())) {
      setState(() {
        if (exibirTrocaTurno) {
          horarioTroca = "$horarioFinalSemana $horarioTrocaTurnoFinalSemana";
        } else {
          horarioTroca = horarioFinalSemana;
        }
      });
    } else {
      setState(() {
        if (exibirTrocaTurno) {
          horarioTroca = "$horarioSemana $horarioTrocaTurnoSemana";
        } else {
          horarioTroca = horarioSemana;
        }
      });
    }
    formatarHorario(horarioTroca);
  }

  void formatarHorario(String horarioRecuperado) {
    final horarioLimpo = horarioRecuperado
        .replaceAll(Textos.widgetAjustarHorarioInicio, "")
        .trim();

    if (horarioLimpo.isEmpty) return;

    final primeiroHorario = horarioLimpo.split(RegExp(r'\s+')).first;

    try {
      final conversaoHorarioPData = DateFormat(
        "HH:mm",
      ).parseStrict(primeiroHorario);
      setState(() {
        horarioTimePicker = TimeOfDay.fromDateTime(conversaoHorarioPData);
      });
    } on FormatException {
      // Mantém o horarioTimePicker padrão caso venha fora do formato HH:mm
    }
  }

  String formatarData(DateTime data) {
    String dataFormatada = DateFormat("dd/MM/yyyy EEEE", "pt_BR").format(data);
    return dataFormatada;
  }

  void redirecionarTelaAnterior() {
    if (!mounted) return;
    var dados = <String, dynamic>{};
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaEscalaDetalhada,
      arguments: dados,
    );
  }

  void verificarCarregamentoDadosConcluido() {
    if (!mounted) return;
    String dados =
    PassarPegarDados.recuperarConfirmacaoSelecaoDataComplemento();
    if (dados.isEmpty) {
      Timer(const Duration(seconds: 1), () {
        verificarCarregamentoDadosConcluido();
      });
    } else if (dados.contains(Constantes.confirmacaoSelecaoDataComplemento)) {
      if (mounted) {
        setState(() {
          if (PassarPegarDados.recuperarDataComComplemento().isNotEmpty) {
            dataFormatada = PassarPegarDados.recuperarDataComComplemento();
          }
          PassarPegarDados.passarConfirmacaoSelecaoDataComplemento("");
          exibirTelaOpcaoData = false;
        });
      }
    }
  }

  void chamarAdicionarItens() {
    // A trava é verificada antes de alterar os dados do formulário.
    if (_salvando) return;

    itemDigitado[Constantes.dataCulto] = dataFormatada;
    itemDigitado[Constantes.horarioTrabalho] = horarioTroca;
    cadastrarItens(widget.idTabelaSelecionada);
  }

  Future<void> cadastrarItens(String idDocumentoFirebase) async {
    // Atribuição síncrona: um segundo toque é barrado mesmo antes
    // de o Flutter redesenhar a tela de carregamento.
    if (_salvando) return;
    _salvando = true;

    try {
      if (!mounted) return;

      // Salva uma cópia dos dados deste envio, sem depender de alterações
      // posteriores no mapa utilizado pelo formulário.
      final dadosParaSalvar = criarMapCompativel(Map.from(itemDigitado));

      // Em conexões rápidas, a primeira gravação pode terminar antes que
      // o segundo toque seja processado. Bloqueia o mesmo conteúdo por 3 s,
      // sem impedir o cadastro de uma escala diferente.
      final mesmoCadastroRecente =
          _ultimoCadastroConcluido != null &&
              _ultimoCadastroConcluidoEm != null &&
              DateTime.now().difference(_ultimoCadastroConcluidoEm!) <
                  const Duration(seconds: 3) &&
              _mapasIguais(_ultimoCadastroConcluido!, dadosParaSalvar);

      if (mesmoCadastroRecente) return;

      setState(() {
        exibirWidgetCarregamento = true;
      });

      final db = FirebaseFirestore.instance;
      await db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase)
          .doc(idDocumentoFirebase)
          .collection(nomeDocumentoFireBase)
          .doc()
          .set(dadosParaSalvar);

      if (!mounted) return;

      // Memoriza apenas depois de uma gravação confirmada pelo Firestore.
      _ultimoCadastroConcluido = Map<String, dynamic>.from(dadosParaSalvar);
      _ultimoCadastroConcluidoEm = DateTime.now();

      setState(() {
        itemDigitado.removeWhere((key, value) {
          return key.toString().contains(Constantes.dataCulto);
        });
        itemDigitado.removeWhere((key, value) {
          return key.toString().contains(Constantes.horarioTrabalho);
        });
        exibirWidgetCarregamento = false;
      });

      chamarExibirMensagemSucesso();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        exibirWidgetCarregamento = false;
      });

      chamarExibirMensagemErro(e.toString());
    } finally {
      // Libera um novo cadastro somente depois que a tentativa atual terminar.
      _salvando = false;
    }
  }

  void chamarExibirMensagemErro(String erro) {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoErro,
      erro,
      context,
    );
  }

  void chamarExibirMensagemSucesso() {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoSucesso,
      Textos.notificacaoSucesso,
      context,
    );
  }

  Map<String, dynamic> criarMapCompativel(Map escala) {
    Map<String, dynamic> itemFinal = {};
    escala.forEach((key, value) {
      itemFinal[key.toString()] = value.toString();
    });
    return itemFinal;
  }

  bool _mapasIguais(Map<String, dynamic> primeiro, Map<String, dynamic> segundo) {
    if (primeiro.length != segundo.length) return false;

    for (final entrada in primeiro.entries) {
      if (!segundo.containsKey(entrada.key) ||
          segundo[entrada.key] != entrada.value) {
        return false;
      }
    }

    return true;
  }

  Widget botoesIcones(
      IconData icone,
      double tamanhoBotao,
      Color corBotao,
      String legenda,
      ) => SizedBox(
    height: tamanhoBotao,
    width: tamanhoBotao,
    child: FloatingActionButton(
      tooltip: legenda,
      heroTag: icone.toString(),
      elevation: 0,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: corBotao),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
      ),
      onPressed: () async {
        if (icone == Constantes.iconeMudarHorario) {
          exibirTimePicker();
        } else if (icone == Constantes.iconeDataCulto) {
          exibirDataPicker();
        }
      },
      child: Icon(icone, color: PaletaCores.corAzulEscuro, size: 30),
    ),
  );

  Widget camposFormulario(double larguraTela, String label) => Container(
    padding: const EdgeInsets.only(
      left: 5.0,
      top: 5.0,
      right: 5.0,
      bottom: 5.0,
    ),
    child: TextFormField(
      initialValue: itemDigitado[label],
      onChanged: (value) {
        itemDigitado[label] = value;
      },
      keyboardType: TextInputType.text,
      decoration: InputDecoration(labelText: label.replaceAll("_", " ")),
    ),
  );

  Widget botoesAcoes(String nomeBotao) => SizedBox(
    height: 40,
    width: nomeBotao == Textos.btnOpcaoData ? 140 : 110,
    child: FloatingActionButton(
      heroTag: nomeBotao,
      onPressed: () async {
        if (nomeBotao == Textos.btnSalvar) {
          if (_salvando) return;
          if (_formKeyFormulario.currentState!.validate()) {
            chamarAdicionarItens();
          }
        } else if (nomeBotao == Textos.btnAdicionarCampo) {
          redirecionarTelaCadastroNovoCampo();
        } else if (nomeBotao == Textos.btnRemoverCampo) {
          redirecionarTelaRemoverCampos();
        } else if (nomeBotao == Textos.btnOpcaoData) {
          setState(() {
            exibirTelaOpcaoData = true;
            PassarPegarDados.passarDataComComplemento("");
            PassarPegarDados.passarConfirmacaoSelecaoDataComplemento("");
            verificarCarregamentoDadosConcluido();
          });
        }
      },
      child: Text(
        nomeBotao,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black),
      ),
    ),
  );

  Future<void> exibirTimePicker() async {
    TimeOfDay? novoHorario = await showTimePicker(
      context: context,
      helpText:
      contadorTimerPicker == 1
          ? Textos.descricaoTimePickerHorarioTroca
          : Textos.descricaoTimePickerHorarioInicial,
      initialTime: horarioTimePicker!,
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.light(
              primary: Colors.white,
              onPrimary: PaletaCores.corCastanho,
              surface: PaletaCores.corAzulEscuro,
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (novoHorario != null && mounted) {
      setState(() {
        horarioTimePicker = novoHorario;
        if (exibirTrocaTurno) {
          acaoTimerPickerTrocaTurno();
        } else {
          horarioTroca = MetodosAuxiliares.formatarHorarioAjuste(
            horarioTimePicker!,
            exibirTrocaTurno,
          );
        }
      });
    }
  }

  void acaoTimerPickerTrocaTurno() {
    contadorTimerPicker++;
    if (contadorTimerPicker == 1) {
      horarioTroca = MetodosAuxiliares.formatarHorarioAjuste(
        horarioTimePicker!,
        false,
      );
      exibirTimePicker();
    } else {
      String horarioTrocaFormatado = MetodosAuxiliares.formatarHorarioAjuste(
        horarioTimePicker!,
        true,
      );
      horarioTroca = "$horarioTroca $horarioTrocaFormatado";
      contadorTimerPicker = 0;
    }
  }

  void exibirDataPicker() {
    showDatePicker(
      helpText: Textos.descricaoDataPicker,
      context: context,
      initialDate: dataSelecionada,
      firstDate: DateTime(2001),
      lastDate: DateTime(2222),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.light(
              primary: Colors.white,
              onPrimary: PaletaCores.corCastanho,
              surface: PaletaCores.corAzulEscuro,
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    ).then((date) {
      if (!mounted) return;
      setState(() {
        if (date != null) {
          dataSelecionada = date;
        }
      });
      dataFormatada = "${formatarData(dataSelecionada)} ";
      recuperarHorarioTroca();
    });
  }

  @override
  Widget build(BuildContext context) {
    double alturaTela = MediaQuery.of(context).size.height;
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
              return TelaCarregamento(status: Textos.telaCarregamentoAguarde);
            } else if (exibirTelaOpcaoData) {
              return WidgetOpcoesData(dataSelecionada: dataFormatada);
            } else {
              return Scaffold(
                appBar: AppBar(
                  title: Text(Textos.telaCadastroTitulo),
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      redirecionarTelaAnterior();
                    },
                    icon: const Icon(Icons.arrow_back_ios),
                  ),
                ),
                body: Container(
                  color: Colors.white,
                  width: larguraTela,
                  height: alturaTela,
                  child: SingleChildScrollView(
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        vertical: 0,
                        horizontal: 0,
                      ),
                      width: larguraTela,
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 10.0,
                            ),
                            width: larguraTela,
                            child: Text(
                              Textos.descricaoTabelaSelecionada +
                                  widget.nomeTabela,
                              textAlign: TextAlign.end,
                            ),
                          ),
                          SizedBox(
                            width: larguraTela,
                            child: Text(
                              Textos.telaCadastroDescricao,
                              style: const TextStyle(fontSize: 18),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              botoesIcones(
                                Constantes.iconeDataCulto,
                                40,
                                PaletaCores.corCastanho,
                                Textos.btnData,
                              ),
                              botoesAcoes(Textos.btnOpcaoData),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  botoesSwitch(
                                    Textos.trocaTurno,
                                    exibirTrocaTurno,
                                  ),
                                  botoesIcones(
                                    Constantes.iconeMudarHorario,
                                    40,
                                    PaletaCores.corCastanho,
                                    Textos.btnHorarioTrocaTurno,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              SizedBox(
                                width: 250,
                                child: Text(
                                  Textos.descricaoDataSelecionada +
                                      dataFormatada,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              SizedBox(
                                width: 150,
                                child: Text(
                                  horarioTroca,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                          Form(
                            key: _formKeyFormulario,
                            child: Container(
                              padding: const EdgeInsets.only(bottom: 10),
                              width: larguraTela,
                              height: alturaTela * 0.47,
                              child: GridView.builder(
                                gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount:
                                  MetodosAuxiliares.quantidadeColunasGridView(
                                    larguraTela,
                                  ),
                                  mainAxisExtent: 70,
                                ),
                                itemCount: itemDigitado.length,
                                itemBuilder: (context, index) {
                                  return camposFormulario(
                                    100,
                                    itemDigitado.keys.elementAt(index),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                bottomNavigationBar: Container(
                  alignment: Alignment.center,
                  color: Colors.white,
                  width: larguraTela,
                  height: 100,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          botoesAcoes(Textos.btnSalvar),
                          botoesAcoes(Textos.btnAdicionarCampo),
                          botoesAcoes(Textos.btnRemoverCampo),
                        ],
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