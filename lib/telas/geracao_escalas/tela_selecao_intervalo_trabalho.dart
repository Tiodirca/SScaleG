import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

class TelaSelecaoIntervaloTrabalho extends StatefulWidget {
  const TelaSelecaoIntervaloTrabalho({super.key});

  @override
  State<TelaSelecaoIntervaloTrabalho> createState() =>
      _TelaSelecaoIntervaloTrabalhoState();
}

class _TelaSelecaoIntervaloTrabalhoState
    extends State<TelaSelecaoIntervaloTrabalho> {
  Estilo estilo = Estilo();
  List<String> listaDiasSemanaAnteriormente = [];
  DateTime dataInicial = DateTime.now();
  DateTime dataFinal = DateTime.now();

  // Lista no formato esperado pela próxima tela.
  List<String> listaDatasFinal = [];

  // Todas as datas existentes entre o início e o fim do período.
  List<DateTime> listaDatasAuxiliar = [];

  // Datas que foram adicionadas manualmente pelo usuário.
  final List<DateTime> _datasManuais = [];

  // Datas finais em formato DateTime, usadas para ordenar e evitar duplicidade.
  List<DateTime> _datasFinais = [];

  bool exibirListagemIntervalo = false;

  @override
  void initState() {
    super.initState();
    listaDiasSemanaAnteriormente = PassarPegarDados.recuperarDiasSemana();
  }

  DateTime _somenteData(DateTime data) {
    return DateTime(data.year, data.month, data.day);
  }

  DateTime get _inicioPeriodo => _somenteData(dataInicial);

  DateTime get _fimPeriodo => _somenteData(dataFinal);

  bool get _periodoValido => !_inicioPeriodo.isAfter(_fimPeriodo);

  bool _dataJaEstaNaLista(DateTime data) {
    final dataNormalizada = _somenteData(data);
    return _datasFinais.any(
          (dataExistente) => dataExistente == dataNormalizada,
    );
  }

  bool _dataFoiAdicionadaManualmente(DateTime data) {
    final dataNormalizada = _somenteData(data);
    return _datasManuais.any(
          (dataManual) => dataManual == dataNormalizada,
    );
  }

  Widget selecaoPeriodoTrabalho(String label, DateTime data) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 10.0),
    width: 150,
    child: Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: PaletaCores.corAzulEscuro,
          ),
        ),
        TextFormField(
          readOnly: true,
          onTap: () async {
            final DateTime? novaData = await showDatePicker(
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
              context: context,
              initialDate: data,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );

            if (novaData == null || !mounted) return;

            setState(() {
              if (label.contains(
                Textos.telaSelecaoInvervaloTrabalhoLabelPeriodoInicio,
              )) {
                dataInicial = novaData;
              } else {
                dataFinal = novaData;
              }
            });

            pegarDatasIntervalo();
          },
          decoration: InputDecoration(
            hintStyle: const TextStyle(color: PaletaCores.corAzulEscuro),
            hintText: '${data.day}/${data.month}/${data.year}',
          ),
        ),
      ],
    ),
  );

  // Gera as datas do período, incluindo o primeiro e o último dia.
  void pegarDatasIntervalo() {
    final novasDatas = <DateTime>[];

    if (_periodoValido) {
      var dataAtual = _inicioPeriodo;

      while (!dataAtual.isAfter(_fimPeriodo)) {
        novasDatas.add(dataAtual);
        dataAtual = DateTime(
          dataAtual.year,
          dataAtual.month,
          dataAtual.day + 1,
        );
      }
    }

    listaDatasAuxiliar = novasDatas;
    listarDatas();
  }

  // Aplica o filtro dos dias da semana e acrescenta as datas manuais.
  // A lista final fica sempre em ordem cronológica e sem datas repetidas.
  void listarDatas() {
    final datasUnicas = <DateTime>{};

    for (final data in listaDatasAuxiliar) {
      final dataFormatada = DateFormat(
        'dd/MM/yyyy EEEE',
        'pt_BR',
      ).format(data);
      final dataNormalizada = dataFormatada.toLowerCase();

      final diaFoiSelecionado = listaDiasSemanaAnteriormente.any((dia) {
        final diaSelecionado = dia.trim().toLowerCase();
        return diaSelecionado.isNotEmpty &&
            dataNormalizada.contains(diaSelecionado);
      });

      if (diaFoiSelecionado) {
        datasUnicas.add(_somenteData(data));
      }
    }

    // Mantém as datas manuais que ainda pertencem ao período atual.
    // Se o intervalo estiver temporariamente invertido, não apaga as escolhas
    // manuais; elas poderão voltar à lista quando o período for corrigido.
    if (_periodoValido) {
      _datasManuais.removeWhere(
            (data) => data.isBefore(_inicioPeriodo) || data.isAfter(_fimPeriodo),
      );
    }

    for (final dataManual in _datasManuais) {
      if (_periodoValido &&
          !dataManual.isBefore(_inicioPeriodo) &&
          !dataManual.isAfter(_fimPeriodo)) {
        datasUnicas.add(_somenteData(dataManual));
      }
    }

    final novasDatasFinais = datasUnicas.toList()..sort();
    final formatador = DateFormat('dd/MM/yyyy EEEE', 'pt_BR');

    setState(() {
      _datasFinais = novasDatasFinais;
      listaDatasFinal = novasDatasFinais
          .map((data) => formatador.format(data))
          .toList();
      exibirListagemIntervalo = true;
    });
  }

  // Retorna a primeira data do período que ainda não está na lista.
  // O seletor precisa iniciar em uma data permitida para respeitar o
  // selectableDayPredicate do showDatePicker.
  DateTime? _primeiraDataDisponivel() {
    if (!_periodoValido) return null;

    var dataAtual = _inicioPeriodo;
    while (!dataAtual.isAfter(_fimPeriodo)) {
      if (!_dataJaEstaNaLista(dataAtual)) {
        return dataAtual;
      }
      dataAtual = DateTime(
        dataAtual.year,
        dataAtual.month,
        dataAtual.day + 1,
      );
    }

    return null;
  }

  Future<void> adicionarDataManual() async {
    if (!_periodoValido) {
      MetodosAuxiliares.exibirMensagens(
        Constantes.tipoNotificacaoErro,
        'Selecione um período válido antes de adicionar uma data.',
        context,
      );
      return;
    }

    final primeiraDataDisponivel = _primeiraDataDisponivel();

    if (primeiraDataDisponivel == null) {
      MetodosAuxiliares.exibirMensagens(
        Constantes.tipoNotificacaoErro,
        'Todas as datas deste período já estão na lista.',
        context,
      );
      return;
    }

    final DateTime? novaData = await showDatePicker(
      context: context,
      initialDate: primeiraDataDisponivel,
      firstDate: _inicioPeriodo,
      lastDate: _fimPeriodo,
      selectableDayPredicate: (date) => !_dataJaEstaNaLista(date),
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
      helpText: 'Selecione uma data que ainda não está na lista',
    );

    if (novaData == null || !mounted) return;

    final dataNormalizada = _somenteData(novaData);

    // Segunda verificação de segurança para impedir duplicidade.
    if (_dataJaEstaNaLista(dataNormalizada)) {
      MetodosAuxiliares.exibirMensagens(
        Constantes.tipoNotificacaoErro,
        'Essa data já está na lista.',
        context,
      );
      return;
    }

    setState(() {
      _datasManuais.add(dataNormalizada);
    });

    listarDatas();
  }

  void removerDataManual(DateTime data) {
    final dataNormalizada = _somenteData(data);

    setState(() {
      _datasManuais.removeWhere((dataManual) => dataManual == dataNormalizada);
    });

    listarDatas();
  }

  void redirecionarProximaTela() {
    PassarPegarDados.passarIntervaloTrabalho(listaDatasFinal);
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaGerarEscala);
  }

  @override
  Widget build(BuildContext context) {
    final double larguraTela = MediaQuery.of(context).size.width;
    final double alturaTela = MediaQuery.of(context).size.height;

    Timer(const Duration(seconds: 2), () {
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
        child: Scaffold(
          appBar: AppBar(
            title: Text(Textos.telaSelecaoInvervaloTrabalhoTitulo),
            leading: IconButton(
              color: Colors.white,
              onPressed: () {
                PassarPegarDados.passarDiasSemana([]);
                Navigator.pushReplacementNamed(
                  context,
                  Constantes.rotaTelaSelecaoDiasSemana,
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
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.all(10),
                    child: Text(
                      Textos.telaSelecaoInvervaloTrabalhoDescricao,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceAround,
                    children: [
                      selecaoPeriodoTrabalho(
                        Textos.telaSelecaoInvervaloTrabalhoLabelPeriodoInicio,
                        dataInicial,
                      ),
                      selecaoPeriodoTrabalho(
                        Textos.telaSelecaoInvervaloTrabalhoLabelPeriodoFinal,
                        dataFinal,
                      ),
                    ],
                  ),
                  if (exibirListagemIntervalo)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton.icon(
                        onPressed: _periodoValido ? adicionarDataManual : null,
                        icon: const Icon(Icons.add),
                        label: const Text('Adicionar data manual'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PaletaCores.corAzulEscuro,
                          side: const BorderSide(
                            color: PaletaCores.corAzulEscuro,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    margin: const EdgeInsets.all(20),
                    height: alturaTela * 0.5,
                    width: larguraTela * 0.8,
                    child: Visibility(
                      visible: exibirListagemIntervalo,
                      child: Card(
                        child: listaDatasFinal.isEmpty
                            ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'Nenhuma data encontrada pelo filtro. '
                                  'Use “Adicionar data manual” para incluir '
                                  'uma data deste período.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                            : ListView.builder(
                          itemCount: listaDatasFinal.length,
                          itemBuilder: (context, index) {
                            final data = _datasFinais[index];
                            final foiAdicionadaManualmente =
                            _dataFoiAdicionadaManualmente(data);
                            return ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              leading: const Icon(
                                Icons.date_range_rounded,
                                color: PaletaCores.corAzulEscuro,
                              ),
                              title: Text(
                                listaDatasFinal[index],
                                style: const TextStyle(fontSize: 16),
                              ),
                              trailing: foiAdicionadaManualmente
                                  ? IconButton(
                                tooltip: 'Remover data manual',
                                onPressed: () =>
                                    removerDataManual(data),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                              )
                                  : null,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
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
              children: [
                SizedBox(
                  width: 100,
                  height: 40,
                  child: FloatingActionButton(
                    heroTag: Textos.btnAvancar,
                    onPressed: () {
                      if (listaDatasFinal.isNotEmpty) {
                        redirecionarProximaTela();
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
                      style: const TextStyle(color: Colors.black),
                    ),
                  ),
                ),
                BarraNavegacao(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
