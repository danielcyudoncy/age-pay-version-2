// data/services/payment_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/payments/models/payment_model.dart';

/// Result from payment initialization
class PaymentInitResult {
  final String authorizationUrl;
  final String accessCode;
  final String reference;

  PaymentInitResult({
    required this.authorizationUrl,
    required this.accessCode,
    required this.reference,
  });
}

/// Result from payment verification
class PaymentVerifyResult {
  final String paymentId;
  final String receiptId;
  final String receiptNumber;
  final double verifiedAmount;
  final String status;

  PaymentVerifyResult({
    required this.paymentId,
    required this.receiptId,
    required this.receiptNumber,
    required this.verifiedAmount,
    required this.status,
  });
}

abstract class PaymentService {
  /// Initialize an online payment via Cloud Function.
  /// Returns the authorization URL to open in a webview/browser.
  Future<PaymentInitResult> initializePayment({
    required PaymentProvider provider,
    required String email,
    required double amountNaira,
    required String reference,
    Map<String, dynamic>? metadata,
  });

  /// Verify an online payment via Cloud Function.
  /// Records payment, updates obligations, generates receipt.
  Future<PaymentVerifyResult> verifyPayment({
    required PaymentProvider provider,
    required String reference,
    required String memberId,
    required List<String> obligationIds,
    required double amountPaid,
  });

  /// Record a cash payment via Cloud Function.
  /// Creates an APPROVED payment, updates obligations, generates receipt.
  Future<CashPaymentResult> recordCashPayment({
    required String memberId,
    required List<String> obligationIds,
    required double amount,
    String? notes,
    required String recordedBy,
    String? meetingId,
  });

  /// Submit a bank transfer payment via Cloud Function.
  /// Creates a PENDING payment awaiting treasurer verification.
  Future<BankTransferResult> submitBankTransfer({
    required String memberId,
    String? memberName,
    required List<String> obligationIds,
    required double amount,
    required String transferReference,
    required String bankName,
    required String receiptUrl,
    String? notes,
    String? meetingId,
  });

  /// Verify (approve or reject) a pending payment via Cloud Function.
  Future<VerifyPaymentResult> verifyPendingPayment({
    required String paymentId,
    required String action,
    required String verifiedBy,
    String? notes,
  });
}

class CloudFunctionPaymentService implements PaymentService {
  final FirebaseFunctions _functions;
  final FirebaseFirestore _firestore;

  CloudFunctionPaymentService({
    FirebaseFunctions? functions,
    FirebaseFirestore? firestore,
  })  : _functions = functions ?? FirebaseFunctions.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  bool _shouldFallbackToFirestore(Object error) {
    if (error is FirebaseFunctionsException) {
      return error.code == 'not-found' ||
          error.code == 'unavailable' ||
          error.code == 'unimplemented';
    }
    return false;
  }

  Future<Map<String, String?>> _resolveMemberContext(
    String memberId, {
    String? fallbackName,
  }) async {
    String? organizationId;
    String? branchId;
    String? resolvedName =
        (fallbackName != null && fallbackName.isNotEmpty) ? fallbackName : null;
    try {
      final memDoc = await _firestore.collection('members').doc(memberId).get();
      if (memDoc.exists) {
        final d = memDoc.data() ?? {};
        organizationId = d['organizationId'] as String?;
        branchId = d['branchId'] as String?;
        resolvedName ??= d['fullName'] as String?;
      } else {
        final memByUid = await _firestore
            .collection('members')
            .where('userId', isEqualTo: memberId)
            .limit(1)
            .get();
        if (memByUid.docs.isNotEmpty) {
          final d = memByUid.docs.first.data();
          organizationId = d['organizationId'] as String?;
          branchId = d['branchId'] as String?;
          resolvedName ??= d['fullName'] as String?;
        }
      }
      if (organizationId == null || organizationId.isEmpty || resolvedName == null) {
        final userDoc = await _firestore.collection('users').doc(memberId).get();
        if (userDoc.exists) {
          final u = userDoc.data() ?? {};
          organizationId ??= u['organizationId'] as String?;
          branchId ??= u['branchId'] as String?;
          resolvedName ??= u['displayName'] as String?;
        }
      }
    } catch (_) {}
    return {
      'organizationId': organizationId,
      'branchId': branchId,
      'memberName': resolvedName,
    };
  }

  String _shortCode(String id) {
    final upper = id.toUpperCase();
    return upper.length >= 6 ? upper.substring(0, 6) : upper;
  }

  @override
  Future<PaymentInitResult> initializePayment({
    required PaymentProvider provider,
    required String email,
    required double amountNaira,
    required String reference,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final callableName = _getInitializeCallableName(provider);
      final callable = _functions.httpsCallable(callableName);
      final response = await callable.call({
        'email': email,
        'amountNaira': amountNaira,
        'reference': reference,
        'metadata': metadata,
      });

      final data = response.data as Map<String, dynamic>;
      return PaymentInitResult(
        authorizationUrl: data['authorizationUrl'] ?? '',
        accessCode: data['accessCode'] ?? '',
        reference: data['reference'] ?? reference,
      );
    } on FirebaseFunctionsException catch (e) {
      throw PaymentException(e.message ?? 'Payment initialization failed');
    } catch (e) {
      throw PaymentException(e.toString());
    }
  }

  @override
  Future<PaymentVerifyResult> verifyPayment({
    required PaymentProvider provider,
    required String reference,
    required String memberId,
    required List<String> obligationIds,
    required double amountPaid,
  }) async {
    try {
      final callableName = _getVerifyCallableName(provider);
      final callable = _functions.httpsCallable(callableName);
      final response = await callable.call({
        'reference': reference,
        'memberId': memberId,
        'obligationIds': obligationIds,
        'amountPaid': amountPaid,
      });

      final data = response.data as Map<String, dynamic>;
      return PaymentVerifyResult(
        paymentId: data['paymentId'] ?? '',
        receiptId: data['receiptId'] ?? '',
        receiptNumber: data['receiptNumber'] ?? '',
        verifiedAmount: (data['verifiedAmount'] as num?)?.toDouble() ?? 0.0,
        status: data['status'] ?? 'pending',
      );
    } on FirebaseFunctionsException catch (e) {
      throw PaymentException(e.message ?? 'Payment verification failed');
    } catch (e) {
      throw PaymentException(e.toString());
    }
  }

  String _getInitializeCallableName(PaymentProvider provider) {
    switch (provider) {
      case PaymentProvider.paystack:
        return 'initializePaystackPayment';
      case PaymentProvider.flutterwave:
        return 'initializeFlutterwavePayment';
    }
  }

  String _getVerifyCallableName(PaymentProvider provider) {
    switch (provider) {
      case PaymentProvider.paystack:
        return 'verifyPaystackTransaction';
      case PaymentProvider.flutterwave:
        return 'verifyFlutterwaveTransaction';
    }
  }

  @override
  Future<CashPaymentResult> recordCashPayment({
    required String memberId,
    required List<String> obligationIds,
    required double amount,
    String? notes,
    required String recordedBy,
    String? meetingId,
  }) async {
    final ctx = await _resolveMemberContext(memberId);
    final orgId = ctx['organizationId'] ?? '';
    final branchId = ctx['branchId'];
    final memberName = ctx['memberName'];

    try {
      final callable = _functions.httpsCallable('recordCashPayment');
      final response = await callable.call({
        'memberId': memberId,
        'obligationIds': obligationIds,
        'amount': amount,
        'notes': notes,
        'recordedBy': recordedBy,
        'organizationId': orgId,
        'branchId': ?branchId,
        'memberName': ?memberName,
        'meetingId': ?meetingId,
      });

      final data = response.data as Map<String, dynamic>;
      return CashPaymentResult(
        paymentId: data['paymentId'] ?? '',
        receiptId: data['receiptId'] ?? '',
        receiptNumber: data['receiptNumber'] ?? '',
      );
    } catch (fnError) {
      if (!_shouldFallbackToFirestore(fnError)) {
        if (fnError is FirebaseFunctionsException) {
          throw PaymentException(fnError.message ?? 'Failed to record cash payment');
        }
        throw PaymentException('Failed to record cash payment: $fnError');
      }

      // Direct Firestore transactional fallback when Cloud Function is unavailable
      try {
        final now = DateTime.now();
        final docRef = _firestore.collection('payments').doc();
        final receiptDocRef = _firestore.collection('receipts').doc();
        final paymentReference = 'PAY-${now.millisecondsSinceEpoch}';
        final receiptId = 'RCP-${_shortCode(docRef.id)}';
        final receiptNumber = 'REC-${now.millisecondsSinceEpoch}';

        await _firestore.runTransaction((tx) async {
          final obRefs = obligationIds
              .map((id) => _firestore.collection('obligations').doc(id))
              .toList();
          final obSnaps = <DocumentSnapshot>[];
          for (final obRef in obRefs) {
            obSnaps.add(await tx.get(obRef));
          }

          double remaining = amount;
          final allocations = <PaymentAllocationModel>[];
          for (final obSnap in obSnaps) {
            if (!obSnap.exists || remaining <= 0.001) continue;
            final obData = (obSnap.data() as Map<String, dynamic>?) ?? {};
            final currentPaid = (obData['paidAmount'] as num?)?.toDouble() ?? 0.0;
            final totalAmount = (obData['amount'] as num?)?.toDouble() ?? 0.0;
            final currentOutstanding = obData['outstandingBalance'] != null
                ? ((obData['outstandingBalance'] as num).toDouble())
                    .clamp(0.0, double.infinity)
                : (totalAmount - currentPaid).clamp(0.0, double.infinity);
            if (currentOutstanding <= 0.001) continue;

            final allocAmount =
                remaining < currentOutstanding ? remaining : currentOutstanding;
            remaining -= allocAmount;
            allocations.add(PaymentAllocationModel(
              obligationId: obSnap.id,
              amount: allocAmount,
            ));

            final newPaid = currentPaid + allocAmount;
            final newOutstanding =
                (totalAmount - newPaid).clamp(0.0, double.infinity);
            final newObStatus = newOutstanding <= 0.01
                ? 'paid'
                : (newPaid > 0 ? 'partial' : 'unpaid');
            final obUpdates = <String, dynamic>{
              'paidAmount': newPaid,
              'outstandingBalance': newOutstanding,
              'status': newObStatus,
              'updatedAt': Timestamp.fromDate(now),
            };
            if (newObStatus == 'paid') {
              obUpdates['settledAt'] = Timestamp.fromDate(now);
            }
            tx.update(obSnap.reference, obUpdates);
          }

          final payment = PaymentModel(
            id: docRef.id,
            organizationId: orgId,
            branchId: branchId,
            memberId: memberId,
            memberName: memberName,
            amount: amount,
            method: PaymentMethod.cash,
            status: PaymentStatus.approved,
            allocations: allocations,
            receiptUrl: null,
            notes: notes,
            verifiedBy: recordedBy,
            verifiedAt: now,
            createdAt: now,
            meetingId: meetingId,
          );

          final firestoreData = payment.toFirestore();
          firestoreData['paymentReference'] = paymentReference;
          firestoreData['receiptId'] = receiptId;
          firestoreData['receiptNumber'] = receiptNumber;

          tx.set(docRef, firestoreData);
          tx.set(receiptDocRef, {
            'organizationId': orgId,
            'branchId': ?branchId,
            'receiptNumber': receiptNumber,
            'paymentId': docRef.id,
            'paymentReference': paymentReference,
            'memberId': memberId,
            'memberName': memberName ?? 'Member',
            'amount': amount,
            'method': 'cash',
            'paymentDate': Timestamp.fromDate(now),
            'allocatedObligations': allocations.map((a) => a.toMap()).toList(),
            'createdAt': Timestamp.fromDate(now),
          });
        });

        return CashPaymentResult(
          paymentId: paymentReference,
          receiptId: receiptId,
          receiptNumber: receiptNumber,
        );
      } catch (e) {
        throw PaymentException('Failed to record cash payment: $e');
      }
    }
  }

  @override
  Future<BankTransferResult> submitBankTransfer({
    required String memberId,
    String? memberName,
    required List<String> obligationIds,
    required double amount,
    required String transferReference,
    required String bankName,
    required String receiptUrl,
    String? notes,
    String? meetingId,
  }) async {
    final ctx = await _resolveMemberContext(memberId, fallbackName: memberName);
    final orgId = ctx['organizationId'] ?? '';
    final branchId = ctx['branchId'];
    final resolvedMemberName = ctx['memberName'];

    try {
      final callable = _functions.httpsCallable('submitBankTransfer');
      final response = await callable.call({
        'memberId': memberId,
        'memberName': ?resolvedMemberName,
        'obligationIds': obligationIds,
        'amount': amount,
        'transferReference': transferReference,
        'bankName': bankName,
        'receiptUrl': receiptUrl,
        'notes': notes,
        'organizationId': orgId,
        'branchId': ?branchId,
        'meetingId': ?meetingId,
      });

      final data = response.data as Map<String, dynamic>;
      return BankTransferResult(paymentId: data['paymentId'] ?? '');
    } catch (fnError) {
      if (!_shouldFallbackToFirestore(fnError)) {
        if (fnError is FirebaseFunctionsException) {
          throw PaymentException(fnError.message ?? 'Failed to submit bank transfer');
        }
        throw PaymentException('Failed to submit bank transfer: $fnError');
      }

      // Fallback when Cloud Function is unavailable
      try {
        final now = DateTime.now();
        double remaining = amount;
        final allocations = <PaymentAllocationModel>[];
        for (final obId in obligationIds) {
          if (remaining <= 0.001) break;
          final obSnap =
              await _firestore.collection('obligations').doc(obId).get();
          if (!obSnap.exists) continue;
          final obData = obSnap.data() ?? {};
          final totalAmount = (obData['amount'] as num?)?.toDouble() ?? 0.0;
          final currentPaid = (obData['paidAmount'] as num?)?.toDouble() ?? 0.0;
          final currentOutstanding = obData['outstandingBalance'] != null
              ? ((obData['outstandingBalance'] as num).toDouble())
                  .clamp(0.0, double.infinity)
              : (totalAmount - currentPaid).clamp(0.0, double.infinity);
          if (currentOutstanding <= 0.001) continue;
          final allocAmount =
              remaining < currentOutstanding ? remaining : currentOutstanding;
          remaining -= allocAmount;
          allocations.add(PaymentAllocationModel(
            obligationId: obId,
            amount: allocAmount,
          ));
        }

        final docRef = _firestore.collection('payments').doc();
        final payment = PaymentModel(
          id: docRef.id,
          organizationId: orgId,
          branchId: branchId,
          memberId: memberId,
          memberName: resolvedMemberName,
          amount: amount,
          method: PaymentMethod.bankTransfer,
          status: PaymentStatus.pending,
          allocations: allocations,
          receiptUrl: receiptUrl,
          transferProofUrl: receiptUrl,
          notes: notes,
          createdAt: now,
          meetingId: meetingId,
        );

        final firestoreData = payment.toFirestore();
        firestoreData['transferReference'] = transferReference;
        firestoreData['bankName'] = bankName;

        await docRef.set(firestoreData);

        return BankTransferResult(paymentId: docRef.id);
      } catch (firestoreError) {
        throw PaymentException(
            'Failed to submit bank transfer: $firestoreError');
      }
    }
  }

  @override
  Future<VerifyPaymentResult> verifyPendingPayment({
    required String paymentId,
    required String action,
    required String verifiedBy,
    String? notes,
  }) async {
    try {
      final callable = _functions.httpsCallable('verifyPayment');
      final response = await callable.call({
        'paymentId': paymentId,
        'action': action,
        'verifiedBy': verifiedBy,
        'notes': notes,
      });

      final data = response.data as Map<String, dynamic>;
      return VerifyPaymentResult(
        success: data['success'] ?? false,
        paymentId: data['paymentId'] ?? paymentId,
        receiptId: data['receiptId'],
      );
    } catch (fnError) {
      if (!_shouldFallbackToFirestore(fnError)) {
        if (fnError is FirebaseFunctionsException) {
          throw PaymentException(fnError.message ?? 'Payment verification failed');
        }
        throw PaymentException('Payment verification failed: $fnError');
      }

      // Direct Firestore transactional fallback
      try {
        final isApproved = action == 'approve';
        final now = DateTime.now();
        final paymentRef = _firestore.collection('payments').doc(paymentId);
        final receiptId = isApproved ? 'RCP-${_shortCode(paymentId)}' : null;
        final receiptNumber =
            isApproved ? 'REC-${now.millisecondsSinceEpoch}' : null;

        await _firestore.runTransaction((tx) async {
          final paymentSnap = await tx.get(paymentRef);
          if (!paymentSnap.exists) {
            throw PaymentException('Payment not found');
          }
          final paymentData = paymentSnap.data() ?? {};
          if (paymentData['status'] != PaymentStatus.pending.name) {
            throw PaymentException(
                'Payment is already ${paymentData['status']}');
          }

          final newStatus =
              isApproved ? PaymentStatus.approved : PaymentStatus.rejected;

          final rawAllocations = (paymentData['allocations'] as List?) ?? [];
          final obSnaps = <DocumentSnapshot>[];
          final obAmounts = <double>[];
          if (isApproved) {
            for (final alloc in rawAllocations) {
              final obId = alloc['obligationId'] as String?;
              final allocAmount = (alloc['amount'] as num?)?.toDouble() ?? 0.0;
              if (obId != null && obId.isNotEmpty && allocAmount > 0) {
                obSnaps.add(
                    await tx.get(_firestore.collection('obligations').doc(obId)));
                obAmounts.add(allocAmount);
              }
            }
          }

          final updates = <String, dynamic>{
            'status': newStatus.name,
            'verifiedBy': verifiedBy,
            'verifiedAt': Timestamp.fromDate(now),
          };
          if (receiptId != null) updates['receiptId'] = receiptId;
          if (receiptNumber != null) updates['receiptNumber'] = receiptNumber;
          if (notes != null && notes.isNotEmpty) updates['notes'] = notes;

          tx.update(paymentRef, updates);

          if (isApproved) {
            for (var i = 0; i < obSnaps.length; i++) {
              final obSnap = obSnaps[i];
              if (!obSnap.exists) continue;
              final obData = (obSnap.data() as Map<String, dynamic>?) ?? {};
              final currentPaid =
                  (obData['paidAmount'] as num?)?.toDouble() ?? 0.0;
              final totalAmount = (obData['amount'] as num?)?.toDouble() ?? 0.0;
              final newPaid = currentPaid + obAmounts[i];
              final newOutstanding =
                  (totalAmount - newPaid).clamp(0.0, double.infinity);
              final newObStatus = newOutstanding <= 0.01
                  ? 'paid'
                  : (newPaid > 0 ? 'partial' : 'unpaid');
              final obUpdates = <String, dynamic>{
                'paidAmount': newPaid,
                'outstandingBalance': newOutstanding,
                'status': newObStatus,
                'updatedAt': Timestamp.fromDate(now),
              };
              if (newObStatus == 'paid') {
                obUpdates['settledAt'] = Timestamp.fromDate(now);
              }
              tx.update(obSnap.reference, obUpdates);
            }

            final receiptDocRef = _firestore.collection('receipts').doc();
            tx.set(receiptDocRef, {
              'organizationId': paymentData['organizationId'] ?? '',
              if (paymentData['branchId'] != null)
                'branchId': paymentData['branchId'],
              'receiptNumber': receiptNumber,
              'paymentId': paymentId,
              'paymentReference': paymentData['paymentReference'] ?? paymentId,
              'memberId': paymentData['memberId'] ?? '',
              'memberName': paymentData['memberName'] ?? 'Member',
              'amount': (paymentData['amount'] as num?)?.toDouble() ?? 0.0,
              'method': paymentData['method'] ?? PaymentMethod.bankTransfer.name,
              'paymentDate': Timestamp.fromDate(now),
              'allocatedObligations': rawAllocations,
              'createdAt': Timestamp.fromDate(now),
            });
          }
        });

        return VerifyPaymentResult(
          success: true,
          paymentId: paymentId,
          receiptId: receiptId,
        );
      } catch (e) {
        if (e is PaymentException) rethrow;
        throw PaymentException('Payment verification failed: $e');
      }
    }
  }
}

class PaymentException implements Exception {
  final String message;
  PaymentException(this.message);

  @override
  String toString() => message;
}

/// Result from recording a cash payment
class CashPaymentResult {
  final String paymentId;
  final String receiptId;
  final String receiptNumber;

  CashPaymentResult({
    required this.paymentId,
    required this.receiptId,
    required this.receiptNumber,
  });
}

/// Result from submitting a bank transfer
class BankTransferResult {
  final String paymentId;

  BankTransferResult({required this.paymentId});
}

/// Result from verifying a payment
class VerifyPaymentResult {
  final bool success;
  final String paymentId;
  final String? receiptId;

  VerifyPaymentResult({
    required this.success,
    required this.paymentId,
    this.receiptId,
  });
}
