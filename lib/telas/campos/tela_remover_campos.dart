import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:sscaleg/Modelo/check_box_modelo.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

class TelaRemoverCampos extends StatefulWidget {
  const TelaRemoverCampos({
    super.key,
    required this.idDocumento,
    required this.nomeEscala,
    required this.tipoTelaAnterior,
  });

  final String idDocumento;
  final String nomeEscala;
  final String tipoTelaAnterior;

  @override
  State<TelaRemoverCampos> createState() => _TelaRemoverCamposState();
}

class _TelaRemoverCamposState extends State<TelaRemoverCampos> {
  List escalaQuantidadeItensCadastrados = [];
  Estilo estilo = Estilo();
  List<String> listaNomesSelecionados = [];
  bool exibirWidgetTelaCarregamento = true;
  String nomeCampoFormatado = "";
  final validacaoFormulario = GlobalKey<FormState>();
  Map itensRecebidosCabecalhoLinha = {};
  String idItemAtualizar = "";
  List<CheckBoxModelo> listaNomesCadastrados = [];
  int quantidadeNomes = 2;
  TextEditingController nomeAdicionarCampo = TextEditingController(text: "");
  String uidUsuario = "";
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoEscalas;
  String nomeDocumentoFireBase = Constantes.fireBaseDadosCadastrados;

  @override
  void initState() {
    super.initState();
    uidUsuario =
        PassarPegarDados.recuperarInformacoesUsuario().entries.first.value;
    itensRecebidosCabecalhoLinha = Map.from(PassarPegarDados.recuperarItens());
    idItemAtualizar = PassarPegarDados.recuperarIdAtualizarSelecionado();
    realizarBuscaDadosFireBase(widget.idDocumento);
  }

  @override
  void dispose() {
    nomeAdicionarCampo.dispose();
    super.dispose();
  }

  Future<void> realizarBuscaDadosFireBase(String idDocumento) async {
    try {
      var db = FirebaseFirestore.instance;
      final querySnapshot = await db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase)
          .doc(idDocumento)
          .collection(nomeDocumentoFireBase)
          .get();

      if (!mounted) return;

      if (querySnapshot.docs.isNotEmpty) {
        escalaQuantidadeItensCadastrados.clear();
        listaNomesCadastrados.clear();

        for (var documentoFirebase in querySnapshot.docs) {
          Map idDocumentoData = {};
          idDocumentoData[Constantes.idDocumento] = documentoFirebase.id;
          escalaQuantidadeItensCadastrados.addAll([
            idDocumentoData,
            documentoFirebase.data(),
          ]);
        }

        querySnapshot.docs.first.data().keys.toList().forEach((element) {
          if (!(element.toString().contains(Constantes.dataCulto) ||
              element.toString().contains(Constantes.horarioTrabalho))) {
            listaNomesCadastrados.add(CheckBoxModelo(texto: element));
          }
        });

        setState(() {
          exibirWidgetTelaCarregamento = false;
        });
      } else {
        setState(() {
          exibirWidgetTelaCarregamento = false;
        });
        chamarExibirMensagemErro(Textos.erroBaseDadosVazia);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        exibirWidgetTelaCarregamento = false;
      });
      chamarExibirMensagemErro("Erro ao buscar escala : ${e.toString()}");
    }
  }

  Future<void> chamarAtualizarCampoPercorrerLista() async {
    setState(() {
      exibirWidgetTelaCarregamento = true;
    });

    final db = FirebaseFirestore.instance;
    final List<Future<void>> operacoes = [];
    String idDocumentoItem = "";

    for (var element in escalaQuantidadeItensCadastrados) {
      if (element.keys.contains(Constantes.idDocumento)) {
        idDocumentoItem = element.values
            .toString()
            .replaceAll("(", "")
            .replaceAll(")", "");
      } else if (idDocumentoItem.isNotEmpty) {
        final dadosAtualizados = criarMapComTodosOsDados(
          element.entries.toList(),
        );
        operacoes.add(
          db
              .collection(nomeColecaoUsuariosFireBase)
              .doc(uidUsuario)
              .collection(nomeColecaoFireBase)
              .doc(widget.idDocumento)
              .collection(nomeDocumentoFireBase)
              .doc(idDocumentoItem)
              .set(dadosAtualizados),
        );
      }
    }

    try {
      await Future.wait(operacoes);
      if (!mounted) return;
      chamarExibirMensagemSucesso();
      validarRedirecionamentoTela(camposRemovidos: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        exibirWidgetTelaCarregamento = false;
      });
      chamarExibirMensagemErro("Erro ao remover campos : ${e.toString()}");
    }
  }

  Map<String, dynamic> criarMapComTodosOsDados(List<MapEntry> escala) {
    Map<String, dynamic> itemFinal = {};
    for (var element in escala) {
      if (!listaNomesSelecionados.contains(element.key)) {
        itemFinal[element.key] = element.value;
      }
    }
    return itemFinal;
  }

  void chamarRemoverCampo() {
    if (listaNomesSelecionados.isNotEmpty) {
      alertaRemoverCampos(context);
    } else {
      chamarExibirMensagemErro(Textos.erroListaVazia);
    }
  }

  void redirecionarTelaCadastroItem() {
    if (!mounted) return;
    PassarPegarDados.passarItens(Map.from(itensRecebidosCabecalhoLinha));
    PassarPegarDados.passarIdAtualizarSelecionado("");
    var dados = <String, dynamic>{};
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeEscala;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] = widget.idDocumento;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaCadastroItem,
      arguments: dados,
    );
  }

  void redirecionarTelaAtualizarItem() {
    if (!mounted) return;
    PassarPegarDados.passarItens(Map.from(itensRecebidosCabecalhoLinha));
    PassarPegarDados.passarIdAtualizarSelecionado(idItemAtualizar);
    var dados = <String, dynamic>{};
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeEscala;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] = widget.idDocumento;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaAtualizarItem,
      arguments: dados,
    );
  }

  void validarRedirecionamentoTela({bool camposRemovidos = false}) {
    if (camposRemovidos) {
      for (var item in listaNomesSelecionados) {
        itensRecebidosCabecalhoLinha.removeWhere(
              (key, value) => key.toString() == item,
        );
      }
    }

    final bool veioDeAtualizar =
        widget.tipoTelaAnterior == "atualizar_item" ||
            idItemAtualizar.isNotEmpty;

    if (veioDeAtualizar) {
      redirecionarTelaAtualizarItem();
    } else {
      redirecionarTelaCadastroItem();
    }
  }

  void chamarExibirMensagemSucesso() {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoSucesso,
      Textos.notificacaoSucesso,
      context,
    );
  }

  void chamarExibirMensagemErro(String erro) {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoErro,
      erro,
      context,
    );
  }

  Future<void> alertaRemoverCampos(BuildContext context) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(
            Textos.telaRemoverCamposTitulo,
            style: const TextStyle(color: Colors.black),
          ),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                Text(
                  Textos.telaRemoverCamposDescricaoAlerta,
                  style: const TextStyle(color: Colors.black),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Não', style: TextStyle(color: Colors.black)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
            ),
            TextButton(
              child: const Text('Sim', style: TextStyle(color: Colors.black)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                chamarAtualizarCampoPercorrerLista();
              },
            ),
          ],
        );
      },
    );
  }

  Widget checkBoxPersonalizado(CheckBoxModelo checkBoxModel) =>
      CheckboxListTile(
        activeColor: PaletaCores.corAzulEscuro,
        checkColor: PaletaCores.corRosaClaro,
        title: Text(
          checkBoxModel.texto.replaceAll("_", " "),
          style: const TextStyle(fontSize: 18),
        ),
        value: checkBoxModel.checked,
        side: const BorderSide(width: 2, color: PaletaCores.corAzulEscuro),
        onChanged: (value) {
          setState(() {
            checkBoxModel.checked = value!;
            verificarItensSelecionados();
          });
        },
      );

  void verificarItensSelecionados() {
    for (var element in listaNomesCadastrados) {
      if (element.checked == true) {
        if (!(listaNomesSelecionados.contains(element.texto))) {
          listaNomesSelecionados.add(element.texto);
        }
      } else if (element.checked == false) {
        listaNomesSelecionados.remove(element.texto);
      }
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
            if (exibirWidgetTelaCarregamento) {
              return TelaCarregamento(status: Textos.telaCarregamentoAguarde);
            } else {
              return Scaffold(
                appBar: AppBar(
                  title: Text(Textos.telaRemoverCamposTitulo),
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      validarRedirecionamentoTela(camposRemovidos: false);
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
                          width: larguraTela,
                          child: Text(
                            Textos.descricaoTabelaSelecionada +
                                widget.nomeEscala,
                            textAlign: TextAlign.end,
                          ),
                        ),
                        SizedBox(
                          height: alturaTela * 0.65,
                          width: larguraTela,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              if (listaNomesCadastrados.isNotEmpty) {
                                return Column(
                                  children: [
                                    Container(
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 10.0,
                                      ),
                                      width: larguraTela,
                                      child: Text(
                                        textAlign: TextAlign.center,
                                        Textos.telaRemoverCamposDescricao,
                                        style: const TextStyle(fontSize: 18),
                                      ),
                                    ),
                                    Card(
                                      child: SizedBox(
                                        height: alturaTela * 0.5,
                                        width:
                                        Platform.isAndroid || Platform.isIOS
                                            ? larguraTela
                                            : larguraTela * 0.8,
                                        child: ListView(
                                          children: [
                                            ...listaNomesCadastrados.map(
                                                  (e) => checkBoxPersonalizado(e),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              } else {
                                return Container(
                                  margin: const EdgeInsets.all(10.0),
                                  transformAlignment: Alignment.center,
                                  alignment: Alignment.center,
                                  child: Text(
                                    Textos.erroBaseDadosVazia,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 18),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                bottomNavigationBar: Container(
                  height: 160,
                  color: Colors.white,
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.all(20),
                        width: 110,
                        height: 40,
                        child: FloatingActionButton(
                          heroTag: Textos.btnRemoverCampo,
                          onPressed: () {
                            chamarRemoverCampo();
                          },
                          child: Text(
                            Textos.btnRemoverCampo,
                            textAlign: TextAlign.center,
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