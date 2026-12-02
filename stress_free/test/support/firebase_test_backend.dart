import 'package:cloud_firestore/cloud_firestore.dart' as cloud;
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/presenters/sleep_session_presenter.dart';

/// Connects legacy production singletons to an in-memory Firestore backend.
/// Unsupported platform operations throw rather than silently succeeding.
class FirebaseTestBackend extends FirebaseFirestorePlatform {
  FakeFirebaseFirestore data = FakeFirebaseFirestore();
  bool failWrites = false;
  final auth = _TestAuth();
  final List<MethodCall> notificationCalls = [];

  Future<void> initialize() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseFirestorePlatform.instance = this;
    FirebaseAuthPlatform.instance = auth;
  }

  void reset() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    data = FakeFirebaseFirestore();
    failWrites = false;
    notificationCalls.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        notificationCalls.add(call);
        return true;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      (_) async => {'identifier': 'Etc/UTC', 'name': 'UTC'},
    );
    for (final channel in [
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
      'xyz.luan/audioplayers',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
        if (call.method == 'create') {
          final id = (call.arguments as Map)['playerId'];
          messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'),
            (_) async => null,
          );
        }
        return null;
      });
    }
  }

  @override
  FirebaseFirestorePlatform delegateFor({
    required FirebaseApp app,
    required String databaseId,
  }) => this;

  @override
  CollectionReferencePlatform collection(String collectionPath) =>
      _Collection(this, collectionPath);

  @override
  DocumentReferencePlatform doc(String documentPath) =>
      _Document(this, documentPath);
}

class _Collection extends CollectionReferencePlatform {
  _Collection(this.backend, String path) : super(backend, path);
  final FirebaseTestBackend backend;

  @override
  DocumentReferencePlatform doc([String? path]) =>
      backend.doc(backend.data.collection(this.path).doc(path).path);

  @override
  Future<QuerySnapshotPlatform> get([
    GetOptions options = const GetOptions(),
  ]) async {
    final result = await backend.data.collection(path).get();
    return QuerySnapshotPlatform(
      result.docs.map((doc) => _snapshot(backend, doc)).toList(),
      [],
      SnapshotMetadataPlatform(false, false),
    );
  }
}

DocumentSnapshotPlatform _snapshot(
  FirebaseTestBackend backend,
  cloud.DocumentSnapshot<Map<String, dynamic>> doc,
) => DocumentSnapshotPlatform(
  backend,
  doc.reference.path,
  doc.data(),
  PigeonSnapshotMetadata(hasPendingWrites: false, isFromCache: false),
);

class _Document extends DocumentReferencePlatform {
  _Document(this.backend, String path) : super(backend, path);
  final FirebaseTestBackend backend;

  @override
  Future<DocumentSnapshotPlatform> get([
    GetOptions options = const GetOptions(),
  ]) async {
    final result = await backend.data.doc(path).get();
    return _snapshot(backend, result);
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    if (backend.failWrites) throw StateError('Test backend write failed');
    await backend.data.doc(path).set(data, options);
  }

  @override
  Future<void> delete() => backend.data.doc(path).delete();
}

class _TestAuth extends FirebaseAuthPlatform {
  late final UserPlatform user = _TestUser(this);

  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  @override
  FirebaseAuthPlatform setInitialValues({
    PigeonUserDetails? currentUser,
    String? languageCode,
  }) => this;

  @override
  UserPlatform get currentUser => user;

  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(user);
}

class _TestUser extends UserPlatform {
  _TestUser(FirebaseAuthPlatform auth)
    : super(
        auth,
        _TestMultiFactor(auth),
        PigeonUserDetails(
          userInfo: PigeonUserInfo(
            uid: 'team-test-user',
            isAnonymous: false,
            isEmailVerified: true,
          ),
          providerData: [],
        ),
      );
}

class _TestMultiFactor extends MultiFactorPlatform {
  _TestMultiFactor(super.auth);
}

/// Alarm settings tests do not exercise sleep-session loading or statistics.
class EmptySleepSessionPresenter extends SleepSessionPresenter {
  @override
  Future<void> loadSessions() async {}
}
