// test/repositories_org_query_test.dart
// ignore_for_file: subtype_of_sealed_class
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/features/members/repositories/member_repository.dart';
import 'package:cls/features/receipts/repositories/receipt_repository.dart';
import 'package:cls/features/secretary/repositories/announcement_repository.dart';
import 'package:cls/features/secretary/repositories/calendar_event_repository.dart';
import 'package:cls/features/secretary/repositories/document_repository.dart';

class _MockStorage implements FirebaseStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocSnapshot
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  @override
  final String id;
  final Map<String, dynamic> _data;

  _FakeDocSnapshot(this.id, this._data);

  @override
  Map<String, dynamic> data() => _data;

  @override
  bool get exists => true;

  @override
  dynamic get(Object field) => _data[field];

  @override
  dynamic operator [](Object field) => _data[field];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeQuerySnapshot implements QuerySnapshot<Map<String, dynamic>> {
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;

  _FakeQuerySnapshot(this.docs);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingQuery implements Query<Map<String, dynamic>> {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs;
  final List<String> whereFields;
  final List<String> orderByFields;

  _RecordingQuery(
    this._docs, {
    List<String>? whereFields,
    List<String>? orderByFields,
  }) : whereFields = whereFields ?? [],
       orderByFields = orderByFields ?? [];

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    whereFields.add(field.toString());
    return this;
  }

  @override
  Query<Map<String, dynamic>> orderBy(Object field, {bool descending = false}) {
    orderByFields.add(field.toString());
    return this;
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    return Stream.value(_FakeQuerySnapshot(_docs));
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeQuerySnapshot(_docs);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingCollection extends _RecordingQuery
    implements CollectionReference<Map<String, dynamic>> {
  _RecordingCollection(super.docs);
}

class _RecordingFirestore implements FirebaseFirestore {
  final Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>> data;
  final Map<String, _RecordingCollection> collections = {};

  _RecordingFirestore(this.data);

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return collections.putIfAbsent(
      collectionPath,
      () => _RecordingCollection(data[collectionPath] ?? const []),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Org-scoped repository queries avoid composite indexes and sort in memory', () {
    test('MemberRepository.searchMembers filters active members and sorts by fullName', () async {
      final firestore = _RecordingFirestore({
        'members': [
          _FakeDocSnapshot('m2', {
            'organizationId': 'org-1',
            'userId': 'u2',
            'fullName': 'Zara Bello',
            'email': 'zara@test.com',
            'phoneNumber': '0802',
            'isActive': true,
          }),
          _FakeDocSnapshot('m3', {
            'organizationId': 'org-1',
            'userId': 'u3',
            'fullName': 'Adam Inactive',
            'email': 'adam@test.com',
            'phoneNumber': '0803',
            'isActive': false,
          }),
          _FakeDocSnapshot('m1', {
            'organizationId': 'org-1',
            'userId': 'u1',
            'fullName': 'Ada Obi',
            'email': 'ada@test.com',
            'phoneNumber': '0801',
            'isActive': true,
          }),
        ],
      });

      final repo = MemberRepository(firestore: firestore);
      final results = await repo.searchMembers('', organizationId: 'org-1');

      expect(firestore.collections['members']!.whereFields, ['organizationId']);
      expect(firestore.collections['members']!.orderByFields, isEmpty);
      expect(results.map((m) => m.id).toList(), ['m1', 'm2']);
    });

    test('CalendarEventRepository.getEvents sorts startDate ascending without orderBy', () async {
      final firestore = _RecordingFirestore({
        'calendar_events': [
          _FakeDocSnapshot('e2', {
            'organizationId': 'org-1',
            'title': 'Later Event',
            'startDate': Timestamp.fromDate(DateTime(2026, 6, 15)),
            'createdBy': 'sec-1',
            'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
            'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
          }),
          _FakeDocSnapshot('e1', {
            'organizationId': 'org-1',
            'title': 'Earlier Event',
            'startDate': Timestamp.fromDate(DateTime(2026, 5, 1)),
            'createdBy': 'sec-1',
            'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
            'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
          }),
        ],
      });

      final repo = CalendarEventRepository(firestore: firestore);
      final events = await repo.getEvents('org-1').first;

      expect(
        firestore.collections['calendar_events']!.whereFields,
        ['organizationId'],
      );
      expect(firestore.collections['calendar_events']!.orderByFields, isEmpty);
      expect(events.map((e) => e.id).toList(), ['e1', 'e2']);
    });

    test('DocumentRepository.getDocuments sorts uploadedAt descending without orderBy', () async {
      final firestore = _RecordingFirestore({
        'documents': [
          _FakeDocSnapshot('d1', {
            'organizationId': 'org-1',
            'title': 'Older Doc',
            'category': 'minutes',
            'fileUrl': 'https://example.com/1.pdf',
            'fileName': '1.pdf',
            'uploadedBy': 'sec-1',
            'uploadedByName': 'Sec',
            'uploadedAt': Timestamp.fromDate(DateTime(2026, 2, 1)),
            'updatedAt': Timestamp.fromDate(DateTime(2026, 2, 1)),
          }),
          _FakeDocSnapshot('d2', {
            'organizationId': 'org-1',
            'title': 'Newer Doc',
            'category': 'minutes',
            'fileUrl': 'https://example.com/2.pdf',
            'fileName': '2.pdf',
            'uploadedBy': 'sec-1',
            'uploadedByName': 'Sec',
            'uploadedAt': Timestamp.fromDate(DateTime(2026, 3, 1)),
            'updatedAt': Timestamp.fromDate(DateTime(2026, 3, 1)),
          }),
        ],
      });

      final repo = DocumentRepository(
        firestore: firestore,
        storage: _MockStorage(),
      );
      final docs = await repo.getDocuments('org-1').first;

      expect(firestore.collections['documents']!.whereFields, ['organizationId']);
      expect(firestore.collections['documents']!.orderByFields, isEmpty);
      expect(docs.map((d) => d.id).toList(), ['d2', 'd1']);
    });

    test('AnnouncementRepository sorts pinned first then createdAt desc without orderBy', () async {
      final firestore = _RecordingFirestore({
        'announcements': [
          _FakeDocSnapshot('a1', {
            'organizationId': 'org-1',
            'title': 'Unpinned Newer',
            'content': 'Body',
            'authorId': 'u1',
            'authorName': 'PRO',
            'isPinned': false,
            'announcementDate': Timestamp.fromDate(DateTime(2026, 4, 10, 12)),
            'createdAt': Timestamp.fromDate(DateTime(2026, 4, 2)),
            'updatedAt': Timestamp.fromDate(DateTime(2026, 4, 2)),
          }),
          _FakeDocSnapshot('a2', {
            'organizationId': 'org-1',
            'title': 'Pinned Older',
            'content': 'Body',
            'authorId': 'u1',
            'authorName': 'PRO',
            'isPinned': true,
            'announcementDate': Timestamp.fromDate(DateTime(2026, 4, 11, 9)),
            'createdAt': Timestamp.fromDate(DateTime(2026, 4, 1)),
            'updatedAt': Timestamp.fromDate(DateTime(2026, 4, 1)),
          }),
        ],
      });

      final repo = AnnouncementRepository(firestore: firestore);
      final list = await repo.getAnnouncements('org-1').first;
      final onDate = await repo
          .getAnnouncementsForDate('org-1', DateTime(2026, 4, 10))
          .first;

      expect(
        firestore.collections['announcements']!.whereFields,
        ['organizationId', 'organizationId'],
      );
      expect(firestore.collections['announcements']!.orderByFields, isEmpty);
      expect(list.map((a) => a.id).toList(), ['a2', 'a1']);
      expect(onDate.map((a) => a.id).toList(), ['a1']);
    });

    test('ReceiptRepository.getReceiptsByDateRange filters and sorts without orderBy', () async {
      final firestore = _RecordingFirestore({
        'receipts': [
          _FakeDocSnapshot('r-outside', {
            'organizationId': 'org-1',
            'receiptNumber': 'RCP-0',
            'paymentId': 'p0',
            'memberId': 'm1',
            'memberName': 'Ada',
            'amount': 1000.0,
            'paymentDate': Timestamp.fromDate(DateTime(2026, 1, 1)),
            'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
          }),
          _FakeDocSnapshot('r1', {
            'organizationId': 'org-1',
            'receiptNumber': 'RCP-1',
            'paymentId': 'p1',
            'memberId': 'm1',
            'memberName': 'Ada',
            'amount': 2000.0,
            'paymentDate': Timestamp.fromDate(DateTime(2026, 5, 2)),
            'createdAt': Timestamp.fromDate(DateTime(2026, 5, 2)),
          }),
          _FakeDocSnapshot('r2', {
            'organizationId': 'org-1',
            'receiptNumber': 'RCP-2',
            'paymentId': 'p2',
            'memberId': 'm1',
            'memberName': 'Ada',
            'amount': 3000.0,
            'paymentDate': Timestamp.fromDate(DateTime(2026, 5, 10)),
            'createdAt': Timestamp.fromDate(DateTime(2026, 5, 10)),
          }),
        ],
      });

      final repo = ReceiptRepository(firestore: firestore);
      final list = await repo
          .getReceiptsByDateRange(
            DateTime(2026, 5, 1),
            DateTime(2026, 5, 31),
            organizationId: 'org-1',
          )
          .first;

      expect(firestore.collections['receipts']!.whereFields, ['organizationId']);
      expect(firestore.collections['receipts']!.orderByFields, isEmpty);
      expect(list.map((r) => r.id).toList(), ['r2', 'r1']);
    });
  });
}
