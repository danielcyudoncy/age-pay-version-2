import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/payment_model.dart';
import '../../../core/constants/enums.dart';

class PaymentRepository {
  final FirebaseFirestore _firestore;
  final String collection = 'payments';

  PaymentRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _firestore.collection(collection);

  Stream<List<PaymentModel>> getMemberPayments(String memberId) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    return _collection
        .where('memberId', isEqualTo: memberId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => PaymentModel.fromFirestore(doc))
              .toList(),
        )
        .handleError((_) => <PaymentModel>[]);
  }

  Stream<List<PaymentModel>> getPendingPayments({String? organizationId}) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    final Query query = (organizationId != null && organizationId.isNotEmpty)
        ? _collection.where('organizationId', isEqualTo: organizationId)
        : _collection.where('status', isEqualTo: PaymentStatus.pending.name);
    return query
        .snapshots()
        .map((snapshot) {
          final payments = snapshot.docs
              .map((doc) => PaymentModel.fromFirestore(doc))
              .where((p) => p.status == PaymentStatus.pending)
              .toList();
          payments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return payments;
        })
        .handleError((_) => <PaymentModel>[]);
  }

  Future<PaymentModel?> getPaymentById(String id) async {
    final doc = await _collection.doc(id).get();
    if (doc.exists) return PaymentModel.fromFirestore(doc);
    return null;
  }

  Future<String> createPayment(PaymentModel payment) async {
    final docRef = _collection.doc();
    final newPayment = payment.copyWith(id: docRef.id);
    await docRef.set(newPayment.toFirestore());
    return docRef.id;
  }

  Future<void> updatePaymentStatus(
    String id, {
    required PaymentStatus status,
    String? verifiedBy,
    DateTime? verifiedAt,
    String? receiptUrl,
  }) async {
    final updates = <String, dynamic>{'status': status.name};
    if (verifiedBy != null) updates['verifiedBy'] = verifiedBy;
    if (verifiedAt != null) {
      updates['verifiedAt'] = Timestamp.fromDate(verifiedAt);
    }
    if (receiptUrl != null) updates['receiptUrl'] = receiptUrl;
    await _collection.doc(id).update(updates);
  }

  Future<void> updatePaymentAllocations(
    String id,
    List<PaymentAllocationModel> allocations,
  ) async {
    await _collection.doc(id).update({
      'allocations': allocations.map((a) => a.toMap()).toList(),
    });
  }

  Stream<List<PaymentModel>> getAllPayments({String? organizationId}) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    final Query query = (organizationId != null && organizationId.isNotEmpty)
        ? _collection.where('organizationId', isEqualTo: organizationId)
        : _collection;
    return query
        .snapshots()
        .map((snapshot) {
          final payments = snapshot.docs
              .map((doc) => PaymentModel.fromFirestore(doc))
              .toList();
          payments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return payments;
        })
        .handleError((_) => <PaymentModel>[]);
  }
}
