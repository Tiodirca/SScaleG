import 'dart:async';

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
  StreamSubscription<User?>? _authSubscription;
  Timer? _splashTimer;
  bool _jaRedirecionou = false;

  @override
  void initState() {
    super.initState();
    chamarMetodoGravarDadosSharePreferences();
    _splashTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      validarUsuarioLogado();
    });
  }

  void validarUsuarioLogado() {
    _authSubscription?.cancel();
    _authSubscription =
        FirebaseAuth.instance.authStateChanges().listen((User? user) async {
          if (!mounted || _jaRedirecionou) return;
          _jaRedirecionou = true;

          await _authSubscription?.cancel();
          _authSubscription = null;

          if (!mounted) return;

          if (user != null) {
            debugPrint('Usuario Logado');
            passarInformacoes(user.uid, user.email ?? '');
            redirecionarTelaInicial();
          } else {
            debugPrint('Sem Usuario Logado');
            redirecionarTelaLoginCadastro();
          }
        });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  void redirecionarTelaLoginCadastro() {
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaLoginCadastro);
  }

  void redirecionarTelaInicial() {
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaInicial);
  }

  void passarInformacoes(String uid, String email) {
    final Map<String, dynamic> dados = {
      Constantes.infoUsuarioUID: uid,
      Constantes.infoUsuarioEmail: email,
    };
    PassarPegarDados.passarInformacoesUsuario(dados);
  }

  void chamarMetodoGravarDadosSharePreferences() {
    definirHorarioInicioTrabalho();
    definirHorarioTrocaTurnoTrabalho();
  }

  void definirHorarioInicioTrabalho() {
    final String horarioSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoSemana,
      false,
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesAjustarHorarioSemana,
      horarioSemana,
    );
    final String horarioFinalSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoFinalSemana,
      false,
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesAjustarHorarioFinalSemana,
      horarioFinalSemana,
    );
  }

  void definirHorarioTrocaTurnoTrabalho() {
    final String horarioTrocaSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoTrocaSemana,
      true,
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesTrocaHorarioSemana,
      horarioTrocaSemana,
    );
    final String horarioTrocaFinalSemana = MetodosAuxiliares.formatarHorarioAjuste(
      Constantes.horarioPadraoTrocaFinalSemana,
      true,
    );
    MetodosAuxiliares.gravarHorarioInicioTrabalhoDefinido(
      Constantes.sharePreferencesTrocaHorarioFinalSemana,
      horarioTrocaFinalSemana,
    );
  }

  @override
  Widget build(BuildContext context) {
    final double alturaTela = MediaQuery.of(context).size.height;
    final double larguraTela = MediaQuery.of(context).size.width;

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
                  child: TelaCarregamento(status: Textos.telaCarregamentoAguarde),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}