import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/branch_model.dart';

class BranchRepository {
  final FirebaseFirestore _firestore;
  final String collection = 'branches';

  BranchRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _firestore.collection(collection);

  Stream<List<BranchModel>> getBranches(String organizationId) {
    if (organizationId.isEmpty) return Stream.value([]);
    return _collection
        .where('organizationId', isEqualTo: organizationId)
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map(
          (snapshot) {
            final branches = snapshot.docs
                .map((doc) => BranchModel.fromFirestore(doc))
                .toList();
            branches.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
            return branches;
          },
        );
  }

  Future<List<BranchModel>> getBranchesFuture(String organizationId) async {
    if (organizationId.isEmpty) return [];
    final snapshot = await _collection
        .where('organizationId', isEqualTo: organizationId)
        .where('isActive', isEqualTo: true)
        .get();
    final branches = snapshot.docs.map((doc) => BranchModel.fromFirestore(doc)).toList();
    branches.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return branches;
  }

  Future<BranchModel?> getBranchById(String id) async {
    final doc = await _collection.doc(id).get();
    if (doc.exists) {
      return BranchModel.fromFirestore(doc);
    }
    return null;
  }

  Stream<BranchModel?> streamBranchById(String id) {
    if (id.isEmpty) return Stream.value(null);
    return _collection.doc(id).snapshots().map((doc) {
      if (doc.exists && doc.data() != null) {
        return BranchModel.fromFirestore(doc);
      }
      return null;
    });
  }

  Future<String> createBranch(BranchModel branch) async {
    final docRef = _collection.doc();
    final newBranch = branch.copyWith(
      id: docRef.id,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await docRef.set(newBranch.toFirestore());
    return docRef.id;
  }

  Future<List<String>> createBranches(List<BranchModel> branches) async {
    if (branches.isEmpty) return [];
    final batch = _firestore.batch();
    final ids = <String>[];
    final now = DateTime.now();

    for (final branch in branches) {
      final docRef = _collection.doc();
      final newBranch = branch.copyWith(
        id: docRef.id,
        createdAt: now,
        updatedAt: now,
      );
      batch.set(docRef, newBranch.toFirestore());
      ids.add(docRef.id);
    }

    await batch.commit();
    return ids;
  }

  Future<void> updateBranch(BranchModel branch) async {
    await _collection
        .doc(branch.id)
        .update(branch.copyWith(updatedAt: DateTime.now()).toFirestore());
  }

  Future<void> deleteBranch(String id) async {
    await _collection.doc(id).delete();
  }
}
