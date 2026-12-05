part of '../telas/geracao_escalas/tela_gerar_escala.dart';

/// Tela de carregamento da geração de escalas.
class _TelaCarregamentoEscala extends StatelessWidget {
  final String etapa;
  final String avisoGemini;

  const _TelaCarregamentoEscala({required this.etapa, this.avisoGemini = ''});

  @override
  Widget build(BuildContext context) {
    double larguraTela = MediaQuery.of(context).size.width;
    double alturaTela = MediaQuery.of(context).size.height;

    return Container(
      padding: const EdgeInsets.all(10),
      width: larguraTela,
      height: alturaTela,
      color: PaletaCores.corAzulEscuro,
      child: Center(
        child: SizedBox(
          width: larguraTela * 0.9,
          height: 150,
          child: Card(
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(30)),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    etapa.replaceAll("_", " "),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (avisoGemini.trim().isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7E6),
                        border: Border.all(color: const Color(0xFFFFD27A)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            color: Color(0xFF946200),
                            size: 20,
                          ),
                          Expanded(
                            child: Text(
                              avisoGemini,
                              textAlign: TextAlign.start,
                              style: const TextStyle(
                                color: Color(0xFF6D4C00),
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation(PaletaCores.corCastanho),
                    strokeWidth: 3.0,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
