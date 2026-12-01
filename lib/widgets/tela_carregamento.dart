import 'package:flutter/material.dart';

import '../Uteis/paleta_cores.dart';

class TelaCarregamento extends StatefulWidget {
   const TelaCarregamento({super.key,required this.status});

 final String status;

  @override
  State<TelaCarregamento> createState() => _TelaCarregamentoState();
}

class _TelaCarregamentoState extends State<TelaCarregamento> {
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
                    widget.status,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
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
