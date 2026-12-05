import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/uteis/usuario/validar_login_cadastro_usuario.dart';

class TelaLoginCadastro extends StatefulWidget {
  const TelaLoginCadastro({super.key});

  @override
  State<TelaLoginCadastro> createState() => _TelaLoginCadastroState();
}

class _TelaLoginCadastroState extends State<TelaLoginCadastro> {
  final Estilo estilo = Estilo();
  bool exibirWidgetCarregamento = false;
  bool exibirOcultarSenha = true;
  IconData iconeExibirSenha = Icons.visibility;
  final TextEditingController controleEmail = TextEditingController();
  final TextEditingController controleSenha = TextEditingController();
  final GlobalKey<FormState> _formKeyFormulario = GlobalKey<FormState>();
  Timer? _timerUi;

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
  }

  @override
  void dispose() {
    _timerUi?.cancel();
    controleEmail.dispose();
    controleSenha.dispose();
    super.dispose();
  }

  Widget botao(String nomeBtn, BuildContext context) => Container(
    margin: const EdgeInsets.all(10),
    width: 110,
    height: 42,
    child: FloatingActionButton(
      onPressed: () {
        FocusScope.of(context).unfocus();
        if (_formKeyFormulario.currentState!.validate()) {
          setState(() {
            exibirWidgetCarregamento = true;
          });
          if (nomeBtn == Textos.btnLogin) {
            chamarValidarLogin();
          } else if (nomeBtn == Textos.btnCadastrar) {
            chamarValidarCriarCadastro();
          }
        }
      },
      child: Text(
        nomeBtn,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black),
      ),
    ),
  );

  Future<void> chamarValidarLogin() async {
    final retorno = await ValidarLoginCadastroUsuario.fazerLogin(
      controleEmail.text,
      controleSenha.text,
      context,
    );
    if (!mounted) return;

    if (retorno == Constantes.tipoNotificacaoSucesso) {
      redirecionarTelaInicial();
    } else {
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarValidarErro(retorno);
    }
  }

  Future<void> chamarValidarCriarCadastro() async {
    final retorno = await ValidarLoginCadastroUsuario.criarCadastro(
      controleEmail.text,
      controleSenha.text,
      context,
    );
    if (!mounted) return;

    if (retorno == Constantes.tipoNotificacaoSucesso) {
      redirecionarTelaInicial();
    } else {
      setState(() {
        exibirWidgetCarregamento = false;
      });
      chamarValidarErro(retorno);
    }
  }

  void chamarValidarErro(String erro) {
    if (!mounted) return;
    MetodosAuxiliares.validarErro(erro, context);
  }

  void redirecionarTelaInicial() {
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaInicial);
  }

  Widget chamarExibicaoOcultarSenha() {
    return IconButton(
      onPressed: () {
        setState(() {
          exibirOcultarSenha = !exibirOcultarSenha;
          iconeExibirSenha =
              exibirOcultarSenha ? Icons.visibility : Icons.visibility_off;
        });
      },
      icon: Icon(iconeExibirSenha),
    );
  }

  String? _validarCampo(String label, String? value) {
    final texto = (value ?? '').trim();
    if (texto.isEmpty) {
      return Textos.erroCampoVazio;
    }
    if (label == Textos.labelEmail &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(texto)) {
      return 'Informe um e-mail válido';
    }
    if (label == Textos.labelSenha && texto.length < 6) {
      return 'A senha deve ter pelo menos 6 caracteres';
    }
    return null;
  }

  Widget camposFormulario(
    String label,
    TextEditingController controle,
    IconData icone,
  ) => SizedBox(
    width: 300,
    height: 75,
    child: TextFormField(
      controller: controle,
      validator: (value) => _validarCampo(label, value),
      keyboardType:
          label == Textos.labelEmail
              ? TextInputType.emailAddress
              : TextInputType.text,
      obscureText: label == Textos.labelSenha ? exibirOcultarSenha : false,
      decoration: InputDecoration(
        prefixIcon: Icon(icone),
        labelText: label,
        suffixIcon:
            label == Textos.labelSenha ? chamarExibicaoOcultarSenha() : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final double alturaTela = MediaQuery.of(context).size.height;
    final double larguraTela = MediaQuery.of(context).size.width;

    return Theme(
      data: estilo.estiloGeral,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Builder(
          builder: (context) {
            if (exibirWidgetCarregamento) {
              return TelaCarregamento(status: Textos.telaCarregamentoAguarde);
            }

            return Scaffold(
              appBar: AppBar(
                title: Text(Textos.nomeApp),
                leading: Container(
                  margin: EdgeInsets.all(5),
                  child: Image(
                    image: AssetImage('assets/imagens/Logo.png'),
                    width: 10,
                    height: 10,
                  ),
                ),
              ),
              body: Container(
                color: Colors.white,
                width: larguraTela,
                height: alturaTela,
                child: SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: Column(
                    children: [
                      SizedBox(
                        width: larguraTela,
                        child: Text(
                          Textos.telaLoginUsuarioDescricao,
                          style: const TextStyle(fontSize: 18),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Form(
                        key: _formKeyFormulario,
                        child: Column(
                          children: [
                            camposFormulario(
                              Textos.labelEmail,
                              controleEmail,
                              Constantes.iconeEmail,
                            ),
                            camposFormulario(
                              Textos.labelSenha,
                              controleSenha,
                              Constantes.iconeSenha,
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          botao(Textos.btnLogin, context),
                          botao(Textos.btnCadastrar, context),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
