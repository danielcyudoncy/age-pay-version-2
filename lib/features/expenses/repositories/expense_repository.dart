import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/constants/enums.dart';
import '../models/expense_model.dart';

class ExpenseRepository {
  final FirebaseFirestore _firestore;
  final String collection = 'expenses';

  ExpenseRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _firestore.collection(collection);

  Stream<List<ExpenseModel>> getExpenses({String? organizationId}) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    final Query query = (organizationId != null && organizationId.isNotEmpty)
        ? _collection.where('organizationId', isEqualTo: organizationId)
        : _collection;
    return query
        .snapshots()
        .map((snapshot) {
          final expenses = snapshot.docs
              .map((doc) => ExpenseModel.fromFirestore(doc))
              .toList();
          expenses.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return expenses;
        })
        .handleError((_) => <ExpenseModel>[]);
  }

  Stream<List<ExpenseModel>> getPendingExpenses({String? organizationId}) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    Query query = _collection
        .where('status', isEqualTo: ExpenseStatus.pendingApproval.name);
    if (organizationId != null && organizationId.isNotEmpty) {
      query = query.where('organizationId', isEqualTo: organizationId);
    }
    return query
        .snapshots()
        .map(
          (snapshot) {
            final list = snapshot.docs
                .map((doc) => ExpenseModel.fromFirestore(doc))
                .toList();
            list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return list;
          },
        )
        .handleError((_) => <ExpenseModel>[]);
  }

  Stream<List<ExpenseModel>> getApprovedExpenses({String? organizationId}) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    Query query =
        _collection.where('status', isEqualTo: ExpenseStatus.approved.name);
    if (organizationId != null && organizationId.isNotEmpty) {
      query = query.where('organizationId', isEqualTo: organizationId);
    }
    return query
        .snapshots()
        .map(
          (snapshot) {
            final list = snapshot.docs
                .map((doc) => ExpenseModel.fromFirestore(doc))
                .toList();
            list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return list;
          },
        )
        .handleError((_) => <ExpenseModel>[]);
  }

  Stream<List<ExpenseModel>> getExpensesByDateRange(
    DateTime start,
    DateTime end, {
    String? organizationId,
  }) {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    final Query query = (organizationId != null && organizationId.isNotEmpty)
        ? _collection.where('organizationId', isEqualTo: organizationId)
        : _collection
              .where('expenseDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
              .where('expenseDate', isLessThanOrEqualTo: Timestamp.fromDate(end));
    return query
        .snapshots()
        .map((snapshot) {
          final expenses = snapshot.docs
              .map((doc) => ExpenseModel.fromFirestore(doc))
              .where(
                (e) =>
                    !e.expenseDate.isBefore(start) &&
                    !e.expenseDate.isAfter(end),
              )
              .toList();
          expenses.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
          return expenses;
        })
        .handleError((_) => <ExpenseModel>[]);
  }

  Future<ExpenseModel?> getExpenseById(String id) async {
    final doc = await _collection.doc(id).get();
    if (doc.exists) return ExpenseModel.fromFirestore(doc);
    return null;
  }

  Future<String> createExpense(ExpenseModel expense) async {
    final docRef = _collection.doc();
    final newExpense = expense.copyWith(
      id: docRef.id,
      status: ExpenseStatus.pendingApproval,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await docRef.set(newExpense.toFirestore());

    // Notify President, Financial Secretary, and Secretary of pending approval
    try {
      final notifDoc = _firestore.collection('notifications').doc();
      await notifDoc.set({
        'id': notifDoc.id,
        'organizationId': expense.organizationId,
        'title': 'New Expense Awaiting Approval',
        'body': '₦${expense.amount.toStringAsFixed(0)} for "${expense.title}" requires your executive sign-off.',
        'type': 'expense_approval_required',
        'payload': docRef.id,
        'targetRole': 'executive',
        'read': false,
        'receivedAt': Timestamp.fromDate(DateTime.now()),
        'createdAt': Timestamp.fromDate(DateTime.now()),
      });
    } catch (_) {}

    return docRef.id;
  }

  Future<void> updateExpense(ExpenseModel expense) async {
    final existing = await getExpenseById(expense.id);
    if (existing != null && existing.status == ExpenseStatus.approved) {
      throw Exception('Approved expenses cannot be edited.');
    }
    await _collection
        .doc(expense.id)
        .update(expense.copyWith(updatedAt: DateTime.now()).toFirestore());
  }

  /// Records an approval from an executive (President, Financial Secretary, or Secretary)
  /// atomically inside a transaction. When all 3 required roles have approved, transitions to `approved`.
  Future<void> approveExpense({
    required String expenseId,
    required UserRole role,
    required String userId,
    required String userName,
  }) async {
    final key = ExpenseModel.roleToApprovalKey(role);
    if (key == null) {
      throw ArgumentError(
        'Only President, Financial Secretary, or Secretary can approve expenses.',
      );
    }

    final docRef = _collection.doc(expenseId);
    late ExpenseModel current;
    var isNowFullyApproved = false;
    final now = DateTime.now();

    await _firestore.runTransaction((tx) async {
      final doc = await tx.get(docRef);
      if (!doc.exists) {
        throw Exception('Expense record not found.');
      }

      current = ExpenseModel.fromFirestore(doc);
      if (current.status == ExpenseStatus.rejected) {
        throw Exception('Cannot approve a rejected expense.');
      }
      if (current.status == ExpenseStatus.approved) {
        return;
      }

      final updatedApprovals = Map<String, dynamic>.from(current.approvals);
      updatedApprovals[key] = {
        'approved': true,
        'by': userId,
        'byName': userName,
        'role': role.name,
        'at': Timestamp.fromDate(now),
      };

      final tempExpense = current.copyWith(approvals: updatedApprovals);
      isNowFullyApproved = tempExpense.isFullyApproved;

      tx.update(docRef, {
        'approvals': updatedApprovals,
        if (isNowFullyApproved) 'status': ExpenseStatus.approved.name,
        'updatedAt': Timestamp.fromDate(now),
      });
    });

    if (isNowFullyApproved) {
      try {
        final notifDoc = _firestore.collection('notifications').doc();
        await notifDoc.set({
          'id': notifDoc.id,
          'organizationId': current.organizationId,
          'title': 'Expense Fully Approved!',
          'body': 'Expense "${current.title}" (₦${current.amount.toStringAsFixed(0)}) is signed off by all 3 executives and deducted from funds.',
          'type': 'expense_approved',
          'payload': expenseId,
          'targetUserId': current.createdBy,
          'read': false,
          'receivedAt': Timestamp.fromDate(now),
          'createdAt': Timestamp.fromDate(now),
        });
      } catch (_) {}
    }
  }

  /// Rejects an expense with an executive reason.
  Future<void> rejectExpense({
    required String expenseId,
    required UserRole role,
    required String userId,
    required String userName,
    required String reason,
  }) async {
    final existing = await getExpenseById(expenseId);
    if (existing != null && existing.status == ExpenseStatus.approved) {
      throw Exception('Cannot reject an already approved expense.');
    }
    final now = DateTime.now();
    await _collection.doc(expenseId).update({
      'status': ExpenseStatus.rejected.name,
      'rejectionReason': reason,
      'rejectedBy': userName,
      'rejectedAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });
  }

  Future<void> deleteExpense(String id) async {
    final existing = await getExpenseById(id);
    if (existing != null && existing.status == ExpenseStatus.approved) {
      throw Exception('Approved financial records are immutable and cannot be deleted.');
    }
    await _collection.doc(id).delete();
  }
}
