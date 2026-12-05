import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/usuario/validar_alteracao_email.dart';
import 'package:sscaleg/widgets/tela_carregamento.dart';
import 'package:sscaleg/widgets/widget_ajustar_horario.dart';
import '../uteis/textos.dart';

class TelaInicial extends StatefulWidget {
  const TelaInicial({super.key});

  @override
  State<TelaInicial> createState() => _TelaInicialState();
}

class _TelaInicialState extends State<TelaInicial> {
  final Estilo estilo = Estilo();
  String uidUsuario = '';
  String emailCadastrado = '';
  bool exibirTelaCarregamento = true;
  bool exibirWidgetAjustarHorario = false;
  Timer? _timerUi;
  final String nomeCampoEmailAlterado =
      Constantes.fireBaseCampoUsuarioEmailAlterado;
  final String nomeColecaoUsuariosFireBase =
      Constantes.fireBaseColecaoUsuarios;

  @override
  void initState() {
    super.initState();
    _timerUi = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [SystemUiOverlay.bottom],
      );
    });
    _inicializarUsuario();
  }

  @override
  void dispose() {
    _timerUi?.cancel();
    super.dispose();
  }

  Future<void> _inicializarUsuario() async {
    final dadosSalvos = PassarPegarDados.recuperarInformacoesUsuario();
    final userAtual = FirebaseAuth.instance.currentUser;

    uidUsuario = (dadosSalvos[Constantes.infoUsuarioUID] as String?) ??
        userAtual?.uid ??
        '';
    emailCadastrado = (dadosSalvos[Constantes.infoUsuarioEmail] as String?) ??
        userAtual?.email ??
        '';

    if (uidUsuario.isEmpty) {
      if (mounted) {
        setState(() {
          exibirTelaCarregamento = false;
        });
      }
      return;
    }

    passarInformacoes(uidUsuario, emailCadastrado);
    await chamarValidarConfirmacaoAlteracaoEmail(uidUsuario);
  }

  Future<void> chamarValidarConfirmacaoAlteracaoEmail(String uid) async {
    try {
      final String emailAlteracao =
      (await ValidarAlteracaoEmail.consultarEmailAlterado(uid)).trim();
      if (!mounted) return;

      if (emailAlteracao.isEmpty) {
        setState(() {
          exibirTelaCarregamento = false;
        });
        return;
      }

      await validarConfirmacaoAlteracaoEmail(uid, emailAlteracao);
    } catch (e) {
      debugPrint('Erro ao consultar e-mail alterado: $e');
      if (mounted) {
        setState(() {
          exibirTelaCarregamento = false;
        });
      }
    }
  }

  Future<void> validarConfirmacaoAlteracaoEmail(
      String uid,
      String emailAlteracao,
      ) async {
    final prefs = await SharedPreferences.getInstance();
    final String senhaUsuario =
        prefs.getString(Constantes.infoUsuarioSenha) ?? '';

    if (senhaUsuario.isEmpty) {
      if (mounted) {
        setState(() {
          exibirTelaCarregamento = false;
        });
      }
      return;
    }

    final AuthCredential credencial = EmailAuthProvider.credential(
      email: emailAlteracao,
      password: senhaUsuario,
    );

    try {
      await FirebaseAuth.instance.signInWithCredential(credencial);
      if (!mounted) return;
      await gravarEmailAlteradoBancoDados(uid, emailAlteracao);
    } on FirebaseAuthException catch (e) {
      debugPrint('Confirmação de e-mail pendente ou inválida: ${e.code}');
      if (mounted) {
        setState(() {
          exibirTelaCarregamento = false;
        });
      }
    } catch (e) {
      debugPrint('Erro ao validar confirmação de e-mail: $e');
      if (mounted) {
        setState(() {
          exibirTelaCarregamento = false;
        });
      }
    }
  }

  Future<void> gravarEmailAlteradoBancoDados(
      String uid,
      String emailAlteracao,
      ) async {
    try {
      final db = FirebaseFirestore.instance;
      await db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uid)
          .set(
        {nomeCampoEmailAlterado: ''},
        SetOptions(merge: true),
      );

      if (!mounted) return;
      setState(() {
        emailCadastrado = emailAlteracao;
        exibirTelaCarregamento = false;
      });
      passarInformacoes(uid, emailAlteracao);
    } catch (e) {
      debugPrint('Erro ao atualizar e-mail no Firestore: $e');
      if (mounted) {
        setState(() {
          exibirTelaCarregamento = false;
        });
      }
    }
  }

  void passarInformacoes(String uid, String email) {
    final Map<String, dynamic> dados = {
      Constantes.infoUsuarioUID: uid,
      Constantes.infoUsuarioEmail: email,
    };
    PassarPegarDados.passarInformacoesUsuario(dados);
  }

  Widget botao(String nomeBtn) => Container(
    margin: const EdgeInsets.all(10),
    width: 160,
    height: 40,
    child: FloatingActionButton(
      heroTag: nomeBtn,
      onPressed: () {
        if (nomeBtn == Textos.btnCriarEscala) {
          Navigator.pushReplacementNamed(
            context,
            Constantes.rotaTelaSelecaoLocalTrabalho,
          );
        } else if (nomeBtn == Textos.btnListarEscalas) {
          Navigator.pushReplacementNamed(
            context,
            Constantes.rotaTelaListagemEscalaBandoDados,
          );
        } else if (nomeBtn == Textos.btnDadosUsuario) {
          Navigator.pushReplacementNamed(
            context,
            Constantes.rotaTelaDadosUsuario,
          );
        }
      },
      child: Text(
        nomeBtn,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ),
  );

  Widget botoesIcones(IconData icone, String legenda) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 10),
    height: 40,
    width: 40,
    child: FloatingActionButton(
      tooltip: legenda,
      heroTag: icone.toString(),
      onPressed: () {
        if (icone == Constantes.iconeConfiguracao) {
          setState(() {
            exibirWidgetAjustarHorario = true;
          });
        } else if (icone == Constantes.iconeExclusao) {
          setState(() {
            exibirWidgetAjustarHorario = false;
          });
        }
      },
      child: Icon(icone, color: PaletaCores.corAzulEscuro, size: 30),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final double larguraTela = MediaQuery.of(context).size.width;
    final double alturaTela = MediaQuery.of(context).size.height;

    return Theme(
      data: estilo.estiloGeral,
      child: Builder(
        builder: (context) {
          if (exibirTelaCarregamento) {
            return TelaCarregamento(status: Textos.telaCarregamentoAguarde);
          }

          return Scaffold(
            appBar: AppBar(
              title: Text(Textos.nomeApp),
              leading:  Container(
                margin: EdgeInsets.all(5),
                child: Image(
                    image: AssetImage('assets/imagens/Logo.png'),
                    width: 10,
                    height: 10,
              )
              ),
              actions: [
                botoesIcones(
                  exibirWidgetAjustarHorario
                      ? Constantes.iconeExclusao
                      : Constantes.iconeConfiguracao,
                  exibirWidgetAjustarHorario
                      ? Textos.btnFechar
                      : Textos.btnConfiguracao,
                ),
              ],
            ),
            body: Container(
              width: larguraTela,
              height: alturaTela,
              color: Colors.white,
              child: Builder(
                builder: (context) {
                  if (exibirWidgetAjustarHorario) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        botao(Textos.btnDadosUsuario),
                        const WidgetAjustarHorario(),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: larguraTela,
                        height: alturaTela * 0.7,
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(
                                right: 10.0,
                                bottom: 20,
                              ),
                              width: larguraTela,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    Textos.telaInicialEmailCadastrado,
                                    style: const TextStyle(fontSize: 14),
                                    textAlign: TextAlign.center,
                                  ),
                                  Text(
                                    emailCadastrado,
                                    style:
                                    Theme.of(context).textTheme.titleSmall,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: larguraTela,
                              child: Text(
                                Textos.telaInicialDescricao,
                                style: Theme.of(context).textTheme.bodySmall,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            botao(Textos.btnCriarEscala),
                            botao(Textos.btnListarEscalas),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            bottomNavigationBar: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10.0),
              color: Colors.white,
              width: larguraTela,
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(Textos.versaoAppDescricao),
                  Text(
                    Textos.versaoAppNumero,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}