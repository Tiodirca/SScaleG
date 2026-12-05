import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

class TelaCadastroCampoNovo extends StatefulWidget {
  const TelaCadastroCampoNovo({
    super.key,
    required this.idDocumento,
    required this.nomeEscala,
    required this.tipoTelaAnterior,
  });

  final String idDocumento;
  final String nomeEscala;
  final String tipoTelaAnterior;

  @override
  State<TelaCadastroCampoNovo> createState() => _TelaCadastroCampoNovoState();
}

class _TelaCadastroCampoNovoState extends State<TelaCadastroCampoNovo> {
  List escalaQuantidadeItensCadastrados = [];
  Estilo estilo = Estilo();
  bool exibirWidgetTelaCarregamento = true;
  String nomeCampoFormatado = "";
  final validacaoFormulario = GlobalKey<FormState>();
  Map itensRecebidosCabecalhoLinha = {};
  String idItemAtualizar = "";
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
        for (var documentoFirebase in querySnapshot.docs) {
          Map idDocumentoData = {};
          idDocumentoData[Constantes.idDocumento] = documentoFirebase.id;
          escalaQuantidadeItensCadastrados.addAll([
            idDocumentoData,
            documentoFirebase.data(),
          ]);
        }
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

  Future<void> chamarAtualizarCampoPercorrerEscala() async {
    setState(() {
      exibirWidgetTelaCarregamento = true;
    });

    nomeCampoFormatado = nomeAdicionarCampo.text
        .trim()
        .replaceAll("-", "")
        .replaceAll(RegExp(r'[0-9]'), "")
        .replaceAll(" ", "_")
        .replaceAll(RegExp(r'[^\w\s]+'), "")
        .toLowerCase();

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
      validarRedirecionamentoTela(campoAdicionado: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        exibirWidgetTelaCarregamento = false;
      });
      chamarExibirMensagemErro("Erro ao adicionar campo : ${e.toString()}");
    }
  }

  Map<String, dynamic> criarMapComTodosOsDados(List<MapEntry> escala) {
    Map<String, dynamic> itemFinal = {};
    for (var element in escala) {
      itemFinal[element.key] = element.value;
    }
    itemFinal[nomeCampoFormatado] = "";
    return itemFinal;
  }

  void validarCampoEChamarAtualizarCampo() {
    if (validacaoFormulario.currentState!.validate()) {
      chamarAtualizarCampoPercorrerEscala();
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

  void validarRedirecionamentoTela({bool campoAdicionado = false}) {
    if (campoAdicionado && nomeCampoFormatado.isNotEmpty) {
      if (!itensRecebidosCabecalhoLinha.containsKey(nomeCampoFormatado)) {
        itensRecebidosCabecalhoLinha[nomeCampoFormatado] = "";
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
                  title: Text(Textos.telaCadastroNovoCampoTitulo),
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      validarRedirecionamentoTela(campoAdicionado: false);
                    },
                    icon: const Icon(Icons.arrow_back_ios),
                  ),
                ),
                body: Container(
                  color: Colors.white,
                  width: larguraTela,
                  height: alturaTela,
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 10.0),
                        width: larguraTela,
                        child: Text(
                          Textos.descricaoTabelaSelecionada + widget.nomeEscala,
                          textAlign: TextAlign.end,
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.all(10),
                        child: Text(
                          Textos.telaCadastroNovoCampoDescricao,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 18),
                        ),
                      ),
                      SizedBox(
                        width: Platform.isIOS || Platform.isAndroid ? 300 : 500,
                        child: Form(
                          key: validacaoFormulario,
                          child: TextFormField(
                            controller: nomeAdicionarCampo,
                            keyboardType: TextInputType.text,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return Textos.erroCampoVazio;
                              }
                              return null;
                            },
                            decoration: InputDecoration(
                              labelText: Textos.telaCadastroCampoNovolabel,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.all(20),
                        width: 110,
                        height: 40,
                        child: FloatingActionButton(
                          heroTag: Textos.btnCadastrar,
                          onPressed: () {
                            validarCampoEChamarAtualizarCampo();
                          },
                          child: Text(
                            Textos.btnCadastrar,
                            style: const TextStyle(color: Colors.black),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                bottomNavigationBar: Container(
                  color: Colors.white,
                  child: BarraNavegacao(),
                ),
              );
            }
          },
        ),
      ),
    );
  }
}