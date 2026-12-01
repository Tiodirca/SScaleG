import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdflib;

import '../textos.dart';
import 'salvarPDF/save_pdf_web.dart'
    if (dart.library.html) 'salvarPDF/SavePDFWeb.dart';

class GerarPDFEscala {
  List<dynamic> listaLegenda = [];
  List<dynamic> _chavesOrdenadas = [];
  List escala;
  int valorOrientacaoPagina;
  String nomeEscala;
  String nomeCabecalho;
  List<String> observacoes;
  String cor;
  XFile? imagemLogo;

  static const Set<String> _conectoresMinusculos = {
    'da',
    'de',
    'do',
    'das',
    'dos',
    'e',
  };

  GerarPDFEscala({
    required this.escala,
    required this.nomeEscala,
    required this.nomeCabecalho,
    required this.imagemLogo,
    required this.observacoes,
    required this.cor,
    required this.valorOrientacaoPagina,
  });

  /// Mistura [base] com [target] (ex.: branco) onde [amount] vai de 0.0 (base) a 1.0 (target).
  PdfColor _misturarCor(PdfColor base, PdfColor target, double amount) {
    final t = amount.clamp(0.0, 1.0);
    return PdfColor(
      base.red + (target.red - base.red) * t,
      base.green + (target.green - base.green) * t,
      base.blue + (target.blue - base.blue) * t,
    );
  }

  /// Gera uma versão bem sutil/pastel da cor escolhida pelo usuário.
  PdfColor _corLinhaSutil(String hexCor, {double suavidade = 0.88}) {
    try {
      final corBase = PdfColor.fromHex(hexCor);
      return _misturarCor(corBase, PdfColors.white, suavidade);
    } catch (_) {
      return PdfColors.white;
    }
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

  pegarDados() async {
    listaLegenda = [];
    _chavesOrdenadas = [];

    if (escala.isNotEmpty) {
      _chavesOrdenadas = escala.first.keys.toList();
      for (var element in _chavesOrdenadas) {
        listaLegenda.add(
          element
              .toString()
              .replaceAll("_", " ")
              .replaceAll("01 data", "data")
              .replaceAll("02 horario de Trabalho", "HORARIO DE TRABALHO")
              .toUpperCase(),
        );
      }
    }
    gerarPDF();
  }

  pdflib.Widget _construirCabecalho(pdflib.MemoryImage? image) {
    final textoCabecalho = pdflib.Text(
      nomeCabecalho,
      textAlign: pdflib.TextAlign.center,
    );

    if (image == null) {
      return pdflib.Container(
        width: double.infinity,
        alignment: pdflib.Alignment.center,
        child: textoCabecalho,
      );
    }

    return pdflib.Row(
      mainAxisAlignment: pdflib.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pdflib.CrossAxisAlignment.center,
      children: [
        pdflib.SizedBox(width: 40, height: 40),
        pdflib.Expanded(child: textoCabecalho),
        pdflib.SizedBox(
          width: 40,
          height: 40,
          child: pdflib.Image(image, width: 40, height: 40),
        ),
      ],
    );
  }

  gerarPDF() async {
    final pdflib.Document pdf = pdflib.Document();
    pdflib.MemoryImage? image;
    if (imagemLogo != null) {
      image = pdflib.MemoryImage(File(imagemLogo!.path).readAsBytesSync());
    }

    final corLinhaDestaque = _corLinhaSutil(cor, suavidade: 0.60);
    PdfColor corLinhaAlternada = _corLinhaSutil(cor, suavidade: 0.85);

    pdf.addPage(
      pdflib.MultiPage(
        margin: const pdflib.EdgeInsets.only(
          left: 5,
          top: 5,
          right: 5,
          bottom: 10,
        ),
        header: (context) => _construirCabecalho(image),
        footer:
            (context) => pdflib.Container(
              width: 1000,
              child: pdflib.Text(
                Textos.txtRodapePDF,
                textAlign: pdflib.TextAlign.center,
              ),
            ),
        pageFormat: validarOrientacaoPaginaGeral(),
        orientation: validarOrientacaoPagina(),
        build:
            (context) => [
              pdflib.SizedBox(height: 10),
              pdflib.TableHelper.fromTextArray(
                cellPadding: pdflib.EdgeInsets.symmetric(
                  horizontal: 0.0,
                  vertical: 1.0,
                ),
                cellDecoration: (index, data, rowNum) {
                  if (rowNum == 0) {
                    return const pdflib.BoxDecoration(color: PdfColors.white);
                  }
                  final corFundo =
                      rowNum.isOdd ? corLinhaDestaque : corLinhaAlternada;
                  return pdflib.BoxDecoration(color: corFundo);
                },
                headerDecoration: const pdflib.BoxDecoration(
                  color: PdfColors.white,
                ),
                headerPadding: pdflib.EdgeInsets.symmetric(
                  horizontal: 1.0,
                  vertical: 1.0,
                ),
                columnWidths: {
                  0: pdflib.IntrinsicColumnWidth(),
                  1: pdflib.IntrinsicColumnWidth(),
                },
                headerStyle: pdflib.TextStyle(
                  fontWeight: pdflib.FontWeight.bold,
                  fontSize: 10,
                ),
                cellAlignment: pdflib.Alignment.center,
                data: listagemDados(),
              ),
              pdflib.LayoutBuilder(
                builder: (context, constraints) {
                  if (observacoes.isNotEmpty) {
                    return pdflib.Container(
                      width: 1000,
                      child: pdflib.Text(
                        Textos.observacaoTitulo,
                        style: pdflib.TextStyle(
                          fontSize: 12,
                          fontWeight: pdflib.FontWeight.bold,
                        ),
                        textAlign: pdflib.TextAlign.center,
                      ),
                    );
                  } else {
                    return pdflib.Container();
                  }
                },
              ),
              pdflib.Container(
                width: 1000,
                margin: pdflib.EdgeInsets.all(10.0),
                child: pdflib.ListView.builder(
                  itemCount: observacoes.length,
                  itemBuilder: (context, index) {
                    return pdflib.Text(
                      observacoes.elementAt(index),
                      textAlign: pdflib.TextAlign.center,
                      style: pdflib.TextStyle(
                        fontSize: 11,
                        fontWeight: pdflib.FontWeight.bold,
                      ),
                    );
                  },
                ),
              ),
            ],
      ),
    );
    List<int> bytes = await pdf.save();
    salvarPDF(bytes, '$nomeEscala.pdf');
    escala = [];
    listaLegenda = [];
    _chavesOrdenadas = [];
  }

  validarOrientacaoPagina() {
    if (valorOrientacaoPagina == 0) {
      return pdflib.PageOrientation.landscape;
    } else {
      return pdflib.PageOrientation.portrait;
    }
  }

  validarOrientacaoPaginaGeral() {
    if (valorOrientacaoPagina == 0) {
      return PdfPageFormat.a4.landscape;
    } else {
      return PdfPageFormat.a4.portrait;
    }
  }

  listagemDados() {
    return <List<dynamic>>[
      listaLegenda,
      ...escala.map((linha) {
        return _chavesOrdenadas.asMap().entries.map((entry) {
          final int indiceColuna = entry.key;
          final dynamic chave = entry.value;
          final String valorBruto = (linha[chave] ?? '').toString();

          if (indiceColuna < 2) {
            return valorBruto;
          }
          return _formatarListaNomesExibicao(valorBruto);
        }).toList();
      }),
    ];
  }
}
