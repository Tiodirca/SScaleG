import 'dart:async';
import 'dart:io';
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
  List<String> listaDatasFinal = [];
  List<DateTime> listaDatasAuxiliar = [];
  bool exibirListagemIntervalo = false;

  @override
  void initState() {
    super.initState();
    listaDiasSemanaAnteriormente = PassarPegarDados.recuperarDiasSemana();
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
            DateTime? novaData = await showDatePicker(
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

            if (novaData == null) return;

            // Atualiza o período selecionado e, em seguida, recalcula a lista.
            // O cálculo fica fora do setState para evitar setState aninhado.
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

  // Gera somente datas dentro do intervalo selecionado, incluindo
  // exatamente o primeiro e o último dia. Não soma um dia ao limite final.
  void pegarDatasIntervalo() {
    final inicio = DateTime(
      dataInicial.year,
      dataInicial.month,
      dataInicial.day,
    );
    final fim = DateTime(dataFinal.year, dataFinal.month, dataFinal.day);

    final novasDatas = <DateTime>[];

    // Um período invertido é inválido: não inverte nem amplia o intervalo.
    if (!inicio.isAfter(fim)) {
      var dataAtual = inicio;

      // A condição inclui o último dia, mas impede qualquer data posterior.
      while (!dataAtual.isAfter(fim)) {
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

  // Formata e filtra as datas pelos dias da semana previamente selecionados.
  void listarDatas() {
    final novasDatasFormatadas = <String>[];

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

      if (diaFoiSelecionado && !novasDatasFormatadas.contains(dataFormatada)) {
        novasDatasFormatadas.add(dataFormatada);
      }
    }

    setState(() {
      listaDatasFinal = novasDatasFormatadas;
      exibirListagemIntervalo = true;
    });
  }

  redirecionarProximaTela() {
    PassarPegarDados.passarIntervaloTrabalho(listaDatasFinal);
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaGerarEscala);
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
                  Container(
                    margin: const EdgeInsets.all(20),
                    height: alturaTela * 0.5,
                    width: larguraTela * 0.8,
                    child: Visibility(
                      visible: exibirListagemIntervalo,
                      child: Card(
                        child: ListView.builder(
                          itemCount: listaDatasFinal.length,
                          itemBuilder: (context, index) {
                            return Center(
                              child: Container(
                                alignment: Alignment.center,
                                transformAlignment: Alignment.center,
                                width: larguraTela * 0.6,
                                height: 30,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.date_range_rounded,
                                      color: PaletaCores.corAzulEscuro,
                                    ),
                                    Container(
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 10.0,
                                      ),
                                      width:
                                      Platform.isAndroid || Platform.isIOS
                                          ? larguraTela * 0.3
                                          : larguraTela * 0.2,
                                      child: Text(
                                        listaDatasFinal
                                            .elementAt(index)
                                            .toString(),
                                        style: const TextStyle(fontSize: 18),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
                      style: TextStyle(color: Colors.black),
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
