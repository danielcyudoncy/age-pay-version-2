import 'package:cloud_firestore/cloud_firestore.dart';

/// Immutable audit record for an organization's annual software license payment submission.
class LicensePaymentModel {
  final String id;
  final String organizationId;
  final String organizationName;
  final double amount;
  final String bankName;
  final String reference;
  final String proofUrl;
  final String status; // 'pending' | 'approved' | 'rejected'
  final String submittedBy;
  final String createdBy;
  final String? verifiedBy;
  final String? rejectionReason;
  final DateTime? verifiedAt;
  final DateTime? newExpiresAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const LicensePaymentModel({
    required this.id,
    required this.organizationId,
    required this.organizationName,
    required this.amount,
    required this.bankName,
    required this.reference,
    required this.proofUrl,
    this.status = 'pending',
    required this.submittedBy,
    required this.createdBy,
    this.verifiedBy,
    this.rejectionReason,
    this.verifiedAt,
    this.newExpiresAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  factory LicensePaymentModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return LicensePaymentModel(
      id: doc.id,
      organizationId: data['organizationId'] as String? ?? '',
      organizationName: data['organizationName'] as String? ?? '',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      bankName: data['bankName'] as String? ?? '',
      reference: data['reference'] as String? ?? '',
      proofUrl: data['proofUrl'] as String? ?? '',
      status: data['status'] as String? ?? 'pending',
      submittedBy: data['submittedBy'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      verifiedBy: data['verifiedBy'] as String?,
      rejectionReason: data['rejectionReason'] as String?,
      verifiedAt: data['verifiedAt'] != null ? _parseDate(data['verifiedAt']) : null,
      newExpiresAt:
          data['newExpiresAt'] != null ? _parseDate(data['newExpiresAt']) : null,
      createdAt: _parseDate(data['createdAt']),
      updatedAt: _parseDate(data['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'organizationId': organizationId,
      'organizationName': organizationName,
      'amount': amount,
      'bankName': bankName,
      'reference': reference,
      'proofUrl': proofUrl,
      'status': status,
      'submittedBy': submittedBy,
      'createdBy': createdBy,
      if (verifiedBy != null) 'verifiedBy': verifiedBy,
      if (rejectionReason != null) 'rejectionReason': rejectionReason,
      if (verifiedAt != null) 'verifiedAt': Timestamp.fromDate(verifiedAt!),
      if (newExpiresAt != null) 'newExpiresAt': Timestamp.fromDate(newExpiresAt!),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
