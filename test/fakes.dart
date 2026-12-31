import 'dart:async';

import 'package:yunta/auth_gateway.dart';
import 'package:yunta/consent_store.dart';
import 'package:yunta/pedometer_service.dart';
import 'package:yunta/sync_service.dart';

const testUser = AppUser(id: 'user-1', email: 'ana@example.com', name: 'Ana');

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AppUser? user}) : _currentUser = user;

  AppUser? _currentUser;
  final _controller = StreamController<AppUser?>.broadcast();

  final List<Map<String, String>> signInCalls = [];
  final List<Map<String, String>> signUpCalls = [];
  int signOutCalls = 0;

  AuthFailure? signInFailure;
  AuthFailure? signUpFailure;
  SignUpOutcome signUpOutcome = SignUpOutcome.signedIn;

  @override
  AppUser? get currentUser => _currentUser;

  void setUser(AppUser? user) {
    _currentUser = user;
    _controller.add(user);
  }

  @override
  Stream<AppUser?> authStateChanges() => _controller.stream;

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    signUpCalls.add({'email': email, 'password': password, 'name': name});
    if (signUpFailure != null) throw signUpFailure!;
    if (signUpOutcome == SignUpOutcome.signedIn) {
      setUser(AppUser(id: 'new-user', email: email, name: name));
    }
    return signUpOutcome;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls.add({'email': email, 'password': password});
    if (signInFailure != null) throw signInFailure!;
    setUser(_currentUser ?? testUser);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    setUser(null);
  }

  Future<void> dispose() => _controller.close();
}

class FakeConsentStore implements ConsentStore {
  FakeConsentStore([Map<String, ConsentStatus>? initial])
    : statuses = {...?initial};

  final Map<String, ConsentStatus> statuses;

  @override
  Future<ConsentStatus> statusFor(String userId) async =>
      statuses[userId] ?? ConsentStatus.unknown;

  @override
  Future<void> setStatus(String userId, ConsentStatus status) async {
    statuses[userId] = status;
  }
}

class FakeStepsUploader implements StepsUploader {
  final List<UploadCall> calls = [];
  final List<Object> failures = [];
  bool failAlways = false;
  Completer<void>? gate;

  @override
  Future<void> upload({
    required String userId,
    required List<DailySteps> days,
  }) async {
    calls.add(UploadCall(userId: userId, days: [...days]));
    if (gate != null) await gate!.future;
    if (failAlways) throw StateError('offline');
    if (failures.isNotEmpty) throw failures.removeAt(0);
  }
}

class UploadCall {
  UploadCall({required this.userId, required this.days});

  final String userId;
  final List<DailySteps> days;
}

class FakePedometer implements PedometerService {
  FakePedometer(this.days);

  List<DailySteps> days;
  Object? error;
  int calls = 0;

  @override
  Future<List<DailySteps>> fetchLast7Days() async {
    calls++;
    if (error != null) throw error!;
    return days;
  }
}
