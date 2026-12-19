import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/textos.dart';

import 'componentes_escala_detalhada.dart';

/// Centraliza a pesquisa de voluntários, o destaque na tabela e a contagem.
///
/// A tela principal recebe apenas o nome selecionado e a origem do filtro,
/// ficando responsável por reconstruir as linhas da tabela.
class PesquisaContagemVoluntarios extends StatefulWidget {
  const PesquisaContagemVoluntarios({
    super.key,
    required this.larguraTela,
    required this.nomeTabela,
    required this.linhasEscala,
    required this.nomeEmDestaque,
    required this.onFiltroAlterado,
    required this.onVisibilidadePesquisaAlterada,
  });

  final double larguraTela;
  final String nomeTabela;
  final List<dynamic> linhasEscala;
  final String nomeEmDestaque;
  final void Function(String nome, bool veioDaContagem) onFiltroAlterado;
  final ValueChanged<bool> onVisibilidadePesquisaAlterada;

  @override
  PesquisaContagemVoluntariosState createState() =>
      PesquisaContagemVoluntariosState();

  /// Compara o texto de uma célula com o nome pesquisado.
  /// Quando o nome vem da contagem, também permite localizar células que
  /// contenham somente o primeiro nome, mantendo o comportamento anterior.
  static bool correspondeNomeFoco({
    required String textoCelula,
    required String nomeBusca,
    required bool focoVindoDaContagem,
  }) {
    final buscaNorm = FormatadorNomes.normalizarTextoComparacao(nomeBusca);
    if (buscaNorm.isEmpty) return false;

    final celulaNorm = FormatadorNomes.normalizarTextoComparacao(textoCelula);
    if (celulaNorm.contains(buscaNorm)) return true;

    if (focoVindoDaContagem) {
      final partesBusca = buscaNorm.split(' ');
      if (partesBusca.length > 1) {
        final primeiroNomeBusca = partesBusca.first;
        final nomesCelula = FormatadorNomes.separarNomesCelula(textoCelula);

        for (final nomeCelula in nomesCelula) {
          if (FormatadorNomes.normalizarTextoComparacao(nomeCelula) ==
              primeiroNomeBusca) {
            return true;
          }
        }
      }
    }

    return false;
  }
}

class PesquisaContagemVoluntariosState
    extends State<PesquisaContagemVoluntarios> {
  final TextEditingController _controladorPesquisa = TextEditingController();
  final GlobalKey<FormState> _chaveFormulario = GlobalKey<FormState>();
  bool _barraPesquisaVisivel = false;

  @override
  void dispose() {
    _controladorPesquisa.dispose();
    super.dispose();
  }

  /// Abre a barra de pesquisa a partir do botão da AppBar.
  void abrirBarraPesquisa() {
    if (!mounted) return;

    setState(() => _barraPesquisaVisivel = true);
    widget.onVisibilidadePesquisaAlterada(true);

    // Ao abrir a pesquisa, deixa de aplicar a tolerância de primeiro nome
    // que é usada quando o voluntário é selecionado pela contagem.
    if (widget.nomeEmDestaque.isNotEmpty) {
      widget.onFiltroAlterado(widget.nomeEmDestaque, false);
    }
  }

  /// Fecha a pesquisa e remove o destaque da tabela.
  void fecharELimpar({bool notificarAlteracao = true}) {
    if (!mounted) return;

    setState(() => _barraPesquisaVisivel = false);
    widget.onVisibilidadePesquisaAlterada(false);
    _controladorPesquisa.clear();

    if (notificarAlteracao) {
      widget.onFiltroAlterado('', false);
    }
  }

  void _pesquisar() {
    if (!(_chaveFormulario.currentState?.validate() ?? false)) return;

    final nome = _controladorPesquisa.text.trim();
    if (nome.isEmpty) return;

    widget.onFiltroAlterado(nome, false);
  }

  void _limparDestaque() {
    _controladorPesquisa.clear();
    widget.onFiltroAlterado('', false);
  }

  void _selecionarVoluntarioDaContagem(String nome) {
    setState(() => _barraPesquisaVisivel = false);
    widget.onVisibilidadePesquisaAlterada(false);
    _controladorPesquisa.clear();
    widget.onFiltroAlterado(nome, true);
  }

  List<MapEntry<String, int>> _calcularContagemVoluntarios() {
    final Map<String, int> contagemCompostos = {};
    final Map<String, String> exibicaoCompostos = {};
    final Map<String, int> contagemSimples = {};
    final Map<String, String> exibicaoSimples = {};

    for (final linha in widget.linhasEscala) {
      if (linha is! Map) continue;

      for (final entry in linha.entries) {
        if (OrganizadorColunas.isColunaFixaInicio(entry.key) ||
            OrganizadorColunas.isColunaFixaFim(entry.key)) {
          continue;
        }

        final valorBruto = entry.value?.toString().trim() ?? '';
        final nomes = FormatadorNomes.separarNomesCelula(valorBruto);

        for (final nome in nomes) {
          if (FormatadorNomes.ehMarcadorSemVoluntario(nome)) continue;

          final nomeFormatado = FormatadorNomes.formatarPrimeiroSegundoNome(
            nome,
          );
          if (nomeFormatado.isEmpty || nomeFormatado == '-') continue;

          final chaveNormalizada = FormatadorNomes.normalizarTextoComparacao(
            nomeFormatado,
          );
          if (chaveNormalizada.isEmpty) continue;

          final partes = chaveNormalizada.split(' ');
          if (partes.length > 1) {
            contagemCompostos[chaveNormalizada] =
                (contagemCompostos[chaveNormalizada] ?? 0) + 1;
            exibicaoCompostos.putIfAbsent(
              chaveNormalizada,
              () => nomeFormatado,
            );
          } else {
            final primeiroNorm = partes.first;
            contagemSimples[primeiroNorm] =
                (contagemSimples[primeiroNorm] ?? 0) + 1;
            exibicaoSimples.putIfAbsent(
              primeiroNorm,
              () => FormatadorNomes.capitalizarPalavra(nomeFormatado),
            );
          }
        }
      }
    }

    final Map<String, int> contagemFinal = Map<String, int>.from(
      contagemCompostos,
    );
    final Map<String, String> exibicaoFinal = Map<String, String>.from(
      exibicaoCompostos,
    );

    for (final simplesEntry in contagemSimples.entries) {
      final primeiroNomeNorm = simplesEntry.key;
      final qtdSimples = simplesEntry.value;

      final compostosMesmoPrimeiroNome =
          contagemCompostos.entries
              .where((entry) => entry.key.split(' ').first == primeiroNomeNorm)
              .toList();

      if (compostosMesmoPrimeiroNome.isNotEmpty) {
        compostosMesmoPrimeiroNome.sort((a, b) => b.value.compareTo(a.value));
        final chaveDestino = compostosMesmoPrimeiroNome.first.key;
        contagemFinal[chaveDestino] =
            (contagemFinal[chaveDestino] ?? 0) + qtdSimples;
      } else {
        contagemFinal[primeiroNomeNorm] =
            (contagemFinal[primeiroNomeNorm] ?? 0) + qtdSimples;
        exibicaoFinal.putIfAbsent(
          primeiroNomeNorm,
          () => exibicaoSimples[primeiroNomeNorm] ?? primeiroNomeNorm,
        );
      }
    }

    final listaOrdenada =
        contagemFinal.entries
            .map(
              (entry) =>
                  MapEntry(exibicaoFinal[entry.key] ?? entry.key, entry.value),
            )
            .toList();

    listaOrdenada.sort((a, b) {
      final comparacaoQuantidade = b.value.compareTo(a.value);
      if (comparacaoQuantidade != 0) return comparacaoQuantidade;

      return FormatadorNomes.normalizarTextoComparacao(
        a.key,
      ).compareTo(FormatadorNomes.normalizarTextoComparacao(b.key));
    });

    return listaOrdenada;
  }

  Future<void> abrirDialogContagem() async {
    final contagem = _calcularContagemVoluntarios();
    final textoFormatado = contagem
        .map((item) => '${item.key} = ${item.value}')
        .join('\n');

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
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
                          onTap: () {
                            Navigator.of(dialogContext).pop();
                            _selecionarVoluntarioDaContagem(item.key);
                          },
                          leading: const Icon(
                            Icons.person_search,
                            size: 20,
                            color: PaletaCores.corAzulEscuro,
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
                  if (dialogContext.mounted) {
                    MetodosAuxiliares.exibirMensagens(
                      Constantes.tipoNotificacaoSucesso,
                      'Contagem copiada!',
                      dialogContext,
                    );
                  }
                },
                icon: const Icon(Icons.copy, size: 18, color: Colors.black),
                label: const Text(
                  'Copiar',
                  style: TextStyle(color: Colors.black),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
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

  Widget _botaoIcone({
    required IconData icone,
    required Color cor,
    required double largura,
    required double altura,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5.0),
      width: largura,
      height: altura,
      child: FloatingActionButton(
        tooltip: tooltip,
        heroTag: icone.toString(),
        onPressed: onPressed,
        child: Icon(icone, color: cor, size: 25),
      ),
    );
  }

  Widget _barraPesquisa() {
    return Container(
      padding: const EdgeInsets.all(10),
      child: Wrap(
        children: [
          Container(
            width: Platform.isAndroid || Platform.isIOS ? 200 : 300,
            height: 80,
            color: Colors.white,
            child: Form(
              key: _chaveFormulario,
              child: TextFormField(
                controller: _controladorPesquisa,
                onFieldSubmitted: (_) => _pesquisar(),
                decoration: InputDecoration(
                  hintText: Textos.labelTextFieldCampo,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return Textos.erroCampoVazio;
                  }
                  return null;
                },
              ),
            ),
          ),
          _botaoIcone(
            icone: Constantes.iconeBarraPesquisar,
            cor: PaletaCores.corVerdeCiano,
            largura: 40,
            altura: 40,
            tooltip: Textos.telaEscalaDetalhadaLegandaToolTipPesquisar,
            onPressed: _pesquisar,
          ),
          _botaoIcone(
            icone: Constantes.iconeExclusao,
            cor: PaletaCores.corRosaAvermelhado,
            largura: 35,
            altura: 35,
            tooltip: Textos.telaEscalaDetalhadaLegandaToolTipFechar,
            onPressed: fecharELimpar,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            SingleChildScrollView(
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10.0),
                    width: widget.larguraTela,
                    child: Text(
                      Textos.descricaoTabelaSelecionada + widget.nomeTabela,
                      textAlign: TextAlign.end,
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(
                      vertical: 10.0,
                      horizontal: 0,
                    ),
                    width: widget.larguraTela,
                    child: Text(
                      Textos.telaEscalaDetalhadaDescricaoItens,
                      style: const TextStyle(fontSize: 18),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
            if (_barraPesquisaVisivel)
              Positioned(right: 0, child: Center(child: _barraPesquisa())),
          ],
        ),
        if (widget.nomeEmDestaque.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 12.0,
              vertical: 4.0,
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: ActionChip(
                avatar: const Icon(Icons.close, size: 16, color: Colors.green),
                label: Text(
                  'Limpar destaque: ${widget.nomeEmDestaque}',
                  style: const TextStyle(color: Colors.black, fontSize: 12),
                ),
                side: const BorderSide(color: Colors.green),
                backgroundColor: Colors.white,
                onPressed: _limparDestaque,
              ),
            ),
          ),
      ],
    );
  }
}
