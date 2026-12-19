import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../constantes.dart';

/// Exclusão dos dados Firestore pertencentes a um usuário.
///
/// O Firestore não exclui subcoleções ao excluir um documento pai. Por isso,
/// as subcoleções conhecidas das escalas são removidas antes dos documentos
/// das próprias escalas. As operações são aguardadas e processadas em lotes.
class ExclusaoDados {
  // Mantidos públicos para compatibilidade com outros arquivos do projeto.
  static String nomeColecaoUsuariosFireBase =
      Constantes.fireBaseColecaoUsuarios;
  static String nomeColecaoFireBaseLocal =
      Constantes.fireBaseColecaoNomeLocaisTrabalho;
  static String nomeColecaoFireBaseVoluntario =
      Constantes.fireBaseColecaoNomeVoluntarios;
  static String nomeColecaoFireBaseObservacao =
      Constantes.fireBaseColecaoNomeObservacao;
  static String nomeColecaoFireBaseCabecalhoPDF =
      Constantes.fireBaseColecaoNomeCabecalhoPDF;
  static String nomeColecaoFireBaseEscalas = Constantes.fireBaseColecaoEscalas;
  static String nomeColecaoFireBaseDepartamentoData =
      Constantes.fireBaseColecaoNomeDepartamentosData;
  static String nomeDocumentoFireBaseEscalas = Constantes.fireBaseDadosCadastrados;

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Limite do Firestore: 500 operações por batch. Usamos 400 para manter folga.
  static const int _tamanhoLote = 400;

  /// Exclui todos os documentos de uma subcoleção direta do usuário.
  /// Retorna true também quando a coleção já está vazia.
  static Future<bool> chamarDeletarItemAItem(
      String nomeColecao,
      String uidUsuario,
      ) async {
    try {
      final colecao = _db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecao);

      await _excluirColecaoEmLotes(colecao);
      return true;
    } catch (e, stackTrace) {
      debugPrint('Erro ao excluir coleção "$nomeColecao": $e');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  /// Exclui primeiro os documentos internos de cada escala e depois o pai.
  static Future<bool> buscarDadosDentroEscala(String uidUsuario) async {
    try {
      final colecaoEscalas = _db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBaseEscalas);

      while (true) {
        final pagina = await colecaoEscalas
            .limit(_tamanhoLote)
            .get(const GetOptions(source: Source.server));

        if (pagina.docs.isEmpty) break;

        for (final escala in pagina.docs) {
          final dadosInternosExcluidos =
          await excluirDadosColecaoDocumentoDentroEscala(
            escala.id,
            uidUsuario,
          );

          if (!dadosInternosExcluidos) return false;

          await escala.reference.delete();
        }
      }

      return true;
    } catch (e, stackTrace) {
      debugPrint('Erro ao excluir escalas do usuário: $e');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  /// Mantém o método público original para não quebrar chamadas existentes.
  static Future<bool> excluirDadosColecaoDocumentoDentroEscala(
      String idDocumentoFirebase,
      String uidUsuario,
      ) async {
    try {
      final subcolecao = _db
          .collection(nomeColecaoUsuariosFireBase)
          .doc(uidUsuario)
          .collection(nomeColecaoFireBaseEscalas)
          .doc(idDocumentoFirebase)
          .collection(nomeDocumentoFireBaseEscalas);

      await _excluirColecaoEmLotes(subcolecao);
      return true;
    } catch (e, stackTrace) {
      debugPrint(
        'Erro ao excluir dados internos da escala "$idDocumentoFirebase": $e',
      );
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  /// Exclui o documento raiz /usuarios/{uid} depois de limpar as subcoleções.
  static Future<bool> excluirDocumentoUsuario(String uidUsuario) async {
    try {
      await _db.collection(nomeColecaoUsuariosFireBase).doc(uidUsuario).delete();
      return true;
    } catch (e, stackTrace) {
      debugPrint('Erro ao excluir documento principal do usuário: $e');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  static Future<void> _excluirColecaoEmLotes(
      CollectionReference<Map<String, dynamic>> colecao,
      ) async {
    while (true) {
      // Força leitura do servidor: não confirma exclusão baseada somente em cache.
      final pagina = await colecao
          .limit(_tamanhoLote)
          .get(const GetOptions(source: Source.server));

      if (pagina.docs.isEmpty) return;

      final batch = _db.batch();
      for (final documento in pagina.docs) {
        batch.delete(documento.reference);
      }

      // Só busca a próxima página depois da confirmação deste lote.
      await batch.commit();
    }
  }
}
