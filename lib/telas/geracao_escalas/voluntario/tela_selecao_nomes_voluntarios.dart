import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/modelo/check_box_modelo_local_trabalho.dart';
import 'package:sscaleg/modelo/check_box_modelo_voluntario.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

class TelaSelecaoNomesVoluntarios extends StatefulWidget {
  const TelaSelecaoNomesVoluntarios({super.key});

  @override
  State<TelaSelecaoNomesVoluntarios> createState() =>
      _TelaSelecaoNomesVoluntariosState();
}

class _TelaSelecaoNomesVoluntariosState
    extends State<TelaSelecaoNomesVoluntarios> {
  List<CheckBoxModeloVoluntario> listaNomesVoluntariosListaReferencia = [];
  List<CheckBoxModeloVoluntario> listaNomesExibicaoFiltragram = [];
  Map<String, int> listaNomeCategoriasVoluntario = {};
  List<CheckBoxModeloVoluntario> listaNomesSelecionados = [];
  List<String> listaNomesSelecionadosExibicao = [];
  List<CheckBoxModeloLocalTrabalho> listaValidarQuantidadeVoluntarios = [];
  bool exibirWidgetCarregamento = true;
  Estilo estilo = Estilo();
  String uidUsuario = "";
  int indexTabela = 0;
  int indexRadioButton = 0;
  String filtroDesativado = Textos.telaSelecaoVoluntariosFiltrarTodos;
  bool exibirTelaFiltro = false;
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoNomeVoluntarios;
  String nomeDocumentoFireBase = Constantes.fireBaseDocumentoNomeVoluntarios;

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

    Map<String, int> dados = {};
    dados[Textos.telaSelecaoVoluntariosFiltrarTodos] = 0;
    listaNomeCategoriasVoluntario.addAll(dados);
    uidUsuario =
        PassarPegarDados.recuperarInformacoesUsuario().entries.first.value;
    Timer(const Duration(seconds: 1), () {
      realizarBuscaDadosFireBase();
    });
  }

  String _padronizarNomeCompleto(String nome) {
    final limpo =
        nome.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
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

  String _formatarListaSelecionadosExibicao() {
    return listaNomesSelecionadosExibicao
        .map(_padronizarNomeCompleto)
        .where((nome) => nome.isNotEmpty)
        .join(', ');
  }

  String _limparTextoParaCopia(String texto) {
    return texto
        .replaceAll('_', ' ')
        .replaceAll('[', '')
        .replaceAll(']', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _copiarListaFiltrada() async {
    if (listaNomesExibicaoFiltragram.isEmpty) {
      MetodosAuxiliares.exibirMensagens(
        Constantes.tipoNotificacaoErro,
        Textos.erroListaVazia,
        context,
      );
      return;
    }

    final String conteudo = [
      'LISTA DE VOLUNTÁRIOS (${listaNomesExibicaoFiltragram.length})',
      '',
      ...listaNomesExibicaoFiltragram.map((voluntario) {
        final String nome = _padronizarNomeCompleto(voluntario.texto);
        final String disponibilidade = _limparTextoParaCopia(
          voluntario.diasDisponiveis,
        );
        final String observacao = _limparTextoParaCopia(voluntario.observacao);

        return [
          '• $nome',
          '  Disponibilidade: ${disponibilidade.isEmpty ? 'Não informada' : disponibilidade}',
          '  Observações: ${observacao.isEmpty ? 'Nenhuma' : observacao}',
        ].join('\n');
      }),
    ].join('\n\n');

    await Clipboard.setData(ClipboardData(text: conteudo));
    if (!mounted) return;

    chamarExibirMensagemSucesso();
  }

  validarQuantidadeVoluntarios() {
    listaValidarQuantidadeVoluntarios =
        PassarPegarDados.recuperarNomesLocaisTrabalho();
    if (listaValidarQuantidadeVoluntarios.length <=
        listaNomesSelecionados.length) {
      return true;
    } else {
      return false;
    }
  }

  Widget botaoAcaoListagem(
    CheckBoxModeloVoluntario checkbox,
    String nomeBtn,
    IconData icone,
    Color cor,
  ) => Container(
    margin: EdgeInsets.all(3),
    width: Platform.isAndroid || Platform.isIOS ? 40 : 30,
    height: Platform.isAndroid || Platform.isIOS ? 40 : 30,
    child: FloatingActionButton(
      tooltip: Textos.btnExcluir,
      heroTag: "$nomeBtn ${checkbox.id}",
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: cor, width: 1),
      ),
      child: Icon(icone, size: Platform.isAndroid || Platform.isIOS ? 25 : 20),
      onPressed: () {
        if (nomeBtn == Textos.btnExcluir) {
          alertaExclusao(context, checkbox);
        } else {
          var dadosUsuario = {};
          dadosUsuario[Constantes.rotaArgumentoAtualizarDadosVoluntario] =
              checkbox;
          Navigator.pushReplacementNamed(
            context,
            Constantes.rotaTelaAtualizarDadosVoluntario,
            arguments: dadosUsuario,
          );
        }
      },
    ),
  );
  Widget checkBoxPersonalizado(
    CheckBoxModeloVoluntario checkBoxModel,
    double largura,
  ) {
    final bool isChecked = checkBoxModel.checked ?? false;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        side: BorderSide(
          width: 1,
          color: isChecked ? PaletaCores.corCastanho : PaletaCores.corAzulCiano,
        ),
      ),
      child: InkWell(
        onTap: () {
          setState(() {
            checkBoxModel.checked = !isChecked;
            verificarItensSelecionados();
          });
        },

        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  if (Platform.isIOS || Platform.isAndroid) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        botaoAcaoListagem(
                          checkBoxModel,
                          Textos.btnExcluir,
                          Icons.close,
                          Colors.red,
                        ),
                        botaoAcaoListagem(
                          checkBoxModel,
                          Textos.btnEditar,
                          Icons.edit,
                          PaletaCores.corCastanho,
                        ),
                      ],
                    );
                  } else {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        botaoAcaoListagem(
                          checkBoxModel,
                          Textos.btnExcluir,
                          Icons.close,
                          Colors.red,
                        ),
                        botaoAcaoListagem(
                          checkBoxModel,
                          Textos.btnEditar,
                          Icons.edit,
                          PaletaCores.corCastanho,
                        ),
                      ],
                    );
                  }
                },
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      checkBoxModel.texto.replaceAll("_", " ").toUpperCase(),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Wrap(
                      spacing: 10,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.start,
                          crossAxisAlignment: WrapCrossAlignment.start,
                          children: [
                            Text(
                              Textos.telaSelecaoVoluntariosCategoria,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              checkBoxModel.categoriaVoluntario.replaceAll(
                                "_",
                                " ",
                              ),
                              style: const TextStyle(fontSize: 14),
                            ),
                          ],
                        ),
                        Wrap(
                          alignment: WrapAlignment.start,
                          crossAxisAlignment: WrapCrossAlignment.start,
                          children: [
                            Text(
                              Textos.telaSelecaoVoluntariosDiasDisponiveis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              checkBoxModel.diasDisponiveis
                                  .replaceAll("_", " ")
                                  .replaceAll("[", " ")
                                  .replaceAll("]", " "),
                              style: const TextStyle(fontSize: 14),
                            ),
                          ],
                        ),
                        Wrap(
                          alignment: WrapAlignment.start,
                          crossAxisAlignment: WrapCrossAlignment.start,
                          children: [
                            Text(
                              Textos.telaSelecaoVoluntariosObservacao,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              checkBoxModel.observacao
                                  .replaceAll("_", " ")
                                  .replaceAll("[", " ")
                                  .replaceAll("]", " "),
                              style: const TextStyle(fontSize: 14),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Caixa de seleção à direita
              Checkbox(
                value: isChecked,
                activeColor: PaletaCores.corAzulEscuro,
                checkColor: PaletaCores.corRosaClaro,
                side: const BorderSide(
                  width: 2,
                  color: PaletaCores.corAzulEscuro,
                ),
                onChanged: (value) {
                  setState(() {
                    checkBoxModel.checked = value ?? false;
                    verificarItensSelecionados();
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  verificarItensSelecionados() {
    for (var element in listaNomesVoluntariosListaReferencia) {
      if (element.checked == true) {
        if (!(listaNomesSelecionados.contains(element))) {
          listaNomesSelecionados.add(element);
          listaNomesSelecionadosExibicao.add(element.texto);
        }
      } else if (element.checked == false) {
        listaNomesSelecionados.remove(element);
        listaNomesSelecionadosExibicao.remove(element.texto);
      }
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

  chamarTelaCarregamento() {
    listaNomesVoluntariosListaReferencia.clear();
    listaNomesExibicaoFiltragram.clear();
    listaNomesSelecionados.clear();
    listaNomesSelecionadosExibicao.clear();
    listaNomeCategoriasVoluntario.clear();
    setState(() {
      exibirWidgetCarregamento = true;
    });
  }

  realizarBuscaDadosFireBase() async {
    try {
      var db = FirebaseFirestore.instance;
      db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase)
          .get()
          .then(
            (querySnapshot) async {
              if (querySnapshot.docs.isNotEmpty) {
                for (var documentoFirebase in querySnapshot.docs) {
                  converterJsonParaObjeto(
                    documentoFirebase.id,
                    querySnapshot.size,
                  );
                }
              } else {
                setState(() {
                  exibirWidgetCarregamento = false;
                });
              }
            },
            onError: (e) {
              setState(() {
                exibirWidgetCarregamento = false;
              });
              chamarExibirMensagemErro(
                "Erro Buscar Voluntarios: ${e.toString()}",
              );
            },
          );
    } catch (e) {
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro(e.toString());
    }
  }

  Widget radioButtonFiltro(String nome, int index) => ListTile(
    title: Text(nome),
    leading: Radio(
      value: index,
      groupValue: indexRadioButton,
      onChanged: (value) {
        setState(() {
          indexRadioButton = value!;
          if (nome == Textos.telaSelecaoVoluntariosFiltrarTodos) {
            filtroDesativado = Textos.telaSelecaoVoluntariosFiltrarTodos;
          } else {
            filtroDesativado = "";
          }
          fazerFiltragemVoluntarios(nome);
        });
      },
    ),
  );

  fazerFiltragemVoluntarios(String nome) {
    listaNomesExibicaoFiltragram.clear();
    if (nome == Textos.telaSelecaoVoluntariosFiltrarTodos) {
      for (var voluntarios in listaNomesVoluntariosListaReferencia) {
        listaNomesExibicaoFiltragram.add(voluntarios);
        ordenarListaNomesVoluntarios();
      }
      exibirTelaFiltro = false;
    } else {
      for (var voluntario in listaNomesVoluntariosListaReferencia) {
        List<String> categoriaSeparadas = voluntario.categoriaVoluntario.split(
          ",",
        );
        for (var categoria in categoriaSeparadas) {
          if (categoria == nome) {
            listaNomesExibicaoFiltragram.add(voluntario);
            exibirTelaFiltro = false;
          }
        }
      }
    }
  }

  listarCategoriasVoluntarios() {
    int indexCategoria = 0;
    for (var categoriasCadastrada in listaNomesVoluntariosListaReferencia) {
      List<String> categoriaSeparadas = categoriasCadastrada.categoriaVoluntario
          .split(",");
      for (var categoriaSeparada in categoriaSeparadas) {
        if (!listaNomeCategoriasVoluntario.entries.contains(
          categoriaSeparada,
        )) {
          Map<String, int> dados = {};
          indexCategoria++;
          dados[categoriaSeparada] = indexCategoria;
          listaNomeCategoriasVoluntario.addAll(dados);
        }
      }
    }
  }

  converterJsonParaObjeto(String id, int tamanhoEscala) async {
    var db = FirebaseFirestore.instance;
    final ref = db
        .collection(nomeColecaoUsuariosFireBase)
        .doc(uidUsuario)
        .collection(nomeColecaoFireBase)
        .doc(id)
        .withConverter(
          fromFirestore: CheckBoxModeloVoluntario.fromFirestore,
          toFirestore:
              (CheckBoxModeloVoluntario checkbox, _) => checkbox.toFirestore(),
        );

    final docSnap = await ref.get();
    final dados = docSnap.data();

    if (dados != null) {
      dados.id = docSnap.id;
      indexTabela++;
      listaNomesVoluntariosListaReferencia.add(dados);
      listaNomesExibicaoFiltragram.add(dados);
      if (indexTabela == tamanhoEscala) {
        setState(() {
          indexTabela = 0;
          ordenarListaNomesVoluntarios();
          listarCategoriasVoluntarios();
          exibirWidgetCarregamento = false;
        });
      }
    }
  }

  ordenarListaNomesVoluntarios() {
    listaNomesExibicaoFiltragram.sort((a, b) {
      return a.categoriaVoluntario.compareTo(b.categoriaVoluntario);
    });
  }

  chamarDeletar(CheckBoxModeloVoluntario checkbox) async {
    var db = FirebaseFirestore.instance;
    await db
        .collection(nomeColecaoUsuariosFireBase)
        .doc(uidUsuario)
        .collection(nomeColecaoFireBase)
        .doc(checkbox.id)
        .delete()
        .then(
          (doc) {
            setState(() {
              filtroDesativado = Textos.telaSelecaoVoluntariosFiltrarTodos;
              chamarTelaCarregamento();
              realizarBuscaDadosFireBase();
              chamarExibirMensagemSucesso();
            });
          },
          onError: (e) {
            setState(() {
              exibirWidgetCarregamento = false;
            });
            chamarExibirMensagemErro("Erro Deletar: ${e.toString()}");
          },
        );
  }

  redirecionarProximaTela() {
    PassarPegarDados.passarNomesVoluntarios(listaNomesSelecionados);
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaSelecaoDiasSemana,
    );
  }

  Future<void> alertaExclusao(
    BuildContext context,
    CheckBoxModeloVoluntario checkbox,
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
                      _padronizarNomeCompleto(checkbox.texto),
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
                chamarDeletar(checkbox);
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Widget botoesIcone(IconData icone, Color corBotao, String legenda) =>
      Container(
        margin: EdgeInsets.symmetric(horizontal: 5.0),
        width: 40,
        height: 40,
        child: FloatingActionButton(
          tooltip: legenda,
          heroTag: icone.toString(),
          onPressed: () {
            if (legenda == Textos.telaSelecaoVoluntariosCopiarLista) {
              _copiarListaFiltrada();
            } else {
              setState(() {
                exibirTelaFiltro = !exibirTelaFiltro;
              });
            }
          },
          child: Icon(icone, color: corBotao, size: 25),
        ),
      );

  @override
  Widget build(BuildContext context) {
    double larguraTela = MediaQuery.of(context).size.width;
    double alturaTela = MediaQuery.of(context).size.height;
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
                  title: Text(Textos.telaSelecaoVoluntariosTitulo),
                  actions: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (listaNomesVoluntariosListaReferencia.isEmpty) {
                          return Container();
                        } else {
                          return botoesIcone(
                            Icons.copy,
                            PaletaCores.corAzulEscuro,
                            Textos.telaSelecaoVoluntariosCopiarLista,
                          );
                        }
                      },
                    ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (listaNomesVoluntariosListaReferencia.isEmpty) {
                          return Container();
                        } else {
                          return botoesIcone(
                            filtroDesativado ==
                                    Textos.telaSelecaoVoluntariosFiltrarTodos
                                ? Constantes.iconeFiltroDesativado
                                : Constantes.iconeFiltroAtivo,
                            PaletaCores.corAzulEscuro,
                            Textos.btnFiltrarLista,
                          );
                        }
                      },
                    ),
                  ],
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      PassarPegarDados.passarNomesLocaisTrabalho([]);
                      Navigator.popAndPushNamed(
                        context,
                        Constantes.rotaTelaSelecaoLocalTrabalho,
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
                    scrollDirection: Axis.vertical,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (listaNomesExibicaoFiltragram.isEmpty) {
                          return Container(
                            margin: const EdgeInsets.all(10.0),
                            transformAlignment: Alignment.center,
                            alignment: Alignment.center,
                            child: Text(
                              Textos.erroBaseDadosVazia,
                              textAlign: TextAlign.center,
                              style: TextTheme.of(context).bodySmall,
                            ),
                          );
                        } else {
                          return LayoutBuilder(
                            builder: (context, constraints) {
                              if (exibirTelaFiltro) {
                                return Column(
                                  children: [
                                    Container(
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 10.0,
                                      ),
                                      width: larguraTela,
                                      child: Text(
                                        textAlign: TextAlign.center,
                                        Textos
                                            .telaSelecaoVoluntariosFiltroDescricao,
                                        style: TextTheme.of(context).bodySmall,
                                      ),
                                    ),
                                    Card(
                                      child: SizedBox(
                                        height:
                                            Platform.isAndroid || Platform.isIOS
                                                ? listaNomesSelecionados
                                                        .isNotEmpty
                                                    ? alturaTela * 0.35
                                                    : alturaTela * 0.45
                                                : listaNomesSelecionados
                                                    .isNotEmpty
                                                ? alturaTela * 0.45
                                                : alturaTela * 0.6,
                                        width:
                                            Platform.isAndroid || Platform.isIOS
                                                ? larguraTela
                                                : larguraTela * 0.9,
                                        child: ListView(
                                          children: [
                                            ...listaNomeCategoriasVoluntario
                                                .entries
                                                .map((e) {
                                                  return radioButtonFiltro(
                                                    e.key
                                                        .toString()
                                                        .replaceAll("(", "")
                                                        .replaceAll(")", ""),
                                                    e.value,
                                                  );
                                                }),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              } else {
                                return SizedBox(
                                  width: larguraTela,
                                  height:
                                      Platform.isAndroid || Platform.isIOS
                                          ? alturaTela * 0.75
                                          : alturaTela * 0.8,
                                  child: Column(
                                    children: [
                                      Expanded(
                                        flex: 0,
                                        child: Container(
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 10.0,
                                          ),
                                          width: larguraTela,
                                          child: Text(
                                            textAlign: TextAlign.center,
                                            Textos
                                                .telaSelecaoDescricaoSelecaoVoluntarios,
                                            style:
                                                TextTheme.of(context).bodySmall,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex:
                                            Platform.isAndroid || Platform.isIOS
                                                ? 3
                                                : 6,
                                        child: SizedBox(
                                          width: larguraTela,
                                          height: alturaTela,
                                          child: SingleChildScrollView(
                                            child: Card(
                                              child: SizedBox(
                                                height:
                                                    Platform.isAndroid ||
                                                            Platform.isIOS
                                                        ? alturaTela * 0.45
                                                        : alturaTela * 0.6,
                                                width:
                                                    Platform.isAndroid ||
                                                            Platform.isIOS
                                                        ? larguraTela
                                                        : larguraTela * 0.9,
                                                child: ListView(
                                                  children: [
                                                    ...listaNomesExibicaoFiltragram
                                                        .map(
                                                          (e) =>
                                                              checkBoxPersonalizado(
                                                                e,
                                                                larguraTela,
                                                              ),
                                                        ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 1,
                                        child: Visibility(
                                          visible:
                                              listaNomesSelecionados.isNotEmpty
                                                  ? true
                                                  : false,
                                          child: SizedBox(
                                            width:
                                                Platform.isAndroid ||
                                                        Platform.isIOS
                                                    ? larguraTela
                                                    : larguraTela * 0.9,
                                            child: Card(
                                              child: SingleChildScrollView(
                                                child: Column(
                                                  children: [
                                                    Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .center,
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Text(
                                                          textAlign:
                                                              TextAlign.center,
                                                          Textos
                                                              .telaSelecaoDescricaoVoluntarioNomesSelecionadosQuantidade,
                                                          style:
                                                              TextTheme.of(
                                                                context,
                                                              ).bodySmall,
                                                        ),
                                                        Text(
                                                          textAlign:
                                                              TextAlign.center,
                                                          listaNomesSelecionados
                                                              .length
                                                              .toString(),
                                                          style:
                                                              TextTheme.of(
                                                                context,
                                                              ).bodySmall,
                                                        ),
                                                      ],
                                                    ),
                                                    Wrap(
                                                      alignment:
                                                          WrapAlignment.center,
                                                      children: [
                                                        Text(
                                                          textAlign:
                                                              TextAlign.center,
                                                          Textos
                                                              .telaSelecaoDescricaoVoluntarioNomesSelecionados,
                                                          style:
                                                              TextTheme.of(
                                                                context,
                                                              ).bodySmall,
                                                        ),
                                                        Text(
                                                          textAlign:
                                                              TextAlign.center,
                                                          _formatarListaSelecionadosExibicao(),
                                                          style:
                                                              TextTheme.of(
                                                                context,
                                                              ).bodySmall,
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            },
                          );
                        }
                      },
                    ),
                  ),
                ),
                bottomNavigationBar: Container(
                  alignment: Alignment.center,
                  color: Colors.white,
                  width: larguraTela,
                  height: 100,
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    children: [
                      SizedBox(
                        width: 160,
                        height: 40,
                        child: FloatingActionButton(
                          heroTag: Textos.btnAvancar,
                          onPressed: () {
                            Navigator.pushReplacementNamed(
                              context,
                              Constantes.rotaTelaCadastroDadosVoluntarios,
                            );
                          },
                          child: Text(
                            Textos.btnCadastrarVoluntarios,
                            style: TextStyle(color: Colors.black),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 100,
                        height: 40,
                        child: FloatingActionButton(
                          heroTag: Textos.btnAvancar,
                          onPressed: () {
                            if (validarQuantidadeVoluntarios()) {
                              redirecionarProximaTela();
                            } else if (validarQuantidadeVoluntarios() ==
                                false) {
                              MetodosAuxiliares.exibirMensagens(
                                Constantes.tipoNotificacaoErro,
                                Textos.erroQuantidadeSelecionadaInsuficiente +
                                    listaValidarQuantidadeVoluntarios.length
                                        .toString(),
                                context,
                              );
                            } else {
                              MetodosAuxiliares.exibirMensagens(
                                Constantes.tipoNotificacaoErro,
                                Textos.erroListaVazia,
                                context,
                              );
                            }
                          },
                          child: Text(
                            Textos.btnAvancar,
                            style: TextStyle(color: Colors.black),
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
