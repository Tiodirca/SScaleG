import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/modelo/check_box_modelo_local_trabalho.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

class TelaSelecaoLocalTrabalho extends StatefulWidget {
  const TelaSelecaoLocalTrabalho({super.key});

  @override
  State<TelaSelecaoLocalTrabalho> createState() =>
      _TelaSelecaoLocalTrabalhoState();
}

class _TelaSelecaoLocalTrabalhoState extends State<TelaSelecaoLocalTrabalho> {
  List<CheckBoxModeloLocalTrabalho> listaNomesCadastrados = [];
  List<CheckBoxModeloLocalTrabalho> listaNomesSelecionados = [];
  bool exibirWidgetCarregamento = true;
  List<String> listaNomesSelecionadosExibicao = [];
  final validacaoFormulario = GlobalKey<FormState>();
  Estilo estilo = Estilo();
  int indexTabela = 0;
  String nomeCadastro = "";
  String uidUsuario = "";
  String nomeColecaoFireBase = Constantes.fireBaseColecaoNomeLocaisTrabalho;
  String nomeDocumentoFireBase = Constantes.fireBaseDocumentoNomeLocaisTrabalho;
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  TextEditingController nomeControle = TextEditingController(text: "");

  @override
  void initState() {
    super.initState();
    uidUsuario =
        PassarPegarDados.recuperarInformacoesUsuario().entries.first.value;
    Timer(const Duration(seconds: 1), () {
      realizarBuscaDadosFireBase();
    });
  }

  Widget botaoAcaoListagem(
    CheckBoxModeloLocalTrabalho checkbox,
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
          dadosUsuario[Constantes.rotaArgumentoAtualizarDadosLocalTrabalho] =
              checkbox;
          Navigator.pushReplacementNamed(
            context,
            Constantes.rotaTelaAtualizarDadosLocalTrabalho,
            arguments: dadosUsuario,
          );
        }
      },
    ),
  );

  Widget checkBoxPersonalizado(
    CheckBoxModeloLocalTrabalho checkBoxModel,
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
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      checkBoxModel.nome.replaceAll("_", " ").toUpperCase(),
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
                              Textos.telaSelecaoLocalDiasObservacao,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              checkBoxModel.diasLocalObservacao
                                  .replaceAll("_", " ")
                                  .replaceAll("]", "")
                                  .replaceAll("[", ""),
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
                              maxLines: 5,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              maxLines: 5,
                              checkBoxModel.observacaoLocal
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

  // metodo para verificar se o item foi selecionado
  // para adicionar na lista de itens selecionados
  verificarItensSelecionados() {
    //verificando cada elemento da lista de nomes cadastrados
    for (var element in listaNomesCadastrados) {
      //verificando se o usuario selecionou um item
      if (element.checked == true) {
        // verificando se o item Nao foi adicionado anteriormente na lista
        if (!(listaNomesSelecionados.contains(element))) {
          //add item
          listaNomesSelecionados.add(element);
          listaNomesSelecionadosExibicao.add(element.nome);
        }
      } else if (element.checked == false) {
        // removendo item caso seja desmarcado
        listaNomesSelecionados.remove(element);
        listaNomesSelecionadosExibicao.remove(element.nome);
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

  limparDados() {
    listaNomesCadastrados.clear();
    nomeControle.clear();
    listaNomesSelecionados.clear();
  }

  realizarBuscaDadosFireBase() async {
    try {
      var db = FirebaseFirestore.instance;
      //instanciano variavel
      db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBase)
          .get()
          .then(
            (querySnapshot) async {
              // for para percorrer todos os dados que a variavel recebeu
              if (querySnapshot.docs.isNotEmpty) {
                for (var documentoFirebase in querySnapshot.docs) {
                  // chamando metodo para converter json
                  // recebido do firebase para objeto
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
              chamarExibirMensagemErro("Erro Buscar Locais: ${e.toString()}");
            },
          );
    } catch (e) {
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarExibirMensagemErro(e.toString());
    }
  }

  converterJsonParaObjeto(String id, int tamanhoTabela) async {
    var db = FirebaseFirestore.instance;
    final ref = db
        .collection(nomeColecaoUsuariosFireBase)
        .doc(uidUsuario)
        .collection(nomeColecaoFireBase)
        .doc(id)
        .withConverter(
          // chamando modelos para fazer conversao
          fromFirestore: CheckBoxModeloLocalTrabalho.fromFirestore,
          toFirestore:
              (CheckBoxModeloLocalTrabalho checkbox, _) =>
                  checkbox.toFirestore(),
        );

    final docSnap = await ref.get();
    final dados = docSnap.data(); // convertendo
    if (dados != null) {
      // pegando o id para posteriormente excluir o item caso seja necessario
      dados.id = docSnap.id;
      indexTabela++;
      //adicionando os dados convertidos na lista
      listaNomesCadastrados.add(dados);
      if (indexTabela == tamanhoTabela) {
        setState(() {
          indexTabela = 0;
          ordenarListaOrdemAlfabetica();
          exibirWidgetCarregamento = false;
        });
      }
    }
  }

  ordenarListaOrdemAlfabetica() {
    // ordenando a lista por ondem alfabetica de A-Z
    listaNomesCadastrados.sort((a, b) {
      return a.nome.compareTo(b.nome);
    });
  }

  // Metodo para chamar deletar tabela
  chamarDeletar(CheckBoxModeloLocalTrabalho checkbox) async {
    setState(() {
      exibirWidgetCarregamento = true;
    });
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
              limparDados();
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
    PassarPegarDados.passarNomesLocaisTrabalho(listaNomesSelecionados);
    Navigator.pushReplacementNamed(
      context,
      Constantes.rotaTelaSelecaoNomesVoluntarios,
    );
  }

  Future<void> alertaExclusao(
    BuildContext context,
    CheckBoxModeloLocalTrabalho checkbox,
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
                      checkbox.nome,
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
                  title: Text(Textos.telaSelecaoLocalTitulo),
                  leading: IconButton(
                    color: Colors.white,
                    onPressed: () {
                      Navigator.popAndPushNamed(
                        context,
                        Constantes.rotaTelaInicial,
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
                    child: SizedBox(
                      height:
                          Platform.isAndroid || Platform.isIOS
                              ? alturaTela * 0.75
                              : alturaTela * 0.8,
                      width: larguraTela,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (listaNomesCadastrados.isNotEmpty) {
                            // area de exibicao de descricao e listagem_escalas de nomes
                            return SizedBox(
                              width: larguraTela,
                              height: alturaTela - 160,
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
                                        Textos.telaSelecaoLocalDescricao,
                                        style: TextTheme.of(context).bodySmall,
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
                                                ...listaNomesCadastrados.map(
                                                  (e) => checkBoxPersonalizado(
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
                                            Platform.isAndroid || Platform.isIOS
                                                ? larguraTela
                                                : larguraTela * 0.9,
                                        child: Card(
                                          child: SingleChildScrollView(
                                            child: Column(
                                              children: [
                                                Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.center,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      textAlign:
                                                          TextAlign.center,
                                                      Textos
                                                          .telaSelecaoLocalLocaisSelecionados,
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
                                                      listaNomesSelecionadosExibicao
                                                          .toString()
                                                          .replaceAll("_", " ")
                                                          .replaceAll("[", " ")
                                                          .replaceAll("]", " "),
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
                          } else {
                            // area caso nao tenha
                            // nenhum voluntario cadastrado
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
                          }
                        },
                      ),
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
                          heroTag: Textos.btnCadastrarLocal,
                          onPressed: () {
                            Navigator.pushReplacementNamed(
                              context,
                              Constantes.rotaTelaCadastroLocalTrabalho,
                            );
                          },
                          child: Text(
                            Textos.btnCadastrarLocal,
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
                            if (listaNomesSelecionados.isEmpty) {
                              MetodosAuxiliares.exibirMensagens(
                                Constantes.tipoNotificacaoErro,
                                Textos.erroListaVazia,
                                context,
                              );
                            } else {
                              redirecionarProximaTela();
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
