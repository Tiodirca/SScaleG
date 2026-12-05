import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sscaleg/uteis/constantes.dart';

/// Funções de normalização, separação e apresentação dos nomes dos voluntários.
class FormatadorNomes {
  FormatadorNomes._();

  static const Set<String> _conectoresMinusculos = {
    'da',
    'de',
    'do',
    'das',
    'dos',
    'e',
  };

  static String removerAcentos(String texto) {
    const mapaAcentos = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
      'ñ': 'n',
    };

    return texto
        .split('')
        .map((char) => mapaAcentos[char] ?? char)
        .join();
  }

  static String normalizarTextoComparacao(String texto) {
    return removerAcentos(texto.toLowerCase())
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String capitalizarPalavra(String palavra) {
    if (palavra.isEmpty) return palavra;
    final minuscula = palavra.toLowerCase();
    return minuscula[0].toUpperCase() + minuscula.substring(1);
  }

  static String padronizarCapitalizacaoNome(String nome) {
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
          return capitalizarPalavra(palavra);
        })
        .join(' ');
  }

  static List<String> separarNomesCelula(String texto) {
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

  static String formatarPrimeiroSegundoNome(String nomeCompleto) {
    final padronizado = padronizarCapitalizacaoNome(nomeCompleto);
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

  static String formatarListaNomesExibicao(String valorCelula) {
    final bruto = valorCelula.replaceAll('_', ' ').trim();
    if (bruto.isEmpty || bruto == '-') return bruto;

    final nomes = separarNomesCelula(bruto);
    if (nomes.isEmpty) return padronizarCapitalizacaoNome(bruto);

    return nomes.map(formatarPrimeiroSegundoNome).join(' e ');
  }

  static bool ehMarcadorSemVoluntario(String nome) {
    final nomeNormalizado = normalizarTextoComparacao(nome);
    return nomeNormalizado == 'sem voluntario' ||
        nomeNormalizado == 'sem voluntaria';
  }
}

/// Reúne as operações relacionadas à ordem e à apresentação das colunas.
class OrganizadorColunas {
  OrganizadorColunas._();

  static bool isColunaFixaInicio(dynamic chave) {
    final nome = chave.toString();
    return nome.contains(Constantes.dataCulto) ||
        nome.contains(Constantes.horarioTrabalho);
  }

  static bool isColunaFixaFim(dynamic chave) {
    return chave.toString() == Constantes.editar ||
        chave.toString() == Constantes.excluir;
  }

  static Map aplicarOrdemColunasNoMap(
    Map mapaBase,
    List<dynamic> colunasDinamicas,
  ) {
    final Map mapaOrdenado = {};

    for (final entry in mapaBase.entries) {
      if (isColunaFixaInicio(entry.key)) {
        mapaOrdenado[entry.key] = entry.value;
      }
    }

    for (final coluna in colunasDinamicas) {
      if (mapaBase.containsKey(coluna)) {
        mapaOrdenado[coluna] = mapaBase[coluna];
      }
    }

    for (final entry in mapaBase.entries) {
      if (!isColunaFixaInicio(entry.key) &&
          !isColunaFixaFim(entry.key) &&
          !mapaOrdenado.containsKey(entry.key)) {
        mapaOrdenado[entry.key] = entry.value;
      }
    }

    return mapaOrdenado;
  }

  static void sincronizarOrdemColunas(
    List<dynamic> chavesDisponiveis,
    List<dynamic> ordemColunasPersonalizada,
  ) {
    final dinamicasAtuais = chavesDisponiveis
        .where((chave) =>
            !isColunaFixaInicio(chave) && !isColunaFixaFim(chave))
        .toList();

    if (ordemColunasPersonalizada.isEmpty) {
      ordemColunasPersonalizada.addAll(dinamicasAtuais);
    } else {
      ordemColunasPersonalizada.removeWhere(
        (chave) => !dinamicasAtuais.contains(chave),
      );
      for (final chave in dinamicasAtuais) {
        if (!ordemColunasPersonalizada.contains(chave)) {
          ordemColunasPersonalizada.add(chave);
        }
      }
    }
  }

  static Map ordenarItemAItem(
    dynamic item,
    List<dynamic> ordemColunasPersonalizada,
  ) {
    final Map escalaOrdenadaMap = {};
    final List<MapEntry> escalaOrdenadaItemMap = [];
    escalaOrdenadaItemMap.addAll(item.entries);
    escalaOrdenadaItemMap.sort(
      (a, b) => a.key.toString().compareTo(b.key.toString()),
    );

    for (final element in escalaOrdenadaItemMap) {
      escalaOrdenadaMap[element.key] = element.value.toString().replaceAll(
        '_',
        ' ',
      );
    }

    sincronizarOrdemColunas(
      escalaOrdenadaMap.keys.toList(),
      ordemColunasPersonalizada,
    );
    return aplicarOrdemColunasNoMap(
      escalaOrdenadaMap,
      ordemColunasPersonalizada,
    );
  }

  static List ordenarListaPelaDataEHorario(List listaOrdenar) {
    listaOrdenar.sort((a, b) {
      final data = DateFormat('dd/MM/yyyy EEEE', 'pt_BR')
          .parse(a.values.elementAt(0))
          .compareTo(
            DateFormat('dd/MM/yyyy EEEE', 'pt_BR')
                .parse(b.values.elementAt(0)),
          );
      if (data != 0) return data;
      return a.values.elementAt(1).compareTo(b.values.elementAt(1));
    });
    return listaOrdenar;
  }

  static String formatarRotuloColuna(dynamic chave) {
    return chave
        .toString()
        .replaceAll('01_', '')
        .replaceAll('02_', '')
        .replaceAll('_', ' ')
        .toUpperCase();
  }
}
