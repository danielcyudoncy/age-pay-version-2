import 'dart:async';
import 'dart:developer';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/constants/enums.dart';
import '../models/notification_model.dart';

class NotificationRepository {
  final FirebaseFirestore? _firestore;
  static const String collection = 'notifications';

  NotificationRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  FirebaseFirestore get _fs => _firestore ?? FirebaseFirestore.instance;

  CollectionReference get _collection => _fs.collection(collection);

  /// Send or save a notification to Firestore.
  Future<void> sendNotification(NotificationModel notification) async {
    try {
      final docRef = notification.id.isNotEmpty
          ? _collection.doc(notification.id)
          : _collection.doc();
      final data = notification.copyWith(id: docRef.id).toMap();
      await docRef.set(data);
    } catch (e) {
      log('Failed to send notification: $e');
      rethrow;
    }
  }

  /// Streams notifications scoped by organization and filtered by target recipient.
  /// For executives (President/VP/SuperAdmin), this automatically listens to BOTH
  /// the notifications collection and the users collection in real time, so any
  /// registration immediately triggers a visible notification without needing a manual refresh.
  Stream<List<NotificationModel>> streamNotifications({
    required String organizationId,
    String? userId,
    UserRole? role,
    String? branchId,
    bool isNationalExecutive = false,
  }) {
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        return const Stream.empty();
      }

      final isExecutive = role == UserRole.president ||
          role == UserRole.vicePresident ||
          role == UserRole.superAdmin;
      final isSuperAdmin = role == UserRole.superAdmin;

      if (organizationId.isEmpty && !isSuperAdmin) {
        return Stream.value([]);
      }

      final notifsQuery = isSuperAdmin
          ? _collection
          : _collection.where('organizationId', isEqualTo: organizationId);

      final notifsStream = notifsQuery.snapshots().map((snapshot) {
        final items = snapshot.docs
            .map((doc) => NotificationModel.fromMap(
                  doc.data() as Map<String, dynamic>,
                  doc.id,
                ))
            .where((n) => _isNotificationForUser(
                  n,
                  userId,
                  role,
                  branchId: branchId,
                  isNationalExecutive: isNationalExecutive,
                ))
            .toList();
      items.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
      return items;
    }).handleError((error) {
      log('Error streaming notifications: $error');
      return <NotificationModel>[];
    });

    if (!isExecutive) {
      return notifsStream;
    }

    // Combine notifications collection stream with users collection stream (and pending license orgs for SuperAdmin)
    final StreamController<List<NotificationModel>> controller =
        StreamController<List<NotificationModel>>.broadcast();

    List<NotificationModel> latestNotifs = [];
    List<NotificationModel> latestPending = [];
    List<NotificationModel> latestPendingLicenses = [];

    void emitMerged() {
      final Map<String, NotificationModel> map = {};
      for (final n in latestNotifs) {
        map[n.id] = n;
      }
      for (final n in latestPending) {
        final alreadyInMap = map.values.any((item) =>
            item.payload == n.payload && item.type == 'pending_approval');
        if (!alreadyInMap) {
          map[n.id] = n;
        }
      }
      for (final n in latestPendingLicenses) {
        final alreadyInMap = map.values.any((item) =>
            item.payload == n.payload &&
            item.type == 'license_payment' &&
            !item.read);
        if (!alreadyInMap) {
          map[n.id] = n;
        }
      }
      final list = map.values.toList()
        ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
      if (!controller.isClosed) {
        controller.add(list);
      }
    }

    StreamSubscription? notifSub;
    StreamSubscription? usersSub;
    StreamSubscription? orgsSub;

    controller.onListen = () {
      notifSub = notifsStream.listen(
        (items) {
          latestNotifs = items;
          emitMerged();
        },
        onError: (err) {
          log('Error on notifsStream: $err');
        },
      );

      final usersStream = (isSuperAdmin || organizationId.isEmpty)
          ? _fs.collection('users').snapshots()
          : _fs
              .collection('users')
              .where('organizationId', isEqualTo: organizationId)
              .snapshots();
      usersSub = usersStream.listen(
        (snap) {
          final pendingList = <NotificationModel>[];
          for (final doc in snap.docs) {
            final data = doc.data();
            final applicantOrg = data['organizationId'] as String? ?? '';
            if (!isSuperAdmin &&
                organizationId.isNotEmpty &&
                applicantOrg.isNotEmpty &&
                applicantOrg != organizationId) {
              continue;
            }
            final statusStr = (data['status'] as String? ?? '').toLowerCase();
            final isActive = data['isActive'] ?? true;
            final isPending = statusStr == 'pendingapproval' ||
                statusStr == 'pending_approval' ||
                isActive == false;

            if (!isPending || statusStr == 'rejected') continue;

            final applicantUid = doc.id;
            if (applicantUid == userId) continue;

            final applicantBranchId = data['branchId'] as String?;
            if (!isNationalExecutive && branchId != null && branchId.isNotEmpty) {
              if (applicantBranchId != null &&
                  applicantBranchId.isNotEmpty &&
                  applicantBranchId != branchId) {
                continue;
              }
            }

            final displayName =
                data['displayName'] as String? ?? 'New member';
            final branchName = data['branchName'] as String?;
            final createdAtRaw = data['createdAt'];
            final DateTime receivedAt;
            if (createdAtRaw is Timestamp) {
              receivedAt = createdAtRaw.toDate();
            } else if (createdAtRaw is String) {
              receivedAt = DateTime.tryParse(createdAtRaw) ?? DateTime.now();
            } else {
              receivedAt = DateTime.now();
            }

            pendingList.add(
              NotificationModel(
                id: 'pending_$applicantUid',
                title: 'New Member Registration',
                body:
                    '$displayName has registered for ${branchName ?? "your organisation"} and is awaiting approval and role assignment.',
                type: 'pending_approval',
                payload: applicantUid,
                targetRole: 'president',
                organizationId: organizationId,
                receivedAt: receivedAt,
                read: false,
              ),
            );
          }

          latestPending = pendingList;
          emitMerged();
        },
        onError: (err) {
          log('Error on usersStream: $err');
        },
      );

      if (role == UserRole.superAdmin) {
        orgsSub = _fs
            .collection('organizations')
            .where('subscriptionStatus', isEqualTo: 'pending_verification')
            .snapshots()
            .listen(
          (snap) {
            final licenseNotifs = <NotificationModel>[];
            for (final doc in snap.docs) {
              final data = doc.data();
              final orgName = data['name'] as String? ?? 'Organisation';
              final refCode =
                  data['licensePaymentReference'] as String? ?? 'Pending slip';
              final bank = data['licensePaymentBank'] as String? ?? '';
              final amount = (data['licensePaymentAmount'] as num?)?.toDouble();
              final rawDate = data['licenseSubmittedAt'] ?? data['updatedAt'];
              final DateTime submittedAt;
              if (rawDate is Timestamp) {
                submittedAt = rawDate.toDate();
              } else if (rawDate is String) {
                submittedAt = DateTime.tryParse(rawDate) ?? DateTime.now();
              } else {
                submittedAt = DateTime.now();
              }
              final amountLabel =
                  amount != null ? '₦${amount.toStringAsFixed(0)} ' : '';
              final bankLabel = bank.isNotEmpty ? '$bank • ' : '';
              licenseNotifs.add(
                NotificationModel(
                  id: 'pending_license_${doc.id}',
                  title: 'License Payment Submitted: $orgName',
                  body:
                      '$orgName submitted ${amountLabel}annual license payment proof (${bankLabel}Ref: $refCode). Tap to review & activate.',
                  type: 'license_payment',
                  payload: doc.id,
                  targetRole: 'superAdmin',
                  organizationId: doc.id,
                  receivedAt: submittedAt,
                  read: false,
                ),
              );
            }
            latestPendingLicenses = licenseNotifs;
            emitMerged();
          },
          onError: (err) {
            log('Error on pending licenses stream: $err');
          },
        );
      }
    };

    controller.onCancel = () {
      notifSub?.cancel();
      usersSub?.cancel();
      orgsSub?.cancel();
    };

      return controller.stream;
    } catch (_) {
      return Stream.value([]);
    }
  }

  bool isNotificationForUser(
    NotificationModel n,
    String? userId,
    UserRole? role, {
    String? branchId,
    bool isNationalExecutive = false,
  }) =>
      _isNotificationForUser(
        n,
        userId,
        role,
        branchId: branchId,
        isNationalExecutive: isNationalExecutive,
      );

  bool _isNotificationForUser(
    NotificationModel n,
    String? userId,
    UserRole? role, {
    String? branchId,
    bool isNationalExecutive = false,
  }) {
    if (n.targetUserId != null && n.targetUserId!.isNotEmpty) {
      if (n.targetUserId != userId) return false;
    }

    if (n.targetBranchId != null && n.targetBranchId!.isNotEmpty) {
      if (!isNationalExecutive && n.targetBranchId != branchId) {
        return false;
      }
    }

    final lowerTitle = n.title.trim().toLowerCase();
    final lowerBody = n.body.trim().toLowerCase();
    final isExecutiveNotification = lowerTitle.contains('executive meeting') ||
        lowerTitle.startsWith('executive') ||
        lowerTitle.contains('🏛️ executive') ||
        lowerBody.contains('executive meeting session') ||
        lowerBody.contains('all executive officers');

    if (isExecutiveNotification && !isNationalExecutive && (role == null || !role.isExecutive)) {
      return false;
    }

    if (n.targetRole != null && n.targetRole!.isNotEmpty) {
      final target = n.targetRole!.toLowerCase();
      if ((target == 'executives' || target == 'executive') &&
          !isNationalExecutive &&
          (role == null || !role.isExecutive)) {
        return false;
      }
      if (role != null) {
        if (target == 'superadmin' && role != UserRole.superAdmin) {
          return false;
        }
        if (target == 'president' &&
            role != UserRole.president &&
            role != UserRole.vicePresident &&
            role != UserRole.superAdmin) {
          return false;
        }
        if (target == 'secretary' &&
            role != UserRole.secretary &&
            role != UserRole.viceSecretary &&
            role != UserRole.superAdmin) {
          return false;
        }
        if (target == 'treasurer' &&
            role != UserRole.treasurer &&
            role != UserRole.viceTreasurer &&
            role != UserRole.financialSecretary &&
            role != UserRole.superAdmin) {
          return false;
        }
      }
    }
    return true;
  }

  /// Mark a notification as read.
  Future<void> markAsRead(String notificationId) async {
    try {
      await _collection.doc(notificationId).update({'read': true});
    } catch (e) {
      log('Failed to mark notification read: $e');
    }
  }

  /// Mark all notifications for an organization/user as read.
  Future<void> markAllAsRead({
    required String organizationId,
    String? userId,
    UserRole? role,
  }) async {
    try {
      final snap = await _collection
          .where('organizationId', isEqualTo: organizationId)
          .where('read', isEqualTo: false)
          .get();

      final batch = _fs.batch();
      for (final doc in snap.docs) {
        batch.update(doc.reference, {'read': true});
      }
      await batch.commit();
    } catch (e) {
      log('Failed to mark all read: $e');
    }
  }

  /// Delete a notification.
  Future<void> deleteNotification(String notificationId) async {
    try {
      await _collection.doc(notificationId).delete();
    } catch (e) {
      log('Failed to delete notification: $e');
    }
  }

  /// Delete multiple notifications in batch.
  Future<void> deleteMultipleNotifications(List<String> notificationIds) async {
    if (notificationIds.isEmpty) return;
    try {
      final chunks = <List<String>>[];
      for (var i = 0; i < notificationIds.length; i += 450) {
        chunks.add(
          notificationIds.sublist(
            i,
            i + 450 > notificationIds.length ? notificationIds.length : i + 450,
          ),
        );
      }
      for (final chunk in chunks) {
        final batch = _fs.batch();
        for (final id in chunk) {
          batch.delete(_collection.doc(id));
        }
        await batch.commit();
      }
    } catch (e) {
      log('Failed to delete multiple notifications: $e');
    }
  }
}
