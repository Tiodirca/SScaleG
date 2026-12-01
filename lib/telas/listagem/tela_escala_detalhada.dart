import 'dart:async';
import 'dart:io';
import 'package:intl/intl.dart';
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
  bool exibirBarraPesquisa = false;
  bool exibirObservacoes = false;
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
  final validacaoFormulario = GlobalKey<FormState>();
  String uidUsuario = "";
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;
  String nomeColecaoFireBase = Constantes.fireBaseColecaoEscalas;
  String nomeDocumentoFireBase = Constantes.fireBaseDadosCadastrados;
  TextEditingController textoPesquisa = TextEditingController(text: "");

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

  bool _isColunaFixaInicio(dynamic chave) {
    final nome = chave.toString();
    return nome.contains(Constantes.dataCulto) ||
        nome.contains(Constantes.horarioTrabalho);
  }

  bool _isColunaFixaFim(dynamic chave) {
    return chave.toString() == Constantes.editar ||
        chave.toString() == Constantes.excluir;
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

  List<String> _separarNomesCelula(String texto) {
    final normalizado = texto.replaceAll('_', ' ').replaceAll('\n', ' / ');
    if (normalizado.trim().isEmpty || normalizado.trim() == '-') {
      return [];
    }

    return normalizado
        .split(RegExp(r'\s*(?:/|,|&|\s+e\s+)\s*', caseSensitive: false))
        .map((parte) => parte.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((parte) => parte.isNotEmpty && parte != '-')
        .toList();
  }

  String _formatarPrimeiroSegundoNome(String nomeCompleto) {
    final padronizado = _padronizarCapitalizacaoNome(nomeCompleto);
    if (padronizado.isEmpty || padronizado == '-') return padronizado;

    final partes = padronizado.split(' ');
    if (partes.length == 1) return partes[0];

    final primeiroNome = partes[0];
    int indiceSobrenome = 1;

    while (indiceSobrenome < partes.length &&
        _conectoresMinusculos.contains(partes[indiceSobrenome].toLowerCase())) {
      indiceSobrenome++;
    }

    if (indiceSobrenome < partes.length) {
      return '$primeiroNome ${partes[indiceSobrenome]}';
    }

    return '$primeiroNome ${partes[1]}';
  }

  String _formatarListaNomesExibicao(String valorCelula) {
    final bruto = valorCelula.replaceAll('_', ' ').trim();
    if (bruto.isEmpty || bruto == '-') return bruto;

    final nomes = _separarNomesCelula(bruto);
    if (nomes.isEmpty) return _padronizarCapitalizacaoNome(bruto);

    return nomes.map(_formatarPrimeiroSegundoNome).join(' e ');
  }

  Map _aplicarOrdemColunasNoMap(Map mapaBase, List<dynamic> colunasDinamicas) {
    final Map mapaOrdenado = {};

    for (final entry in mapaBase.entries) {
      if (_isColunaFixaInicio(entry.key)) {
        mapaOrdenado[entry.key] = entry.value;
      }
    }

    for (final coluna in colunasDinamicas) {
      if (mapaBase.containsKey(coluna)) {
        mapaOrdenado[coluna] = mapaBase[coluna];
      }
    }

    for (final entry in mapaBase.entries) {
      if (!_isColunaFixaInicio(entry.key) &&
          !_isColunaFixaFim(entry.key) &&
          !mapaOrdenado.containsKey(entry.key)) {
        mapaOrdenado[entry.key] = entry.value;
      }
    }

    return mapaOrdenado;
  }

  void _sincronizarOrdemColunas(List<dynamic> chavesDisponiveis) {
    final dinamicasAtuais =
        chavesDisponiveis
            .where((k) => !_isColunaFixaInicio(k) && !_isColunaFixaFim(k))
            .toList();

    if (ordemColunasPersonalizada.isEmpty) {
      ordemColunasPersonalizada = List<dynamic>.from(dinamicasAtuais);
    } else {
      ordemColunasPersonalizada.removeWhere(
        (k) => !dinamicasAtuais.contains(k),
      );
      for (final k in dinamicasAtuais) {
        if (!ordemColunasPersonalizada.contains(k)) {
          ordemColunasPersonalizada.add(k);
        }
      }
    }
  }

  bool _ehMarcadorSemVoluntario(String nome) {
    final nomeNormalizado =
        nome
            .toLowerCase()
            .replaceAll('_', ' ')
            .replaceAll('á', 'a')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    return nomeNormalizado == 'sem voluntario';
  }

  List<MapEntry<String, int>> _calcularContagemVoluntarios() {
    final Map<String, int> contagemNormalizada = {};
    final Map<String, String> exibicaoNomeCurto = {};

    for (final linha in listaLinhaEscalaOrdenada) {
      if (linha is Map) {
        for (final entry in linha.entries) {
          if (_isColunaFixaInicio(entry.key) || _isColunaFixaFim(entry.key)) {
            continue;
          }

          final valorBruto = entry.value?.toString().trim() ?? '';
          final nomes = _separarNomesCelula(valorBruto);

          for (final nome in nomes) {
            // "Sem Voluntário" é um marcador de vaga vazia, não uma pessoa.
            if (_ehMarcadorSemVoluntario(nome)) continue;

            final nomeCurto = _formatarPrimeiroSegundoNome(nome);
            if (nomeCurto.isEmpty || nomeCurto == '-') continue;

            final chaveNormalizada = nomeCurto.toLowerCase();
            contagemNormalizada[chaveNormalizada] =
                (contagemNormalizada[chaveNormalizada] ?? 0) + 1;
            exibicaoNomeCurto.putIfAbsent(chaveNormalizada, () => nomeCurto);
          }
        }
      }
    }

    final listaOrdenada =
        contagemNormalizada.entries
            .map((e) => MapEntry(exibicaoNomeCurto[e.key] ?? e.key, e.value))
            .toList();

    listaOrdenada.sort((a, b) {
      final cmpQtd = b.value.compareTo(a.value);
      if (cmpQtd != 0) return cmpQtd;
      return a.key.toLowerCase().compareTo(b.key.toLowerCase());
    });

    return listaOrdenada;
  }

  Future<void> abrirDialogContagemVoluntarios() async {
    final contagem = _calcularContagemVoluntarios();
    final textoFormatado = contagem
        .map((e) => '${e.key} = ${e.value}')
        .join('\n');

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.groups, color: PaletaCores.corAzulEscuro),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Contagem de Voluntários',
                  style: TextStyle(color: Colors.black, fontSize: 18),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 350,
            height: 350,
            child:
                contagem.isEmpty
                    ? const Center(
                      child: Text(
                        'Nenhum voluntário encontrado na escala.',
                        style: TextStyle(color: Colors.black),
                      ),
                    )
                    : ListView.separated(
                      itemCount: contagem.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = contagem[index];
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          title: Text(
                            item.key,
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          trailing: Text(
                            item.value == 1 ? '1 vez' : '${item.value} vezes',
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      },
                    ),
          ),
          actions: [
            if (contagem.isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: textoFormatado));
                  if (context.mounted) {
                    MetodosAuxiliares.exibirMensagens(
                      Constantes.tipoNotificacaoSucesso,
                      'Contagem copiada!',
                      context,
                    );
                  }
                },
                icon: const Icon(Icons.copy, size: 18, color: Colors.black),
                label: const Text('Copiar'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Fechar',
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
    Map escalaOrdenadaMap = {};
    List<MapEntry> escalaOrdenadaItemMap = [];
    escalaOrdenadaItemMap.addAll(item.entries);
    escalaOrdenadaItemMap.sort((a, b) {
      return a.key.toString().compareTo(b.key.toString());
    });
    for (var element in escalaOrdenadaItemMap) {
      escalaOrdenadaMap[element.key] = element.value.toString().replaceAll(
        "_",
        " ",
      );
    }
    _sincronizarOrdemColunas(escalaOrdenadaMap.keys.toList());
    return _aplicarOrdemColunasNoMap(
      escalaOrdenadaMap,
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
    listaOrdernar.sort((a, b) {
      int data = DateFormat("dd/MM/yyyy EEEE", "pt_BR")
          .parse(a.values.elementAt(0))
          .compareTo(
            DateFormat("dd/MM/yyyy EEEE", "pt_BR").parse(b.values.elementAt(0)),
          );
      if (data != 0) {
        return data;
      }
      return a.values.elementAt(1).compareTo(b.values.elementAt(1));
    });
    return listaOrdernar;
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
                      ? _formatarListaNomesExibicao(e.toString())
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
          label: Text(
            element
                .toString()
                .replaceAll("01_", "")
                .replaceAll("02_", "")
                .replaceAll("_", " ")
                .toUpperCase(),
          ),
        ),
      );
    }
  }

  validarNomeFoco(String nome) {
    if (nome.toLowerCase().contains(nomeReacar.toLowerCase()) &&
        nomeReacar.isNotEmpty) {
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

  chamarPesquisarNome() {
    if (validacaoFormulario.currentState!.validate()) {
      setState(() {
        nomeReacar = textoPesquisa.text;
        linhasDataRow.clear();
        listaLinhaEscalaOrdenada.clear();
        quantidadeRepeticaoNomePesquisa = 0;
        percorrerListaRetornadaBancoDados();
      });
    }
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
                  textoPesquisa.clear();
                  exibirBarraPesquisa = false;
                  exibirWidgetCarregamento = true;
                });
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
          abrirDialogContagemVoluntarios();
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
          setState(() {
            exibirBarraPesquisa = true;
          });
        } else if (icone == Constantes.iconeBarraPesquisar) {
          chamarPesquisarNome();
        } else if (icone == Constantes.iconeOrdenarLista) {
          abrirDialogOrdenarColunas();
        } else {
          setState(() {
            exibirBarraPesquisa = false;
            nomeReacar = "";
            textoPesquisa.clear();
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
                            Expanded(
                              flex: 0,
                              child: Stack(
                                children: [
                                  SingleChildScrollView(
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
                                        Container(
                                          margin: const EdgeInsets.symmetric(
                                            vertical: 10.0,
                                            horizontal: 0,
                                          ),
                                          width: larguraTela,
                                          child: Text(
                                            Textos
                                                .telaEscalaDetalhadaDescricaoItens,
                                            style: const TextStyle(
                                              fontSize: 18,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Visibility(
                                    visible: exibirBarraPesquisa,
                                    child: Positioned(
                                      right: 0,
                                      child: Center(
                                        child: Container(
                                          padding: EdgeInsets.all(10),
                                          child: Column(
                                            children: [
                                              Wrap(
                                                children: [
                                                  Container(
                                                    width:
                                                        Platform.isAndroid ||
                                                                Platform.isIOS
                                                            ? 200
                                                            : 300,
                                                    height: 80,
                                                    color: Colors.white,
                                                    child: Form(
                                                      key: validacaoFormulario,
                                                      child: TextFormField(
                                                        onFieldSubmitted: (
                                                          value,
                                                        ) {
                                                          chamarPesquisarNome();
                                                        },
                                                        decoration: InputDecoration(
                                                          hintText:
                                                              Textos
                                                                  .labelTextFieldCampo,
                                                        ),
                                                        controller:
                                                            textoPesquisa,
                                                        validator: (value) {
                                                          if (value!.isEmpty) {
                                                            return Textos
                                                                .erroCampoVazio;
                                                          }
                                                          return null;
                                                        },
                                                      ),
                                                    ),
                                                  ),
                                                  botoesIcone(
                                                    Constantes
                                                        .iconeBarraPesquisar,
                                                    PaletaCores.corVerdeCiano,
                                                    40,
                                                    40,
                                                    Textos
                                                        .telaEscalaDetalhadaLegandaToolTipPesquisar,
                                                  ),
                                                  botoesIcone(
                                                    Constantes.iconeExclusao,
                                                    PaletaCores
                                                        .corRosaAvermelhado,
                                                    35,
                                                    35,
                                                    Textos
                                                        .telaEscalaDetalhadaLegandaToolTipFechar,
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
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
                              visible: exibirBarraPesquisa,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    Textos
                                        .telaEscalaDetalhadaQuantiNomePesquisa,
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
