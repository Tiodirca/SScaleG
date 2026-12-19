import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../constantes.dart';

/// Persiste o endereço para o qual o Firebase enviou o link de confirmação.
///
/// O e-mail principal da conta é controlado pelo Firebase Authentication.
/// Este campo no Firestore serve apenas para a tela mostrar/re-enviar uma
/// solicitação pendente; ele não confirma por si só a alteração.
class ValidarAlteracaoEmail {
  static String nomeCampoEmailAlterado =
      Constantes.fireBaseCampoUsuarioEmailAlterado;
  static String nomeColecaoUsuariosFireBase =
      Constantes.fireBaseColecaoUsuarios;

  static DocumentReference<Map<String, dynamic>> _documentoUsuario(
      String uidUsuario,
      ) {
    return FirebaseFirestore.instance
        .collection(nomeColecaoUsuariosFireBase)
        .doc(uidUsuario);
  }

  /// Retorna o e-mail pendente ou uma string vazia quando não houver pedido.
  static Future<String> consultarEmailAlterado(String uidUsuario) async {
    try {
      final documento = await _documentoUsuario(uidUsuario).get(
        const GetOptions(source: Source.serverAndCache),
      );
      final valor = documento.data()?[nomeCampoEmailAlterado];
      return valor is String ? valor.trim() : '';
    } catch (e, stackTrace) {
      debugPrint('Erro ao consultar e-mail pendente: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Registra o endereço pendente sem sobrescrever outros campos do usuário.
  static Future<void> gravarEmailAlteradoValidacao(
      String uidUsuario,
      String emailPendente,
      ) async {
    await _documentoUsuario(uidUsuario).set(
      {nomeCampoEmailAlterado: emailPendente.trim()},
      SetOptions(merge: true),
    );
  }

  /// Limpa somente o campo de e-mail pendente, preservando o restante do doc.
  static Future<void> limparEmailAlterado(String uidUsuario) async {
    await _documentoUsuario(uidUsuario).set(
      {nomeCampoEmailAlterado: ''},
      SetOptions(merge: true),
    );
  }
}
