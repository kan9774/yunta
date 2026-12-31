import 'dart:async';

import 'package:yunta/auth_gateway.dart';
import 'package:yunta/consent_store.dart';
import 'package:yunta/group_gateway.dart';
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
  final List<Object> failures = [];

  Object? signInFailure;
  Object? signUpFailure;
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
    if (failures.isNotEmpty) throw failures.removeAt(0);
    if (signUpOutcome == SignUpOutcome.signedIn) {
      setUser(AppUser(id: 'new-user', email: email, name: name));
    }
    return signUpOutcome;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls.add({'email': email, 'password': password});
    if (signInFailure != null) throw signInFailure!;
    if (failures.isNotEmpty) throw failures.removeAt(0);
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

class FakeGroupGateway implements GroupGateway {
  FakeGroupGateway({this.group, List<RankingEntry>? ranking})
    : ranking = ranking ?? [];

  Group? group;
  List<RankingEntry> ranking;
  int fetchCalls = 0;
  int rankingCalls = 0;
  int leaveCalls = 0;
  final List<String> createdNames = [];
  final List<String> joinedCodes = [];
  Object? fetchFailure;
  Object? createFailure;
  Object? joinFailure;
  Object? rankingFailure;
  Object? leaveFailure;

  @override
  Future<Group?> fetchMyGroup() async {
    fetchCalls++;
    if (fetchFailure != null) throw fetchFailure!;
    return group;
  }

  @override
  Future<Group> createGroup(String name) async {
    createdNames.add(name);
    if (createFailure != null) throw createFailure!;
    group = Group(
      id: 'group-new',
      name: name,
      inviteCode: 'NEWCODE1',
      ownerId: testUser.id,
    );
    return group!;
  }

  @override
  Future<Group> joinGroup(String code) async {
    joinedCodes.add(code);
    if (joinFailure != null) throw joinFailure!;
    group = Group(
      id: 'group-joined',
      name: 'Grupo de amigos',
      inviteCode: code,
      ownerId: 'owner-other',
    );
    return group!;
  }

  @override
  Future<List<RankingEntry>> weeklyRanking(String groupId) async {
    rankingCalls++;
    if (rankingFailure != null) throw rankingFailure!;
    return [...ranking];
  }

  @override
  Future<void> leaveGroup(Group group) async {
    leaveCalls++;
    if (leaveFailure != null) throw leaveFailure!;
    this.group = null;
  }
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
