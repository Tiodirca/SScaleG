import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import '../Uteis/paleta_cores.dart';
import '../Widgets/tela_carregamento.dart';
import '../uteis/constantes.dart';

class TelaSplashScreen extends StatefulWidget {
  const TelaSplashScreen({super.key});

  @override
  State<TelaSplashScreen> createState() => _TelaSplashScreenState();
}

class _TelaSplashScreenState extends State<TelaSplashScreen> {
  late StreamSubscription<User?> validacao;
  int index = 0;
  String emailAlteracao = "";
  String usuarioEmail = "";
  String usuarioUID = "";
  String nomeCampoEmailAlterado = Constantes.fireBaseCampoUsuarioEmailAlterado;
  String nomeColecaoUsuariosFireBase = Constantes.fireBaseColecaoUsuarios;

  @override
  void initState() {
    super.initState();
    chamarMetodoGravarDadosSharePreferences();
    Timer(const Duration(seconds: 2), () {
      validarUsuarioLogado();
    });
  }

  validarUsuarioLogado() async {
    validacao = FirebaseAuth.instance.authStateChanges().listen((
      User? user,
    ) async {
      print('fdsfsdf');
      index++;
      print(index);
      if (user != null) {
        debugPrint("Usuario Logado");
        usuarioEmail = user.email.toString();
        usuarioUID = user.uid.toString();
        passarInformacoes(usuarioUID, usuarioEmail);
        redirecionarTelaInicial();
      } else {
        print("sdadsa");
        debugPrint("Sem Usuario Logado");
        redirecionarTelaLoginCadastro();
      }
      if(Platform.isIOS || Platform.isAndroid)
      if (index == 2 && (!Platform.isIOS || !Platform.isAndroid) ||
          index == 1 && (Platform.isIOS || Platform.isAndroid)) {
        index = 0;
        print('asdada');

      }
      print("cxzczxcz");
    });
  }

  @override
  void dispose() {
    super.dispose();
    validacao.cancel();
  }

  redirecionarTelaLoginCadastro() {
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaLoginCadastro);
  }

  redirecionarTelaInicial() {
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaInicial);
  }

  passarInformacoes(String uid, String email) {
    Map dados = {};
    dados[Constantes.infoUsuarioUID] = uid;
    dados[Constantes.infoUsuarioEmail] = email;
    PassarPegarDados.passarInformacoesUsuario(dados);
  }

  chamarMetodoGravarDadosSharePreferences() {
    definirHorarioInicioTrabalho();
    definirHorarioTrocaTurnoTrabalho();
  }

  definirHorarioInicioTrabalho() {
    String horarioSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoSemana,false
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesAjustarHorarioSemana,
      horarioSemana,
    );
    String horarioFinalSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoFinalSemana,false
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesAjustarHorarioFinalSemana,
      horarioFinalSemana,
    );
  }

  definirHorarioTrocaTurnoTrabalho() {
    String horarioTrocaSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoTrocaSemana,true
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesTrocaHorarioSemana,
      horarioTrocaSemana,
    );
    String horarioTrocaFinalSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoTrocaFinalSemana,true
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesTrocaHorarioFinalSemana,
      horarioTrocaFinalSemana,
    );
  }

  @override
  Widget build(BuildContext context) {
    double alturaTela = MediaQuery.of(context).size.height;
    double larguraTela = MediaQuery.of(context).size.width;
    return Scaffold(
      body: Container(
        height: alturaTela,
        width: larguraTela,
        color: PaletaCores.corAzulEscuro,
        child: SingleChildScrollView(
          child: SizedBox(
            width: larguraTela,
            height: alturaTela,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Image(
                  image: AssetImage('assets/imagens/Logo.png'),
                  width: 200,
                  height: 200,
                ),
                SizedBox(
                  width: larguraTela,
                  height: 200,
                  child: TelaCarregamento(status: Textos.telaCarregamentoAguarde,)
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
