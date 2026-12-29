import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../models/license_payment_model.dart';
import '../models/organization_model.dart';

class OrganizationRepository {
  final FirebaseFirestore _firestore;
  final String collection = 'organizations';

  OrganizationRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _firestore.collection(collection);

  Stream<List<OrganizationModel>> getOrganizations() {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    return _collection
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => OrganizationModel.fromFirestore(doc))
              .toList(),
        )
        .handleError((error) {
          if (FirebaseAuth.instance.currentUser == null) {
            return <OrganizationModel>[];
          }
          throw error;
        });
  }

  /// Public org list used by the register / org-picker screens, which run
  /// before the user is authenticated. The query is filtered to active,
  /// joinable orgs so it matches the Firestore read rule for anonymous users.
  /// Sorter is run in memory to avoid requiring a Cloud Firestore composite index.
  Stream<List<OrganizationModel>> getPublicOrganizations() {
    return _collection
        .where('isActive', isEqualTo: true)
        .where('openForJoin', isEqualTo: true)
        .snapshots()
        .map(
          (snapshot) {
            final list = snapshot.docs
                .map((doc) => OrganizationModel.fromFirestore(doc))
                .toList();
            list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
            return list;
          },
        )
        .handleError((error) {
          return <OrganizationModel>[];
        });
  }

  Future<OrganizationModel?> getOrganizationById(String id) async {
    final doc = await _collection.doc(id).get();
    if (doc.exists) {
      return OrganizationModel.fromFirestore(doc);
    }
    return null;
  }

  Stream<OrganizationModel?> streamOrganizationById(String id) {
    if (FirebaseAuth.instance.currentUser == null || id.isEmpty) {
      return const Stream.empty();
    }
    return _collection
        .doc(id)
        .snapshots()
        .map((doc) {
          if (doc.exists && doc.data() != null) {
            return OrganizationModel.fromFirestore(doc);
          }
          return null;
        })
        .handleError((_) => null);
  }

  Future<String> createOrganization(
    OrganizationModel organization, {
    String? initialBranchName,
  }) async {
    final docRef = _collection.doc();
    final trialExpiry = DateTime.now().add(const Duration(days: 60));
    final newOrg = organization.copyWith(
      id: docRef.id,
      subscriptionTier: organization.subscriptionExpiresAt == null
          ? 'trial'
          : organization.subscriptionTier,
      subscriptionStatus: 'active',
      isTrial: organization.subscriptionExpiresAt == null
          ? true
          : organization.isTrial,
      subscriptionExpiresAt: organization.subscriptionExpiresAt ?? trialExpiry,
    );
    await docRef.set(newOrg.toFirestore());

    final effectiveBranchName =
        (initialBranchName != null && initialBranchName.trim().isNotEmpty)
            ? initialBranchName.trim()
            : 'Headquarters / Main Branch';

    final branchDoc = _firestore.collection('branches').doc();
    await branchDoc.set({
      'organizationId': docRef.id,
      'name': effectiveBranchName,
      'state': '',
      'city': '',
      'isActive': true,
      'bankName': organization.bankName,
      'accountNumber': organization.accountNumber,
      'accountName': organization.accountName,
      'createdAt': Timestamp.fromDate(DateTime.now()),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });

    return docRef.id;
  }

  Future<void> updateOrganization(OrganizationModel organization) async {
    await _collection
        .doc(organization.id)
        .update(organization.copyWith(updatedAt: DateTime.now()).toFirestore());
  }

  Future<void> activateOrganization(String id) async {
    await _collection.doc(id).update({
      'isActive': true,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> deactivateOrganization(String id) async {
    await _collection.doc(id).update({
      'isActive': false,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> setOpenForJoin(String id, bool openForJoin) async {
    await _collection.doc(id).update({
      'openForJoin': openForJoin,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> deleteOrganization(String id) async {
    // 1. Delete associated branches
    final branchesSnap = await _firestore
        .collection('branches')
        .where('organizationId', isEqualTo: id)
        .get();
    for (final doc in branchesSnap.docs) {
      await doc.reference.delete();
    }
    // 2. Delete the organization document
    await _collection.doc(id).delete();
  }

  Future<void> updateBankDetails({
    required String organizationId,
    required String bankName,
    required String accountNumber,
    required String accountName,
    bool isBankVerified = false,
    String? bankAccountType,
    bool isOverridden = false,
    String? overrideReason,
    String? overriddenBy,
  }) async {
    await _collection.doc(organizationId).update({
      'bankName': bankName,
      'accountNumber': accountNumber,
      'accountName': accountName,
      'isBankVerified': isBankVerified,
      'bankAccountType': ?bankAccountType,
      'bankVerificationOverridden': isOverridden,
      'bankVerificationOverrideReason': ?overrideReason,
      'bankVerificationOverriddenBy': ?overriddenBy,
      if (isOverridden)
        'bankVerificationOverriddenAt': Timestamp.fromDate(DateTime.now()),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> verifyOrganization(
    String id, {
    String? verifiedBy,
  }) async {
    await _collection.doc(id).update({
      'isActive': true,
      'openForJoin': true,
      'verificationStatus': 'verified',
      'verifiedBy': ?verifiedBy,
      'verifiedAt': Timestamp.fromDate(DateTime.now()),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> rejectOrganization(
    String id, {
    String? reason,
  }) async {
    await _collection.doc(id).update({
      'isActive': false,
      'openForJoin': false,
      'verificationStatus': 'rejected',
      'rejectionReason': ?reason,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> submitLicenseRenewal({
    required String organizationId,
    required String proofUrl,
    required String reference,
    required String bankName,
    required double amount,
    required String submittedBy,
    String? organizationName,
    String? createdByUid,
  }) async {
    final now = DateTime.now();
    String resolvedOrgName = organizationName?.trim() ?? '';
    if (resolvedOrgName.isEmpty) {
      try {
        final orgDoc = await _collection.doc(organizationId).get();
        if (orgDoc.exists && orgDoc.data() != null) {
          resolvedOrgName =
              (orgDoc.data() as Map<String, dynamic>)['name'] as String? ??
                  'Organisation';
        }
      } catch (_) {}
    }
    if (resolvedOrgName.isEmpty) {
      resolvedOrgName = 'Organisation';
    }

    final uid =
        createdByUid ?? FirebaseAuth.instance.currentUser?.uid ?? submittedBy;
    final batch = _firestore.batch();

    // 1. Update organization document license proof & pending state
    batch.update(_collection.doc(organizationId), {
      'subscriptionStatus': 'pending_verification',
      'licenseProofUrl': proofUrl,
      'licensePaymentReference': reference,
      'licensePaymentBank': bankName,
      'licensePaymentAmount': amount,
      'licenseSubmittedAt': Timestamp.fromDate(now),
      'licenseSubmittedBy': submittedBy,
      'licenseRejectionReason': FieldValue.delete(),
      'updatedAt': Timestamp.fromDate(now),
    });

    // 2. Append an immutable audit record in license_payments collection
    final paymentDoc = _firestore.collection('license_payments').doc();
    batch.set(paymentDoc, {
      'id': paymentDoc.id,
      'organizationId': organizationId,
      'organizationName': resolvedOrgName,
      'amount': amount,
      'bankName': bankName,
      'reference': reference,
      'proofUrl': proofUrl,
      'status': 'pending',
      'submittedBy': submittedBy,
      'createdBy': uid,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });

    // 3. Notify SuperAdmin immediately in real time
    final formattedAmount =
        NumberFormat.currency(symbol: '₦', decimalDigits: 0).format(amount);
    final notifDoc = _firestore.collection('notifications').doc();
    batch.set(notifDoc, {
      'id': notifDoc.id,
      'organizationId': organizationId,
      'title': 'License Payment Submitted: $resolvedOrgName',
      'body':
          '$resolvedOrgName submitted a $formattedAmount annual license transfer proof ($bankName • Ref: $reference). Tap to review & activate.',
      'type': 'license_payment',
      'payload': organizationId,
      'targetRole': 'superAdmin',
      'read': false,
      'receivedAt': Timestamp.fromDate(now),
      'createdAt': Timestamp.fromDate(now),
    });

    await batch.commit();
  }

  Future<void> approveLicenseRenewal(
    String organizationId, {
    required String approvedBy,
    int days = 365,
    String tier = 'pro',
  }) async {
    final now = DateTime.now();
    final orgRef = _collection.doc(organizationId);
    final pendingSnaps = await _firestore
        .collection('license_payments')
        .where('organizationId', isEqualTo: organizationId)
        .where('status', isEqualTo: 'pending')
        .get();

    DateTime newExpiry = now.add(Duration(days: days));
    String orgName = 'Your organisation';
    var approvedAlready = false;

    await _firestore.runTransaction((tx) async {
      final doc = await tx.get(orgRef);
      if (!doc.exists || doc.data() == null) {
        throw Exception('Organisation not found.');
      }
      final data = doc.data() as Map<String, dynamic>;
      orgName = (data['name'] as String?)?.isNotEmpty == true
          ? data['name'] as String
          : orgName;
      final currentStatus = data['subscriptionStatus'] as String? ?? '';
      final isTrial = data['isTrial'] == true;
      final rawExpiry = data['subscriptionExpiresAt'];
      DateTime? parsedExpiry;
      if (rawExpiry is Timestamp) {
        parsedExpiry = rawExpiry.toDate();
      } else if (rawExpiry is String) {
        parsedExpiry = DateTime.tryParse(rawExpiry);
      }

      // Idempotency guard: if already active paid (not trial) and no pending proofs, don't double-extend
      if (currentStatus == 'active' &&
          !isTrial &&
          pendingSnaps.docs.isEmpty &&
          parsedExpiry != null &&
          parsedExpiry.isAfter(now.add(const Duration(days: 180)))) {
        approvedAlready = true;
        return;
      }

      final baseDate =
          (parsedExpiry != null && parsedExpiry.isAfter(now)) ? parsedExpiry : now;
      newExpiry = baseDate.add(Duration(days: days));

      tx.update(orgRef, {
        'subscriptionTier': tier,
        'subscriptionStatus': 'active',
        'isTrial': false,
        'subscriptionExpiresAt': Timestamp.fromDate(newExpiry),
        'licenseVerifiedBy': approvedBy,
        'licenseApprovedAt': Timestamp.fromDate(now),
        'licenseRejectionReason': FieldValue.delete(),
        'updatedAt': Timestamp.fromDate(now),
      });

      for (final pDoc in pendingSnaps.docs) {
        tx.update(pDoc.reference, {
          'status': 'approved',
          'verifiedBy': approvedBy,
          'verifiedAt': Timestamp.fromDate(now),
          'newExpiresAt': Timestamp.fromDate(newExpiry),
          'updatedAt': Timestamp.fromDate(now),
        });
      }
    });

    if (approvedAlready) return;

    // Notify organization executives that their license has been activated
    final expiryText = DateFormat('MMM dd, yyyy').format(newExpiry);
    final notifDoc = _firestore.collection('notifications').doc();
    await notifDoc.set({
      'id': notifDoc.id,
      'organizationId': organizationId,
      'title': 'Annual License Activated!',
      'body':
          '$orgName annual software license has been verified and unlocked for $days days (valid until $expiryText).',
      'type': 'license_approved',
      'payload': organizationId,
      'targetRole': 'executives',
      'read': false,
      'receivedAt': Timestamp.fromDate(now),
      'createdAt': Timestamp.fromDate(now),
    });
  }

  Future<void> rejectLicenseRenewal(
    String organizationId, {
    required String rejectedBy,
    String? reason,
  }) async {
    final now = DateTime.now();
    final effectiveReason = (reason != null && reason.trim().isNotEmpty)
        ? reason.trim()
        : 'Payment proof could not be verified';

    String orgName = 'Your organisation';
    try {
      final doc = await _collection.doc(organizationId).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data() as Map<String, dynamic>;
        orgName = (data['name'] as String?)?.isNotEmpty == true
            ? data['name'] as String
            : orgName;
      }
    } catch (_) {}

    final batch = _firestore.batch();

    batch.update(_collection.doc(organizationId), {
      'subscriptionStatus': 'expired',
      'licenseRejectionReason': effectiveReason,
      'licenseRejectedBy': rejectedBy,
      'licenseRejectedAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });

    // Mark pending license_payments audit records as rejected
    try {
      final pendingSnaps = await _firestore
          .collection('license_payments')
          .where('organizationId', isEqualTo: organizationId)
          .where('status', isEqualTo: 'pending')
          .get();
      for (final pDoc in pendingSnaps.docs) {
        batch.update(pDoc.reference, {
          'status': 'rejected',
          'verifiedBy': rejectedBy,
          'rejectionReason': effectiveReason,
          'verifiedAt': Timestamp.fromDate(now),
          'updatedAt': Timestamp.fromDate(now),
        });
      }
    } catch (_) {}

    // Notify organization executives with the rejection reason
    final notifDoc = _firestore.collection('notifications').doc();
    batch.set(notifDoc, {
      'id': notifDoc.id,
      'organizationId': organizationId,
      'title': 'License Payment Proof Rejected',
      'body':
          '$orgName renewal proof was rejected: $effectiveReason. Please upload a valid transfer slip.',
      'type': 'license_rejected',
      'payload': organizationId,
      'targetRole': 'executives',
      'read': false,
      'receivedAt': Timestamp.fromDate(now),
      'createdAt': Timestamp.fromDate(now),
    });

    await batch.commit();
  }

  /// Streams all license payment submissions across organizations (for SuperAdmin ledger).
  Stream<List<LicensePaymentModel>> streamAllLicensePayments() {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    return _firestore
        .collection('license_payments')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => LicensePaymentModel.fromFirestore(doc))
              .toList(),
        )
        .handleError((_) => <LicensePaymentModel>[]);
  }

  /// Streams license payment history for a single organization.
  Stream<List<LicensePaymentModel>> streamOrganizationLicensePayments(
    String organizationId,
  ) {
    if (FirebaseAuth.instance.currentUser == null || organizationId.isEmpty) {
      return const Stream.empty();
    }
    return _firestore
        .collection('license_payments')
        .where('organizationId', isEqualTo: organizationId)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((doc) => LicensePaymentModel.fromFirestore(doc))
              .toList();
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return list;
        })
        .handleError((_) => <LicensePaymentModel>[]);
  }
}
