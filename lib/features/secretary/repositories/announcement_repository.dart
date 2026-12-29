import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/announcement_model.dart';

class AnnouncementRepository {
  final FirebaseFirestore _firestore;
  final String collection = 'announcements';

  AnnouncementRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _firestore.collection(collection);

  Stream<List<AnnouncementModel>> getAnnouncements(String organizationId) {
    return _collection
        .where('organizationId', isEqualTo: organizationId)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => AnnouncementModel.fromFirestore(doc))
              .toList();
          list.sort((a, b) {
            final pinCompare = (b.isPinned ? 1 : 0).compareTo(
              a.isPinned ? 1 : 0,
            );
            if (pinCompare != 0) return pinCompare;
            return b.createdAt.compareTo(a.createdAt);
          });
          return list;
        });
  }

  Stream<List<AnnouncementModel>> getAnnouncementsForDate(
    String organizationId,
    DateTime date,
  ) {
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    return _collection
        .where('organizationId', isEqualTo: organizationId)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => AnnouncementModel.fromFirestore(doc))
              .where((a) {
                final d = a.announcementDate;
                return d != null && !d.isBefore(start) && d.isBefore(end);
              })
              .toList();
          list.sort((a, b) {
            final dateCompare = a.announcementDate!.compareTo(
              b.announcementDate!,
            );
            if (dateCompare != 0) return dateCompare;
            return b.createdAt.compareTo(a.createdAt);
          });
          return list;
        });
  }

  Future<String> createAnnouncement(AnnouncementModel announcement) async {
    final docRef = _collection.doc();
    await docRef.set(announcement.toFirestore());
    return docRef.id;
  }

  Future<void> updateAnnouncement(AnnouncementModel announcement) async {
    await _collection
        .doc(announcement.id)
        .update(announcement.copyWith(updatedAt: DateTime.now()).toFirestore());
  }

  Future<void> deleteAnnouncement(String id) async {
    await _collection.doc(id).delete();
  }
}
