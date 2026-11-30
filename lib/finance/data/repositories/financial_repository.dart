import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../auth/domain/models/user_model.dart';
import '../../../proposals/domain/models/proposal_model.dart';
import '../../domain/models/financial_entry_model.dart';

class FinancialRepository {
  final CollectionReference<Map<String, dynamic>> _entriesRef =
      FirebaseFirestore.instance.collection('financial_entries');

  Stream<List<FinancialEntryModel>> getEntriesStream({
    required String companyId,
  }) {
    return _entriesRef
        .where('companyId', isEqualTo: companyId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => FinancialEntryModel.fromMap(d.id, d.data()))
          .toList();
      list.sort((a, b) => a.dueDate.compareTo(b.dueDate));
      return list;
    });
  }

  Future<String> addEntry(FinancialEntryModel entry) async {
    final doc = _entriesRef.doc();
    final withId = entry.copyWith(id: doc.id);
    await doc.set(withId.toMap());
    return doc.id;
  }

  Future<void> updateEntry(FinancialEntryModel entry) async {
    await _entriesRef.doc(entry.id).set(entry.toMap(), SetOptions(merge: true));
  }

  Future<void> markAsPaid(String entryId) async {
    await _entriesRef.doc(entryId).update({
      'status': FinancialEntryStatus.paid.name,
      'paidAt': Timestamp.fromDate(DateTime.now()),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> markAsPending(String entryId) async {
    await _entriesRef.doc(entryId).update({
      'status': FinancialEntryStatus.pending.name,
      'paidAt': null,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> deleteEntry(String entryId) async {
    await _entriesRef.doc(entryId).delete();
  }

  /// Sincroniza a baixa/estorno de uma Proposta Fechada no Financeiro.
  Future<void> setProposalPaymentStatus({
    required ProposalModel proposal,
    required UserModel? currentUser,
    required bool isPaid,
  }) async {
    final docId = 'prop_${proposal.id}';
    final now = DateTime.now();
    final companyId = proposal.companyId ??
        currentUser?.effectiveCompanyId ??
        'default_company';

    await _entriesRef.doc(docId).set({
      'companyId': companyId,
      'title': proposal.title.isNotEmpty
          ? proposal.title
          : 'Proposta ${proposal.proposalNumber}',
      'description': 'Recebimento referente à proposta fechada ${proposal.proposalNumber}',
      'counterpartyName': proposal.clientName,
      'category': 'Proposta Fechada',
      'type': FinancialEntryType.receivable.name,
      'origin': FinancialEntryOrigin.proposal.name,
      'status': isPaid
          ? FinancialEntryStatus.paid.name
          : FinancialEntryStatus.pending.name,
      'amount': proposal.totalAmount,
      'dueDate': Timestamp.fromDate(proposal.updatedAt),
      'paidAt': isPaid ? Timestamp.fromDate(now) : null,
      'referenceId': proposal.id,
      'referenceLabel': proposal.proposalNumber,
      'createdByUserId': currentUser?.uid ?? proposal.createdByUserId,
      'createdByUserName': currentUser?.name ?? proposal.createdByUserName,
      'createdAt': Timestamp.fromDate(proposal.createdAt),
      'updatedAt': Timestamp.fromDate(now),
    }, SetOptions(merge: true));
  }
}
