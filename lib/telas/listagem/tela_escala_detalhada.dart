import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

import 'componentes_escala_detalhada.dart';
import 'pesquisa_contagem_voluntarios.dart';

class TelaEscalaDetalhada extends StatefulWidget {
  const TelaEscalaDetalhada({
    super.key,
    required this.nomeTabela,
    required this.idTabelaSelecionada,
  });

  final String nomeTabela;
  final String idTabelaSelecionada;

  @override
  State<TelaEscalaDetalhada> createState() => _TelaEscalaDetalhadaState();
}

class _TelaEscalaDetalhadaState extends State<TelaEscalaDetalhada> {
  Estilo estilo = Estilo();
  bool exibirObservacoes = false;
  bool exibirBarraPesquisa = false;
  bool exibirWidgetCarregamento = true;
  bool exibirOcultarBtnAcao = true;
  List listaEscalaBancoDados = [];
  List listaLinhaEscalaOrdenada = [];
  List<String> listaObservacoesPDF = [];
  List<dynamic> cabecalhoEscala = [];
  List<dynamic> ordemColunasPersonalizada = [];
  List listaIDDocumento = [];
  Map mapExibirCampos = {};
  int contadorBtnFloat = 0;
  int indexSwitch = 0;
  int quantidadeRepeticaoNomePesquisa = 0;
  List<DataColumn> cabecalhoDataColumn = [];
  List<DataRow> linhasDataRow = [];
  String nomeReacar = "";
  bool _focoVindoDaContagem = false;
  final GlobalKey<PesquisaContagemVoluntariosState> _pesquisaContagemKey =
      GlobalKey<PesquisaContagemVoluntariosState>();
  String uidUsuario = "";
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoEscalas;
  String nomeDocumentoFireBase = Constantes.fireBaseDadosCadastrados;

  @override
  void initState() {
    super.initState();
    listaObservacoesPDF = PassarPegarDados.recuperarObservacoesPDF();
    uidUsuario =
        PassarPegarDados.recuperarInformacoesUsuario().entries.first.value;
    Timer(const Duration(seconds: 1), () {
      realizarBuscaDadosFireBase(widget.idTabelaSelecionada);
    });
  }

  limparVariaveis() {
    setState(() {
      listaEscalaBancoDados.clear();
      linhasDataRow.clear();
      cabecalhoEscala.clear();
      cabecalhoDataColumn.clear();
      listaIDDocumento.clear();
    });
  }

  realizarBuscaDadosFireBase(String idDocumento) async {
    setState(() {
      exibirWidgetCarregamento = true;
    });
    limparVariaveis();
    var db = FirebaseFirestore.instance;
    db
        .collection(nomeColecaoUsuariosFireBase)
        .doc(uidUsuario)
        .collection(nomeColecaoFireBase)
        .doc(idDocumento)
        .collection(nomeDocumentoFireBase)
        .get()
        .then(
          (querySnapshot) async {
        if (querySnapshot.docs.isNotEmpty) {
          for (var documentoFirebase in querySnapshot.docs) {
            listaIDDocumento.addAll([
              recuperarIDDocumento(documentoFirebase),
            ]);
            listaEscalaBancoDados.addAll([documentoFirebase.data()]);
          }
          if (listaEscalaBancoDados.isEmpty) {
            setState(() {
              exibirOcultarBtnAcao = false;
              exibirWidgetCarregamento = false;
            });
          } else {
            setState(() {
              percorrerListaRetornadaBancoDados();
              exibirOcultarBtnAcao = true;
              exibirWidgetCarregamento = false;
            });
          }
        } else {
          setState(() {
            exibirOcultarBtnAcao = false;
            exibirWidgetCarregamento = false;
          });
        }
      },
      onError: (e) {
        chamarExibirMensagemErro("Erro ao buscar escala : ${e.toString()}");
      },
    );
  }

  recuperarIDDocumento(var documentoFirebase) {
    Map idDocumentoData = {};
    String dataComHorario = "";
    documentoFirebase.data().forEach((key, value) {
      if (key.toString().contains(Constantes.dataCulto)) {
        dataComHorario = "$value $dataComHorario";
      }
      if (key.toString().contains(Constantes.horarioTrabalho)) {
        dataComHorario = "$dataComHorario$value";
      }
    });
    idDocumentoData[documentoFirebase.id] = dataComHorario;
    return idDocumentoData;
  }

  void _aplicarFiltroVoluntario(String nome, bool veioDaContagem) {
    if (!mounted) return;

    setState(() {
      nomeReacar = nome.trim();
      _focoVindoDaContagem = veioDaContagem;
      linhasDataRow.clear();
      listaLinhaEscalaOrdenada.clear();
      quantidadeRepeticaoNomePesquisa = 0;
      percorrerListaRetornadaBancoDados();
    });
  }

  Future<void> abrirDialogOrdenarColunas() async {
    final List<dynamic> listaTemporaria = List<dynamic>.from(
      ordemColunasPersonalizada,
    );

    final bool? salvou = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: Text(
                Textos.telaEscalaDetalhadaLegandaToolTipOrganizarColunas,
                style: TextStyle(color: Colors.black),
              ),
              content: SizedBox(
                width: 350,
                height: 300,
                child:
                listaTemporaria.isEmpty
                    ? const Center(
                  child: Text(
                    "Não há colunas extras para reordenar.",
                    style: TextStyle(color: Colors.black),
                  ),
                )
                    : ReorderableListView.builder(
                  itemCount: listaTemporaria.length,
                  onReorder: (int oldIndex, int newIndex) {
                    setStateDialog(() {
                      if (newIndex > oldIndex) {
                        newIndex -= 1;
                      }
                      final item = listaTemporaria.removeAt(oldIndex);
                      listaTemporaria.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final chave = listaTemporaria[index];
                    final rotulo =
                    chave
                        .toString()
                        .replaceAll("01_", "")
                        .replaceAll("02_", "")
                        .replaceAll("_", " ")
                        .toUpperCase();
                    return ListTile(
                      key: ValueKey(chave),
                      leading: const Icon(
                        Icons.drag_handle,
                        color: PaletaCores.corAzulEscuro,
                      ),
                      title: Text(
                        rotulo,
                        style: const TextStyle(color: Colors.black),
                      ),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text(
                    "Cancelar",
                    style: TextStyle(color: Colors.black),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text(
                    "Aplicar",
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (salvou == true) {
      setState(() {
        ordemColunasPersonalizada = listaTemporaria;
        linhasDataRow.clear();
        listaLinhaEscalaOrdenada.clear();
        cabecalhoEscala.clear();
        cabecalhoDataColumn.clear();
        quantidadeRepeticaoNomePesquisa = 0;
        percorrerListaRetornadaBancoDados();
      });
    }
  }

  percorrerListaRetornadaBancoDados() {
    Map itemOrdenado = {};
    for (var item in listaEscalaBancoDados) {
      contadorBtnFloat++;
      itemOrdenado = fazerOrdenacaoItemAItemMap(item);
      listaLinhaEscalaOrdenada.add(itemOrdenado);
    }
    listaLinhaEscalaOrdenada = ordenarListaPelaDataEHorario(
      listaLinhaEscalaOrdenada,
    );
    chamarCarregarLinhas(listaLinhaEscalaOrdenada, itemOrdenado);
  }

  fazerOrdenacaoItemAItemMap(var item) {
    return OrganizadorColunas.ordenarItemAItem(
      item,
      ordemColunasPersonalizada,
    );
  }

  chamarCarregarLinhas(List listaLinhaEscalaOrdenada, Map itemOrdenado) {
    for (var element in listaLinhaEscalaOrdenada) {
      List<dynamic> elementos = [];
      chamarCarregarCabecalho(itemOrdenado);
      elementos = element.values.toList();
      elementos.addAll([Constantes.editar, Constantes.excluir]);
      adicionarLinhasNaEscala(elementos);
    }
  }

  ordenarListaPelaDataEHorario(List listaOrdernar) {
    return OrganizadorColunas.ordenarListaPelaDataEHorario(listaOrdernar);
  }

  chamarCarregarCabecalho(Map escalaOrdenadaMap) {
    if (cabecalhoEscala.isEmpty) {
      cabecalhoEscala = escalaOrdenadaMap.keys.toList();
      cabecalhoEscala.addAll([Constantes.editar, Constantes.excluir]);
      carregarCabecalho();
    }
  }

  adicionarLinhasNaEscala(List<dynamic> listaItem) {
    linhasDataRow.addAll([
      DataRow(
        cells: [
          ...listaItem.asMap().entries.map((entry) {
            final int indiceColuna = entry.key;
            final dynamic e = entry.value;

            if (e.toString() == Constantes.editar) {
              return DataCell(
                SizedBox(
                  width: 35,
                  height: 35,
                  child: FloatingActionButton(
                    tooltip: Textos.btnEditar,
                    heroTag: "${Constantes.editar}$contadorBtnFloat",
                    onPressed: () {
                      String dataComHoraItem =
                          "${listaItem[0]} ${listaItem[1]}";
                      for (var elemento in listaIDDocumento) {
                        String dataComHora = elemento.values.toString();
                        if (dataComHora.contains(dataComHoraItem)) {
                          String idDocumento = elemento.keys
                              .toString()
                              .replaceAll("(", "")
                              .replaceAll(")", "");
                          redirecionarTelaAtualizar(listaItem, idDocumento);
                        }
                      }
                    },
                    child: Icon(
                      Constantes.iconeEditar,
                      color: PaletaCores.corAzulEscuro,
                      size: 25,
                    ),
                  ),
                ),
              );
            } else if (e.toString() == Constantes.excluir) {
              return DataCell(
                SizedBox(
                  width: 35,
                  height: 35,
                  child: FloatingActionButton(
                    tooltip: Textos.btnExcluir,
                    heroTag: "${Constantes.excluir}$contadorBtnFloat",
                    onPressed: () {
                      String dataComHoraItem =
                          "${listaItem[0]} ${listaItem[1]}";
                      for (var elemento in listaIDDocumento) {
                        String dataComHora = elemento.values.toString();
                        if (dataComHora.contains(dataComHoraItem)) {
                          String idDocumento = elemento.keys
                              .toString()
                              .replaceAll("(", "")
                              .replaceAll(")", "");
                          alertaExclusao(
                            context,
                            elemento.values.toString(),
                            idDocumento,
                          );
                        }
                      }
                    },
                    child: Icon(
                      Constantes.iconeExclusao,
                      color: PaletaCores.corAzulEscuro,
                      size: 25,
                    ),
                  ),
                ),
              );
            } else {
              final bool isColunaVoluntario = indiceColuna >= 2;
              final String textoExibicao =
              isColunaVoluntario
                  ? FormatadorNomes.formatarListaNomesExibicao(e.toString())
                  : e.toString().replaceAll("_", " ");

              return DataCell(
                Container(
                  decoration: validarNomeFoco(textoExibicao),
                  width: 110,
                  child: SingleChildScrollView(
                    child: Text(textoExibicao, textAlign: TextAlign.center),
                  ),
                ),
              );
            }
          }),
        ],
      ),
    ]);
  }

  carregarCabecalho() {
    for (var element in cabecalhoEscala) {
      cabecalhoDataColumn.add(
        DataColumn(
          label: Text(OrganizadorColunas.formatarRotuloColuna(element)),
        ),
      );
    }
  }

  validarNomeFoco(String nome) {
    if (nomeReacar.isNotEmpty &&
        PesquisaContagemVoluntarios.correspondeNomeFoco(
          textoCelula: nome,
          nomeBusca: nomeReacar,
          focoVindoDaContagem: _focoVindoDaContagem,
        )) {
      quantidadeRepeticaoNomePesquisa++;
      return BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border(
          bottom: BorderSide(width: 1, color: Colors.green),
          left: BorderSide(width: 1, color: Colors.green),
          right: BorderSide(width: 1, color: Colors.green),
          top: BorderSide(width: 1, color: Colors.green),
        ),
      );
    } else {
      return null;
    }
  }

  chamarDeletar(String idDocumento) async {
    try {
      var db = FirebaseFirestore.instance;
      await db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase)
          .doc(widget.idTabelaSelecionada)
          .collection(nomeDocumentoFireBase)
          .doc(idDocumento)
          .delete()
          .then(
            (doc) {
          setState(() {
            linhasDataRow.clear();
            listaLinhaEscalaOrdenada.clear();
            realizarBuscaDadosFireBase(widget.idTabelaSelecionada);
          });
          chamarExibirMensagemSucesso();
        },
        onError: (e) {
          setState(() {
            exibirWidgetCarregamento = false;
          });
          chamarExibirMensagemErro("Erro ao Deletar : ${e.toString()}");
        },
      );
    } catch (e) {
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro(e.toString());
    }
  }

  chamarExibirMensagemErro(String erro) {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoErro,
      erro,
      context,
    );
  }

  chamarExibirMensagemSucesso() {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoSucesso,
      Textos.notificacaoSucesso,
      context,
    );
  }

  redirecionarTelaCadastroItem() {
    Map dadosCabecalhoLinha = {};
    for (int i = 0; i < cabecalhoEscala.length; i++) {
      dadosCabecalhoLinha[cabecalhoEscala[i]] = "";
    }

    PassarPegarDados.passarItens(dadosCabecalhoLinha);
    var dados = {};
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaCadastroItem,
      arguments: dados,
    );
  }

  redirecionarTelaAtualizar(List<dynamic> listaItens, String id) {
    Map dadosCabecalhoLinha = {};
    for (int i = 0; i < cabecalhoEscala.length; i++) {
      dadosCabecalhoLinha[cabecalhoEscala[i]] = listaItens[i];
    }
    PassarPegarDados.passarItens(dadosCabecalhoLinha);
    PassarPegarDados.passarIdAtualizarSelecionado(id);
    var dados = {};
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaAtualizarItem,
      arguments: dados,
    );
  }

  redirecionarTelaObservacao() {
    var dados = {};
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaObservacao,
      arguments: dados,
    );
  }

  redirecionarTelaConfigurarPDFBaixar() {
    var dados = {};
    PassarPegarDados.passarObservacoesPDF(listaObservacoesPDF);
    dados[Constantes.rotaArgumentoCabecalhoEscala] = cabecalhoEscala;
    dados[Constantes.rotaArgumentoLinhasEscala] = listaLinhaEscalaOrdenada;
    dados[Constantes.rotaArgumentoObservacaoEscala] = listaObservacoesPDF;
    dados[Constantes.rotaArgumentoNomeEscala] = widget.nomeTabela;
    dados[Constantes.rotaArgumentoIDEscalaSelecionada] =
        widget.idTabelaSelecionada;
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaConfigurarPDFBaixar,
      arguments: dados,
    );
  }

  Future<void> alertaExclusao(
      BuildContext context,
      String data,
      String idDocumento,
      ) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            Textos.tituloAlertaExclusao,
            style: const TextStyle(color: Colors.black),
          ),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                Text(
                  Textos.descricaoAlertaExclusao,
                  style: const TextStyle(color: Colors.black),
                ),
                const SizedBox(height: 10),
                Wrap(
                  children: [
                    Text(
                      data,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Não', style: TextStyle(color: Colors.black)),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('Sim', style: TextStyle(color: Colors.black)),
              onPressed: () {
                setState(() {
                  nomeReacar = "";
                  _focoVindoDaContagem = false;
                  quantidadeRepeticaoNomePesquisa = 0;
                  exibirWidgetCarregamento = true;
                });
                _pesquisaContagemKey.currentState?.fecharELimpar(
                  notificarAlteracao: false,
                );
                chamarDeletar(idDocumento);
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Widget botoesAcoes(String nomeBotao) => SizedBox(
    height: 40,
    width: 95,
    child: FloatingActionButton(
      elevation: 0,
      heroTag: nomeBotao,
      backgroundColor: Colors.white,
      onPressed: () async {
        if (nomeBotao == Textos.telaObservacaoTitulo) {
          PassarPegarDados.passarObservacoesPDF(listaObservacoesPDF);
          redirecionarTelaObservacao();
        } else if (nomeBotao == Textos.btnAdicionar) {
          redirecionarTelaCadastroItem();
        } else if (nomeBotao == Textos.btnBaixarPDF) {
          redirecionarTelaConfigurarPDFBaixar();
        } else if (nomeBotao == Textos.btnContagemVoluntario) {
          _pesquisaContagemKey.currentState?.abrirDialogContagem();
        } else if (nomeBotao == Textos.btnRecarregar) {
          setState(() {
            exibirWidgetCarregamento = true;
            realizarBuscaDadosFireBase(widget.idTabelaSelecionada);
          });
        }
      },
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          Text(
            nomeBotao,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget botoesIcone(
      IconData icone,
      Color corBotao,
      double largura,
      double altura,
      String legandaToolTip,
      ) => Container(
    margin: EdgeInsets.symmetric(horizontal: 5.0),
    width: largura,
    height: altura,
    child: FloatingActionButton(
      tooltip: legandaToolTip,
      heroTag: icone.toString(),
      onPressed: () {
        if (icone == Constantes.iconeAbrirBarraPesquisa) {
          _pesquisaContagemKey.currentState?.abrirBarraPesquisa();
        } else if (icone == Constantes.iconeOrdenarLista) {
          abrirDialogOrdenarColunas();
        } else {
          setState(() {
            nomeReacar = "";
            _focoVindoDaContagem = false;
            linhasDataRow.clear();
            listaLinhaEscalaOrdenada.clear();
            quantidadeRepeticaoNomePesquisa = 0;
            percorrerListaRetornadaBancoDados();
          });
        }
      },
      child: Icon(icone, color: corBotao, size: 25),
    ),
  );

  @override
  Widget build(BuildContext context) {
    double alturaTela = MediaQuery.of(context).size.height;
    double larguraTela = MediaQuery.of(context).size.width;
    Timer(Duration(seconds: 2), () {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [SystemUiOverlay.bottom],
      );
    });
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
            } else {
              return Scaffold(
                appBar: AppBar(
                  actions: [
                    if (listaLinhaEscalaOrdenada.isNotEmpty)
                      botoesIcone(
                        Constantes.iconeOrdenarLista,
                        PaletaCores.corAzulEscuro,
                        40,
                        40,
                        Textos
                            .telaEscalaDetalhadaLegandaToolTipOrganizarColunas,
                      ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (listaLinhaEscalaOrdenada.isEmpty) {
                          return Container();
                        } else {
                          return botoesIcone(
                            Constantes.iconeAbrirBarraPesquisa,
                            PaletaCores.corAzulEscuro,
                            40,
                            40,
                            Textos
                                .telaEscalaDetalhadaLegandaToolTipPesquisaNome,
                          );
                        }
                      },
                    ),
                  ],
                  title: Text(Textos.telaEscalaDetalhadaTitulo),
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      Navigator.pushReplacementNamed(
                        context,
                        Constantes.rotaTelaListagemEscalaBandoDados,
                      );
                    },
                    icon: const Icon(Icons.arrow_back_ios),
                  ),
                ),
                body: LayoutBuilder(
                  builder: (context, constraints) {
                    if (listaEscalaBancoDados.isEmpty) {
                      return Container(
                        color: Colors.white,
                        width: larguraTela,
                        height: alturaTela,
                        child: Column(
                          children: [
                            Container(
                              margin: const EdgeInsets.symmetric(
                                vertical: 20,
                                horizontal: 10,
                              ),
                              width: larguraTela,
                              height: 200,
                              child: Text(
                                Textos.erroBaseDadosVazia,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [botoesAcoes(Textos.btnRecarregar)],
                            ),
                          ],
                        ),
                      );
                    } else {
                      return Container(
                        color: Colors.white,
                        width: larguraTela,
                        height: alturaTela,
                        child: Column(
                          children: [
                            PesquisaContagemVoluntarios(
                              key: _pesquisaContagemKey,
                              larguraTela: larguraTela,
                              nomeTabela: widget.nomeTabela,
                              linhasEscala: listaLinhaEscalaOrdenada,
                              nomeEmDestaque: nomeReacar,
                              onFiltroAlterado: _aplicarFiltroVoluntario,
                              onVisibilidadePesquisaAlterada: (visivel) {
                                if (!mounted) return;
                                setState(() {
                                  exibirBarraPesquisa = visivel;
                                });
                              },
                            ),
                            Expanded(
                              flex: 4,
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 10.0,
                                  vertical: 0.0,
                                ),
                                width: larguraTela,
                                child: Card(
                                  child: Center(
                                    child: ListView(
                                      scrollDirection: Axis.vertical,
                                      children: [
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: DataTable(
                                            headingTextStyle: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            columnSpacing: 20,
                                            horizontalMargin: 10,
                                            dataTextStyle: TextStyle(
                                              fontSize: 14,
                                            ),
                                            columns: cabecalhoDataColumn,
                                            rows: linhasDataRow,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Visibility(
                              visible: exibirBarraPesquisa || nomeReacar.isNotEmpty,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    Textos.telaEscalaDetalhadaQuantiNomePesquisa,
                                  ),
                                  Text(
                                    quantidadeRepeticaoNomePesquisa.toString(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                  },
                ),
                bottomNavigationBar: Container(
                  alignment: Alignment.center,
                  color: Colors.white,
                  width: larguraTela,
                  height: 110,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Visibility(
                        visible: exibirOcultarBtnAcao,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            botoesAcoes(Textos.btnBaixarPDF),
                            botoesAcoes(Textos.telaObservacaoTitulo),
                            botoesAcoes(Textos.btnContagemVoluntario),
                            botoesAcoes(Textos.btnAdicionar),
                          ],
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