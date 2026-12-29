import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../auth/models/user_model.dart';
import '../../../core/constants/enums.dart';

class AdminUserRepository {
  final FirebaseFirestore _firestore;
  final String collection = 'users';

  AdminUserRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _firestore.collection(collection);

  Stream<List<UserModel>> getUsersStream() {
    if (FirebaseAuth.instance.currentUser == null) {
      return const Stream.empty();
    }
    return _collection
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => UserModel.fromFirestore(doc))
              .toList(),
        )
        .handleError((error) {
          if (FirebaseAuth.instance.currentUser == null) {
            return <UserModel>[];
          }
          throw error;
        });
  }

  Future<List<UserModel>> getUsers() async {
    final snapshot = await _collection.get();
    return snapshot.docs.map((doc) => UserModel.fromFirestore(doc)).toList();
  }

  Future<UserModel?> getUserById(String uid) async {
    final doc = await _collection.doc(uid).get();
    if (doc.exists) {
      return UserModel.fromFirestore(doc);
    }
    return null;
  }

  Future<void> _syncMemberFields(String uid, Map<String, dynamic> fields) async {
    try {
      final membersSnap = await _firestore
          .collection('members')
          .where('userId', isEqualTo: uid)
          .get();
      if (membersSnap.docs.isEmpty) return;
      final batch = _firestore.batch();
      for (final doc in membersSnap.docs) {
        batch.update(doc.reference, {
          ...fields,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    } catch (_) {}
  }

  Future<void> updateUserRole(
    String uid, {
    required UserRole role,
    UserRole? nationalRole,
    bool clearNationalRole = false,
  }) async {
    final Map<String, dynamic> updates = {
      'role': role.name,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (clearNationalRole) {
      updates['nationalRole'] = FieldValue.delete();
    } else if (nationalRole != null) {
      updates['nationalRole'] = nationalRole.name;
    }
    await _collection.doc(uid).update(updates);
    await _syncMemberFields(uid, {
      'role': role.name,
      if (clearNationalRole) 'nationalRole': FieldValue.delete(),
      if (!clearNationalRole && nationalRole != null)
        'nationalRole': nationalRole.name,
    });
  }

  Future<void> updateUserStatus(
    String uid, {
    required bool isActive,
    AccountStatus? status,
  }) async {
    final Map<String, dynamic> updates = {
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (status != null) {
      updates['status'] = status.name;
    }
    await _collection.doc(uid).update(updates);
    await _syncMemberFields(uid, {
      'isActive': isActive,
      if (status != null)
        'status': status == AccountStatus.pendingApproval
            ? 'pending_approval'
            : status.name,
    });
  }

  Future<void> reassignUserBranch(
    String uid, {
    required String organizationId,
    required String branchId,
    required String branchName,
  }) async {
    await _collection.doc(uid).update({
      'organizationId': organizationId,
      'branchId': branchId,
      'branchName': branchName,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _syncMemberFields(uid, {
      'organizationId': organizationId,
      'branchId': branchId,
      'branchName': branchName,
    });
  }

  Future<void> toggleSuperAdmin(String uid, bool isSuperAdmin) async {
    final newRole = isSuperAdmin ? UserRole.superAdmin.name : UserRole.member.name;
    await _collection.doc(uid).update({
      'role': newRole,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _syncMemberFields(uid, {'role': newRole});
  }

  Future<void> updateUserProfile(
    String uid, {
    required String displayName,
    required String phoneNumber,
    String? ninOrBvn,
  }) async {
    final Map<String, dynamic> updates = {
      'displayName': displayName.trim(),
      'phoneNumber': phoneNumber.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (ninOrBvn != null && ninOrBvn.trim().isNotEmpty) {
      updates['ninOrBvn'] = ninOrBvn.trim();
    }
    await _collection.doc(uid).update(updates);
    await _syncMemberFields(uid, {
      'fullName': displayName.trim(),
      'phoneNumber': phoneNumber.trim(),
    });
  }
}
