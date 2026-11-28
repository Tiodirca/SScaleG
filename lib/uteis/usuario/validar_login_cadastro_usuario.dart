import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sscaleg/uteis/constantes.dart';
import 'package:sscaleg/uteis/passar_pegar_dados.dart';

class ValidarLoginCadastroUsuario {
  static Future<String> fazerLogin(
      String email,
      String senha,
      BuildContext? context,
      ) async {
    final emailLimpo = email.trim();
    final senhaLimpa = senha.trim();

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailLimpo,
        password: senhaLimpa,
      );

      final user = credential.user;
      if (user != null) {
        await _passarInformacoes(
          user.uid,
          user.email ?? emailLimpo,
          senhaLimpa,
        );
        return Constantes.tipoNotificacaoSucesso;
      }

      return Constantes.tipoNotificacaoErro;
    } on FirebaseAuthException catch (e) {
      return e.code;
    } catch (e) {
      debugPrint('Erro inesperado no login: $e');
      return Constantes.tipoNotificacaoErro;
    }
  }

  static Future<String> criarCadastro(
      String email,
      String senha,
      BuildContext? context,
      ) async {
    final emailLimpo = email.trim();
    final senhaLimpa = senha.trim();

    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
        email: emailLimpo,
        password: senhaLimpa,
      );

      final user = credential.user;
      if (user != null) {
        await _criarDocumentoInicialUsuario(user.uid);
        await _passarInformacoes(
          user.uid,
          user.email ?? emailLimpo,
          senhaLimpa,
        );
        return Constantes.tipoNotificacaoSucesso;
      }

      return Constantes.tipoNotificacaoErro;
    } on FirebaseAuthException catch (e) {
      return e.code;
    } catch (e) {
      debugPrint('Erro inesperado no cadastro: $e');
      return Constantes.tipoNotificacaoErro;
    }
  }

  static Future<void> _criarDocumentoInicialUsuario(String uid) async {
    try {
      final db = FirebaseFirestore.instance;
      await db
          .collection(Constantes.fireBaseColecaoUsuarios)
          .doc(uid)
          .set(
        {Constantes.fireBaseCampoUsuarioEmailAlterado: ''},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('Erro ao criar documento do usuário: $e');
    }
  }

  static Future<void> _passarInformacoes(
      String uid,
      String email,
      String senha,
      ) async {
    final Map<String, dynamic> dados = {
      Constantes.infoUsuarioUID: uid,
      Constantes.infoUsuarioEmail: email,
    };
    await _gravarSenhaUsuario(senha);
    PassarPegarDados.passarInformacoesUsuario(dados);
  }

  static Future<void> _gravarSenhaUsuario(String senha) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(Constantes.infoUsuarioSenha, senha);
  }
}