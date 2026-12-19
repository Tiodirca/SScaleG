import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sscaleg/Uteis/paleta_cores.dart';
import 'package:sscaleg/Widgets/tela_carregamento.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/estilo.dart';
import 'package:sscaleg/uteis/usuario/exclusao_dados.dart';
import 'package:sscaleg/uteis/metodos_auxiliares.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';
import 'package:sscaleg/uteis/textos.dart';
import 'package:sscaleg/uteis/usuario/validar_alteracao_email.dart';
import 'package:sscaleg/widgets/barra_navegacao_widget.dart';

class TelaDadosUsuario extends StatefulWidget {
  const TelaDadosUsuario({super.key});

  @override
  State<TelaDadosUsuario> createState() => _TelaDadosUsuarioState();
}

class _TelaDadosUsuarioState extends State<TelaDadosUsuario>
    with WidgetsBindingObserver {
  final Estilo estilo = Estilo();

  bool exibirWidgetCarregamento = false;
  bool exibirOcultarSenha = true;
  bool exibirOcultarTelaAutenticarUsuario = false;
  bool edicaoEmailAtiva = false;
  bool edicaoSenhaAtiva = false;
  bool _sincronizandoEmail = false;

  String tipoAcaoAutenticar = '';
  String emailAlteracao = '';
  String emailCadastrado = '';
  String uidUsuario = '';

  IconData iconeExibirSenha = Icons.visibility;

  final TextEditingController controleEmail = TextEditingController();
  final TextEditingController controleSenha = TextEditingController();
  final TextEditingController controleSenhaAutenticacao =
  TextEditingController();

  final formularioSenhaNova = GlobalKey<FormState>();
  final formularioEmailNovo = GlobalKey<FormState>();
  final formularioSenhaAutenticar = GlobalKey<FormState>();

  final String nomeColecaoFireBaseLocal =
      Constantes.fireBaseColecaoNomeLocaisTrabalho;
  final String nomeColecaoFireBaseVoluntario =
      Constantes.fireBaseColecaoNomeVoluntarios;
  final String nomeColecaoFireBaseObservacao =
      Constantes.fireBaseColecaoNomeObservacao;
  final String nomeColecaoFireBaseCabecalhoPDF =
      Constantes.fireBaseColecaoNomeCabecalhoPDF;
  final String nomeColecaoFireBaseDepartamentoData =
      Constantes.fireBaseColecaoNomeDepartamentosData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.pushReplacementNamed(
          context,
          Constantes.rotaTelaLoginCadastro,
        );
      });
      return;
    }

    uidUsuario = usuario.uid;
    emailCadastrado = usuario.email ?? '';
    controleEmail.text = emailCadastrado;

    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [SystemUiOverlay.bottom],
      ),
    );

    // Verifica se o usuário clicou no link de confirmação antes de abrir a tela.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_sincronizarEmailPendente());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ao voltar do aplicativo de e-mail, atualiza o perfil do Firebase Auth.
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_sincronizarEmailPendente());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controleEmail.dispose();
    controleSenha.dispose();
    controleSenhaAutenticacao.dispose();
    super.dispose();
  }

  Future<bool> _sincronizarEmailPendente() async {
    if (_sincronizandoEmail || uidUsuario.isEmpty) return false;
    _sincronizandoEmail = true;

    try {
      final usuarioAntes = FirebaseAuth.instance.currentUser;
      if (usuarioAntes == null || usuarioAntes.uid != uidUsuario) return false;

      await usuarioAntes.reload();
      final usuarioAtualizado = FirebaseAuth.instance.currentUser;
      if (usuarioAtualizado == null) return false;

      final emailAtual = (usuarioAtualizado.email ?? '').trim();
      final emailPendente =
      await ValidarAlteracaoEmail.consultarEmailAlterado(uidUsuario);

      final confirmacaoConcluida = emailPendente.isNotEmpty &&
          emailAtual.isNotEmpty &&
          emailAtual.toLowerCase() == emailPendente.toLowerCase();

      if (mounted) {
        setState(() {
          emailCadastrado = emailAtual;
          controleEmail.text = emailAtual;
          emailAlteracao = confirmacaoConcluida ? '' : emailPendente;
        });
      }

      if (confirmacaoConcluida) {
        // O Firebase Auth já confirmou a alteração. Atualiza o cache local e
        // tenta limpar o campo auxiliar sem bloquear a atualização visual caso
        // a gravação de limpeza falhe temporariamente.
        passarInformacoes(uidUsuario, emailAtual);
        try {
          await ValidarAlteracaoEmail.limparEmailAlterado(uidUsuario);
        } catch (e, stackTrace) {
          debugPrint('E-mail confirmado, mas não foi possível limpar o campo pendente: $e');
          debugPrintStack(stackTrace: stackTrace);
        }
      }

      return confirmacaoConcluida;
    } on FirebaseAuthException catch (e) {
      debugPrint('Erro ao atualizar usuário do Firebase Auth: ${e.code} - ${e.message}');
      return false;
    } catch (e, stackTrace) {
      debugPrint('Erro ao verificar confirmação de e-mail: $e');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    } finally {
      _sincronizandoEmail = false;
    }
  }

  Future<void> _verificarConfirmacaoManualmente() async {
    if (exibirWidgetCarregamento) return;
    setState(() => exibirWidgetCarregamento = true);

    final confirmado = await _sincronizarEmailPendente();

    if (!mounted) return;
    setState(() => exibirWidgetCarregamento = false);

    if (confirmado) {
      chamarExibirMensagemSucesso('E-mail confirmado e atualizado com sucesso.');
    } else if (emailAlteracao.isNotEmpty) {
      chamarExibirMensagemSucesso(
        'A confirmação ainda não foi identificada. Abra o link recebido no novo e-mail e tente novamente.',
      );
    } else {
      chamarExibirMensagemSucesso('Não há alteração de e-mail pendente.');
    }
  }

  void passarInformacoes(String uid, String email) {
    final Map<String, dynamic> dados = {
      Constantes.infoUsuarioUID: uid,
      Constantes.infoUsuarioEmail: email,
    };
    PassarPegarDados.passarInformacoesUsuario(dados);
  }

  Future<void> chamarSairConta() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      redirecionarTelaLoginCadastro();
    } catch (e) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.toString());
    }
  }

  void redirecionarTelaLoginCadastro() {
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaLoginCadastro);
  }

  Future<void> recarregarTela() async {
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, Constantes.rotaTelaDadosUsuario);
  }

  Widget chamarExibicaoOcultarSenha() {
    return IconButton(
      onPressed: () {
        setState(() {
          exibirOcultarSenha = !exibirOcultarSenha;
          iconeExibirSenha = exibirOcultarSenha
              ? Icons.visibility
              : Icons.visibility_off;
        });
      },
      icon: Icon(iconeExibirSenha),
    );
  }

  void chamarExibirMensagemSucesso(String mensagem) {
    MetodosAuxiliares.exibirMensagens(
      Constantes.tipoNotificacaoSucesso,
      mensagem,
      context,
    );
  }

  Future<void> chamarAutenticarUsuario() async {
    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não há usuário autenticado. Entre novamente na conta.');
      return;
    }

    setState(() => exibirWidgetCarregamento = true);

    try {
      final emailLogin = (usuario.email ?? emailCadastrado).trim();
      final credencial = EmailAuthProvider.credential(
        email: emailLogin,
        password: controleSenhaAutenticacao.text,
      );

      // Reautentica a sessão atual para permitir operações sensíveis.
      await usuario.reauthenticateWithCredential(credencial);

      if (!mounted) return;
      setState(() {
        exibirOcultarTelaAutenticarUsuario = false;
        exibirOcultarSenha = true;
        iconeExibirSenha = Icons.visibility;
        controleSenhaAutenticacao.clear();
      });

      await validarAcaoAutenticacao();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.message ?? e.code);
      debugPrint('Erro ao reautenticar usuário: ${e.code} - ${e.message}');
    } catch (e, stackTrace) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.toString());
      debugPrint('Erro inesperado ao reautenticar: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void chamarValidarErro(String erro) {
    MetodosAuxiliares.validarErro(erro, context);
  }

  Future<void> validarAcaoAutenticacao() async {
    if (tipoAcaoAutenticar == Constantes.acaoAutenticarExcluirConta) {
      await chamarDeletarDados();
    } else if (tipoAcaoAutenticar == Constantes.acaoAutenticarAlterarSenha) {
      await chamarAlterarSenha();
    } else if (tipoAcaoAutenticar == Constantes.acaoAutenticarAlterarEmail) {
      await chamarAlterarEmail();
    } else if (tipoAcaoAutenticar == Constantes.acaoAutenticarReenviarEmail) {
      await reenviarEmailAlteracao();
    } else if (mounted) {
      setState(() => exibirWidgetCarregamento = false);
    }
  }

  Future<void> chamarAlterarSenha() async {
    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não há usuário autenticado. Entre novamente na conta.');
      return;
    }

    try {
      final novaSenha = controleSenha.text;
      await usuario.updatePassword(novaSenha);

      // Mantido para compatibilidade com a estrutura atual do aplicativo.
      // A longo prazo, evite armazenar senhas em SharedPreferences.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(Constantes.infoUsuarioSenha, novaSenha);

      if (!mounted) return;
      chamarExibirMensagemSucesso(Textos.notificacaoSucesso);
      await recarregarTela();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.message ?? e.code);
      debugPrint('Erro ao alterar senha: ${e.code} - ${e.message}');
    } catch (e, stackTrace) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.toString());
      debugPrint('Erro inesperado ao alterar senha: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> chamarAlterarEmail() async {
    final usuario = FirebaseAuth.instance.currentUser;
    final novoEmail = controleEmail.text.trim();

    if (usuario == null) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não há usuário autenticado. Entre novamente na conta.');
      return;
    }

    if (novoEmail.isEmpty || !_emailValido(novoEmail)) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Informe um endereço de e-mail válido.');
      return;
    }

    final emailAtual = (usuario.email ?? emailCadastrado).trim();
    if (novoEmail.toLowerCase() == emailAtual.toLowerCase()) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('O novo e-mail é igual ao e-mail atual.');
      return;
    }

    String emailPendenteAnterior = '';

    try {
      // Guarda o pedido antes do envio para não perder o endereço caso o
      // aplicativo seja fechado logo depois do Firebase enviar a mensagem.
      emailPendenteAnterior =
      await ValidarAlteracaoEmail.consultarEmailAlterado(uidUsuario);
      await ValidarAlteracaoEmail.gravarEmailAlteradoValidacao(
        uidUsuario,
        novoEmail,
      );

      try {
        await usuario.verifyBeforeUpdateEmail(novoEmail);
      } catch (_) {
        // Se o envio falhar, restaura o pedido anterior (se existia).
        if (emailPendenteAnterior.isEmpty) {
          await ValidarAlteracaoEmail.limparEmailAlterado(uidUsuario);
        } else {
          await ValidarAlteracaoEmail.gravarEmailAlteradoValidacao(
            uidUsuario,
            emailPendenteAnterior,
          );
        }
        rethrow;
      }

      if (!mounted) return;
      setState(() {
        emailAlteracao = novoEmail;
        edicaoEmailAtiva = false;
        controleEmail.text = emailCadastrado;
        exibirWidgetCarregamento = false;
      });

      chamarExibirMensagemSucesso(
        'Enviamos um link de confirmação para $novoEmail. O e-mail da conta só será alterado depois que você abrir esse link.',
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.message ?? e.code);
      debugPrint('Erro ao solicitar alteração de e-mail: ${e.code} - ${e.message}');
    } catch (e, stackTrace) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não foi possível solicitar a alteração do e-mail. Tente novamente.');
      debugPrint('Erro ao solicitar alteração de e-mail: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> reenviarEmailAlteracao() async {
    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não há usuário autenticado. Entre novamente na conta.');
      return;
    }

    try {
      // Primeiro atualiza o usuário. Se já confirmou em outro dispositivo,
      // a tela reconhece a confirmação e não envia um link desnecessário.
      await _sincronizarEmailPendente();
      final emailPendente = emailAlteracao.trim();

      if (emailPendente.isEmpty) {
        if (mounted) setState(() => exibirWidgetCarregamento = false);
        chamarExibirMensagemSucesso('Não há e-mail pendente para reenviar.');
        return;
      }

      final usuarioAtual = FirebaseAuth.instance.currentUser;
      if (usuarioAtual == null) {
        throw StateError('A sessão do usuário não está mais ativa.');
      }
      await usuarioAtual.verifyBeforeUpdateEmail(emailPendente);

      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarExibirMensagemSucesso(
        'Enviamos novamente o link de confirmação para $emailPendente.',
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.message ?? e.code);
      debugPrint('Erro ao reenviar confirmação de e-mail: ${e.code} - ${e.message}');
    } catch (e, stackTrace) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não foi possível reenviar o e-mail de confirmação.');
      debugPrint('Erro ao reenviar confirmação: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  bool _emailValido(String email) {
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);
  }

  Future<void> chamarDeletarDados() async {
    try {
      final colecoes = <String>[
        nomeColecaoFireBaseLocal,
        nomeColecaoFireBaseVoluntario,
        nomeColecaoFireBaseObservacao,
        nomeColecaoFireBaseCabecalhoPDF,
        nomeColecaoFireBaseDepartamentoData,
      ];

      for (final nomeColecao in colecoes) {
        final excluido = await ExclusaoDados.chamarDeletarItemAItem(
          nomeColecao,
          uidUsuario,
        );
        if (!excluido) {
          throw StateError('Não foi possível excluir a coleção $nomeColecao.');
        }
      }

      final escalasExcluidas =
      await ExclusaoDados.buscarDadosDentroEscala(uidUsuario);
      if (!escalasExcluidas) {
        throw StateError('Não foi possível excluir todas as escalas.');
      }

      final documentoUsuarioExcluido =
      await ExclusaoDados.excluirDocumentoUsuario(uidUsuario);
      if (!documentoUsuarioExcluido) {
        throw StateError('Não foi possível excluir o documento do usuário.');
      }

      await chamarDeletarUsuario();
    } catch (e, stackTrace) {
      debugPrint('Erro ao excluir dados da conta: $e');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(Textos.notificacaoErro);
    }
  }

  Future<void> chamarDeletarUsuario() async {
    final usuario = FirebaseAuth.instance.currentUser;
    if (usuario == null) {
      if (mounted) setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro('Não há usuário autenticado para excluir.');
      return;
    }

    try {
      await usuario.delete();
      try {
        await FirebaseAuth.instance.signOut();
      } catch (e) {
        debugPrint('Aviso ao finalizar sessão após exclusão: $e');
      }

      if (!mounted) return;
      chamarExibirMensagemSucesso(Textos.notificacaoSucesso);
      redirecionarTelaLoginCadastro();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.message ?? e.code);
      debugPrint('Erro ao excluir usuário do Authentication: ${e.code} - ${e.message}');
    } catch (e, stackTrace) {
      if (!mounted) return;
      setState(() => exibirWidgetCarregamento = false);
      chamarValidarErro(e.toString());
      debugPrint('Erro inesperado ao excluir usuário: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> alerta(
      String tituloAlerta,
      String descricaoAlerta,
      String tipoAutenticacao,
      ) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext contextDialog) {
        String identificador;
        if (tipoAutenticacao == Constantes.acaoAutenticarAlterarSenha ||
            tipoAutenticacao == Constantes.acaoAutenticarExcluirConta) {
          identificador = emailCadastrado;
        } else if (tipoAutenticacao ==
            Constantes.acaoAutenticarReenviarEmail) {
          identificador = emailAlteracao;
        } else {
          identificador = controleEmail.text.trim();
        }

        return AlertDialog(
          title: Text(
            tituloAlerta,
            style: const TextStyle(color: Colors.black),
          ),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                Text(
                  descricaoAlerta,
                  style: const TextStyle(color: Colors.black),
                ),
                const SizedBox(height: 10),
                Text(
                  identificador,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Não', style: TextStyle(color: Colors.black)),
              onPressed: () => Navigator.of(contextDialog).pop(),
            ),
            TextButton(
              child: const Text('Sim', style: TextStyle(color: Colors.black)),
              onPressed: () {
                setState(() {
                  tipoAcaoAutenticar = tipoAutenticacao;
                  exibirOcultarTelaAutenticarUsuario = true;
                });
                Navigator.of(contextDialog).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Widget camposFormularioEmail(
      String label,
      TextEditingController controle,
      IconData icone,
      ) {
    return SizedBox(
      width: 300,
      height: 70,
      child: TextFormField(
        enabled: edicaoEmailAtiva,
        controller: controle,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        validator: (value) {
          final email = (value ?? '').trim();
          if (email.isEmpty) return Textos.erroCampoVazio;
          if (!_emailValido(email)) return 'Informe um e-mail válido.';
          if (email.toLowerCase() == emailCadastrado.toLowerCase()) {
            return 'Informe um endereço diferente do e-mail atual.';
          }
          if (emailAlteracao.isNotEmpty &&
              email.toLowerCase() == emailAlteracao.toLowerCase()) {
            return 'Este e-mail já aguarda confirmação. Use a opção de reenvio.';
          }
          return null;
        },
        decoration: InputDecoration(
          prefixIcon: Icon(icone),
          label: Text(label),
        ),
      ),
    );
  }

  Widget camposFormularioSenha(
      String label,
      TextEditingController controle,
      IconData icone,
      ) {
    return SizedBox(
      width: 300,
      height: 70,
      child: TextFormField(
        controller: controle,
        validator: (value) {
          if (value == null || value.isEmpty) return Textos.erroCampoVazio;
          if (value.length < 6) return 'A senha deve ter pelo menos 6 caracteres.';
          return null;
        },
        keyboardType: TextInputType.visiblePassword,
        obscureText: exibirOcultarSenha,
        decoration: InputDecoration(
          prefixIcon: Icon(icone),
          label: Text(label),
          suffixIcon: chamarExibicaoOcultarSenha(),
        ),
      ),
    );
  }

  Widget campoSenhaAutenticar() {
    return SizedBox(
      width: 300,
      height: 70,
      child: TextFormField(
        controller: controleSenhaAutenticacao,
        validator: (value) {
          if (value == null || value.isEmpty) return Textos.erroCampoVazio;
          return null;
        },
        keyboardType: TextInputType.visiblePassword,
        obscureText: exibirOcultarSenha,
        decoration: InputDecoration(
          prefixIcon: Icon(Constantes.iconeSenha),
          label: Text(
            tipoAcaoAutenticar == Constantes.acaoAutenticarAlterarSenha
                ? Textos.labelSenhaAntiga
                : Textos.labelSenha,
          ),
          suffixIcon: chamarExibicaoOcultarSenha(),
        ),
      ),
    );
  }

  Widget botao(String nomeBtn) {
    return Container(
      margin: const EdgeInsets.all(10),
      width: 110,
      height: 42,
      child: FloatingActionButton(
        heroTag: nomeBtn,
        onPressed: exibirWidgetCarregamento
            ? null
            : () {
          if (nomeBtn == Textos.btnSairConta) {
            chamarSairConta();
          } else if (nomeBtn == Textos.btnAutenticar) {
            if (formularioSenhaAutenticar.currentState?.validate() ??
                false) {
              chamarAutenticarUsuario();
            }
          } else if (nomeBtn == Textos.btnExcluirConta) {
            alerta(
              Textos.alertaExclusaoUsuario,
              Textos.descricaoAlertaExclusao,
              Constantes.acaoAutenticarExcluirConta,
            );
          } else if (nomeBtn == Textos.btnAlterarSenha) {
            setState(() {
              edicaoSenhaAtiva = true;
              edicaoEmailAtiva = false;
              controleSenha.clear();
            });
          } else if (nomeBtn == Textos.btnSalvar) {
            validarTipoSalvarAlteracaoDado();
          } else if (nomeBtn == Textos.btnReenviarEmail) {
            setState(() {
              tipoAcaoAutenticar =
                  Constantes.acaoAutenticarReenviarEmail;
              exibirOcultarTelaAutenticarUsuario = true;
            });
          }
        },
        child: Text(
          nomeBtn,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.black),
        ),
      ),
    );
  }

  void validarTipoSalvarAlteracaoDado() {
    if (edicaoEmailAtiva) {
      if (formularioEmailNovo.currentState?.validate() ?? false) {
        alerta(
          Textos.tituloAlertaAlterarEmail,
          Textos.descricaoAlertaAlterarEmail,
          Constantes.acaoAutenticarAlterarEmail,
        );
      }
    } else if (edicaoSenhaAtiva) {
      if (formularioSenhaNova.currentState?.validate() ?? false) {
        alerta(
          Textos.tituloAlertaAlterarSenha,
          Textos.descricaoAlertaAlterarSenha,
          Constantes.acaoAutenticarAlterarSenha,
        );
      }
    }
  }

  Widget botoesIcones(String label) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      height: 35,
      width: 35,
      child: FloatingActionButton(
        heroTag: label,
        onPressed: exibirWidgetCarregamento
            ? null
            : () {
          if (label == Textos.labelEmail) {
            setState(() {
              edicaoEmailAtiva = true;
              edicaoSenhaAtiva = false;
              controleEmail.text = emailCadastrado;
            });
          } else if (label == Textos.btnExcluir) {
            setState(() {
              tipoAcaoAutenticar = '';
              exibirOcultarSenha = true;
              iconeExibirSenha = Icons.visibility;
              controleSenhaAutenticacao.clear();
              controleSenha.clear();
              exibirOcultarTelaAutenticarUsuario = false;
              edicaoEmailAtiva = false;
              edicaoSenhaAtiva = false;
              controleEmail.text = emailCadastrado;
            });
          }
        },
        child: Icon(
          label != Constantes.excluir
              ? Constantes.iconeEditar
              : Constantes.iconeExclusao,
          color: PaletaCores.corAzulEscuro,
          size: 30,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alturaTela = MediaQuery.of(context).size.height;
    final larguraTela = MediaQuery.of(context).size.width;

    return Theme(
      data: estilo.estiloGeral,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: exibirWidgetCarregamento
            ? TelaCarregamento(status: Textos.telaCarregamentoAguarde)
            : Scaffold(
          appBar: AppBar(
            title: Text(Textos.telaDadosUsuarioTitulo),
            leading: IconButton(
              color: Colors.white,
              onPressed: () {
                Navigator.pushReplacementNamed(
                  context,
                  Constantes.rotaTelaInicial,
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
              child: exibirOcultarTelaAutenticarUsuario
                  ? SizedBox(
                height: 300,
                width: larguraTela,
                child: Card(
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.all(10),
                        child: Text(
                          Textos.telaDadosUsuarioAutenticarDescricao,
                          style: const TextStyle(fontSize: 18),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Form(
                        key: formularioSenhaAutenticar,
                        child: campoSenhaAutenticar(),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          botao(Textos.btnAutenticar),
                          botoesIcones(Textos.btnExcluir),
                        ],
                      ),
                    ],
                  ),
                ),
              )
                  : Column(
                children: [
                  Container(
                    margin: const EdgeInsets.all(10),
                    width: larguraTela,
                    child: Text(
                      Textos.telaDadosUsuarioDescricao,
                      style: const TextStyle(fontSize: 18),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Form(
                    key: formularioEmailNovo,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Visibility(
                          visible: !edicaoSenhaAtiva,
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                MainAxisAlignment.center,
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  camposFormularioEmail(
                                    Textos.labelEmail,
                                    controleEmail,
                                    Constantes.iconeEmail,
                                  ),
                                  if (!edicaoEmailAtiva)
                                    botoesIcones(Textos.labelEmail),
                                ],
                              ),
                              if (emailAlteracao.isNotEmpty &&
                                  !edicaoEmailAtiva)
                                Padding(
                                  padding:
                                  const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        Textos
                                            .telaDadosUsuarioEmailAlterado,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontWeight:
                                          FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(emailAlteracao),
                                      TextButton.icon(
                                        onPressed:
                                        _verificarConfirmacaoManualmente,
                                        icon: const Icon(
                                          Icons.verified_outlined,
                                        ),
                                        label: const Text(
                                          'Já confirmei: verificar e-mail',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Visibility(
                          visible: edicaoSenhaAtiva,
                          child: Form(
                            key: formularioSenhaNova,
                            child: camposFormularioSenha(
                              Textos.labelSenhaNova,
                              controleSenha,
                              Constantes.iconeSenha,
                            ),
                          ),
                        ),
                        if (edicaoSenhaAtiva || edicaoEmailAtiva)
                          Row(
                            mainAxisAlignment:
                            MainAxisAlignment.center,
                            children: [
                              botao(Textos.btnSalvar),
                              botoesIcones(Textos.btnExcluir),
                            ],
                          )
                        else
                          Wrap(
                            alignment: WrapAlignment.center,
                            children: [
                              botao(Textos.btnAlterarSenha),
                              if (emailAlteracao.isNotEmpty)
                                botao(Textos.btnReenviarEmail),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: Container(
            width: larguraTela,
            color: Colors.white,
            height: 140,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Visibility(
                  visible: !exibirOcultarTelaAutenticarUsuario,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      botao(Textos.btnSairConta),
                      botao(Textos.btnExcluirConta),
                    ],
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
