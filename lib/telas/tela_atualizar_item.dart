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
class TelaAtualizarItem extends StatefulWidget {
  const TelaAtualizarItem({
    super.key,
    required this.nomeTabela,
    required this.idTabelaSelecionada,
  });

  final String nomeTabela;
  final String idTabelaSelecionada;

  @override
  State<TelaAtualizarItem> createState() => _TelaAtualizarItemState();
}

class _TelaAtualizarItemState extends State<TelaAtualizarItem> {
  Estilo estilo = Estilo();
  bool exibirTelaCarregamento = false;
  bool exibirTelaOpcaoData = false;
  String horarioTroca = "";
  bool exibirTrocaTurno = false;
  int contadorTimerPicker = 0;
  bool exibirWidgetCarregamento = false;
  Map itensRecebidosCabecalhoLinha = {};
  String nomeDigitado = "";
  String dataFormatada = "";
  String idItem = "";
  String departamentoData = "";
  Map<dynamic, dynamic> itemDigitado = {};
  TimeOfDay? horarioTimePicker = const TimeOfDay(hour: 19, minute: 00);
  DateTime dataSelecionada = DateTime.now();
  final _formKeyFormulario = GlobalKey<FormState>();
  String uidUsuario = "";
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoEscalas;
  String nomeDocumentoFireBase = Constantes.fireBaseDadosCadastrados;

  static const Set<String> _conectoresMinusculos = {
    'da',
    'de',
    'do',
    'das',
    'dos',
    'e',
  };

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.immersiveSticky,
      overlays: [SystemUiOverlay.bottom],
    );

    uidUsuario =
        PassarPegarDados.recuperarInformacoesUsuario().entries.first.value;
    itensRecebidosCabecalhoLinha = Map.from(PassarPegarDados.recuperarItens());
    idItem = PassarPegarDados.recuperarIdAtualizarSelecionado();

    itensRecebidosCabecalhoLinha.removeWhere((key, value) {
      return key.toString().contains(Constantes.editar);
    });
    itensRecebidosCabecalhoLinha.removeWhere((key, value) {
      return key.toString().contains(Constantes.excluir);
    });

    if (itensRecebidosCabecalhoLinha.isNotEmpty) {
      String data = itensRecebidosCabecalhoLinha.values.elementAt(0).toString();
      try {
        dataSelecionada = DateFormat("dd/MM/yyyy EEEE", "pt_BR").parse(data);
      } catch (_) {
        dataSelecionada = DateTime.now();
      }

      dataFormatada = "${formatarData(dataSelecionada)} ";
      if (itensRecebidosCabecalhoLinha.length > 1) {
        horarioTroca = itensRecebidosCabecalhoLinha.values.elementAt(1).toString();
      }
      if (horarioTroca.contains(Textos.widgetAjustarTrocaHorario)) {
        exibirTrocaTurno = true;
      }

      if (data.contains("(")) {
        departamentoData = data.split("(")[1];
        dataFormatada = "$dataFormatada($departamentoData";
      }
    }

    carregarCampos();
  }

  String _padronizarCapitalizacaoNome(String nome) {
    final limpo = nome.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (limpo.isEmpty || limpo == '-') return limpo;

    final palavras = limpo.toLowerCase().split(' ');
    return palavras
        .asMap()
        .entries
        .map((entry) {
      final int idx = entry.key;
      final String palavra = entry.value;
      if (palavra.isEmpty) return palavra;
      if (idx > 0 && _conectoresMinusculos.contains(palavra)) {
        return palavra;
      }
      return palavra[0].toUpperCase() + palavra.substring(1);
    })
        .join(' ');
  }

  String _padronizarCampoVoluntario(String valor) {
    final normalizado = valor.replaceAll('_', ' ').replaceAll('\n', ' e ');
    final trimmed = normalizado.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isEmpty || trimmed == '-') return trimmed;

    final partes = trimmed.split(
      RegExp(r'\s*(?:/|,|&|\s+e\s+)\s*', caseSensitive: false),
    );
    final partesLimpa =
    partes
        .map((p) => p.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((p) => p.isNotEmpty)
        .toList();

    if (partesLimpa.isEmpty) return trimmed;
    return partesLimpa.map(_padronizarCapitalizacaoNome).join(' e ');
  }

  void carregarCampos() {
    setState(() {
      itensRecebidosCabecalhoLinha.forEach((key, value) {
        if (!(key.toString().contains(Constantes.dataCulto) ||
            key.toString().contains(Constantes.horarioTrabalho))) {
          itemDigitado[key.toString()] = _padronizarCampoVoluntario(
            value.toString(),
          );
        }
      });
    });
  }

  Map _montarCabecalhoAtualizado() {
    final Map atualizado = {};
    atualizado[Constantes.dataCulto] = dataFormatada;
    atualizado[Constantes.horarioTrabalho] = horarioTroca;
    itemDigitado.forEach((key, value) {
      atualizado[key.toString()] = value.toString();
    });
    return atualizado;
  }

  @override
  void dispose() {
    PassarPegarDados.passarDataComComplemento("");
    super.dispose();
  }

  void redirecionarTelaCadastroNovoCampo() {
    if (!mounted) return;
    var dados = <String, dynamic>{};
    PassarPegarDados.passarItens(_montarCabecalhoAtualizado());
    PassarPegarDados.passarIdAtualizarSelecionado(idItem);
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    dados[Constantes.rotaArgumentoTipoTelaAnteriorCadastroCampoNovo] =
    "atualizar_item";
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaCadastroCampoNovo,
      arguments: dados,
    );
  }

  void redirecionarTelaRemoverCampos() {
    if (!mounted) return;
    var dados = <String, dynamic>{};
    PassarPegarDados.passarItens(_montarCabecalhoAtualizado());
    PassarPegarDados.passarIdAtualizarSelecionado(idItem);
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    dados[Constantes.rotaArgumentoTipoTelaAnteriorCadastroCampoNovo] =
    "atualizar_item";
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
    final horarioSemCaracteres = horarioRecuperado
        .replaceAll(Textos.widgetAjustarHorarioInicio, "")
        .trim();
    if (horarioSemCaracteres.isEmpty) return;

    final primeiroHorario = horarioSemCaracteres.split(RegExp(r'\s+')).first;
    try {
      DateTime conversaoHorarioPData = DateFormat("HH:mm").parse(primeiroHorario);
      setState(() {
        horarioTimePicker = TimeOfDay.fromDateTime(conversaoHorarioPData);
      });
    } catch (_) {}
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

  void chamarAtualizarItens() {
    itemDigitado.forEach((key, value) {
      if (!(key.toString().contains(Constantes.dataCulto) ||
          key.toString().contains(Constantes.horarioTrabalho))) {
        itemDigitado[key] = _padronizarCampoVoluntario(value.toString());
      }
    });
    itemDigitado[Constantes.dataCulto] = dataFormatada;
    itemDigitado[Constantes.horarioTrabalho] = horarioTroca;
    atualizarItem(widget.idTabelaSelecionada);
  }

  Future<void> atualizarItem(String idDocumentoFirebase) async {
    setState(() {
      exibirWidgetCarregamento = true;
    });
    try {
      var db = FirebaseFirestore.instance;
      await db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase)
          .doc(idDocumentoFirebase)
          .collection(nomeDocumentoFireBase)
          .doc(idItem)
          .set(criarMapCompativel(itemDigitado));

      if (!mounted) return;
      chamarExibirMensagemSucesso();
      redirecionarTelaAnterior();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro(e.toString());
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

  Widget botoesSwitch(String label, bool valorBotao) => SizedBox(
    width: 180,
    child: Row(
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
    ),
  );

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
    height: 100,
    child: TextFormField(
      onChanged: (value) {
        itemDigitado[label] = value;
      },
      initialValue: itemDigitado[label],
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
        if (nomeBotao == Textos.btnAtualizar) {
          if (_formKeyFormulario.currentState!.validate()) {
            chamarAtualizarItens();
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
                  title: Text(Textos.telaAtualizarItemTitulo),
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
                              Textos.telaAtualizarDescricao,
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
                                    larguraTela,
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
                  width: larguraTela,
                  color: Colors.white,
                  height: 100,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          botoesAcoes(Textos.btnAtualizar),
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