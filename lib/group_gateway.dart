import 'package:supabase_flutter/supabase_flutter.dart';

import 'error_messages.dart';

class Group {
  const Group({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.ownerId,
  });

  final String id;
  final String name;
  final String inviteCode;
  final String ownerId;

  factory Group.fromMap(Map<String, dynamic> map) {
    return Group(
      id: map['id'] as String,
      name: map['name'] as String,
      inviteCode: map['invite_code'] as String,
      ownerId: map['owner_id'] as String,
    );
  }
}

class RankingEntry {
  const RankingEntry({required this.name, required this.totalSteps});

  final String name;
  final int totalSteps;

  factory RankingEntry.fromMap(Map<String, dynamic> map) {
    final rawTotal = map['total'];
    final total = rawTotal is num ? rawTotal.toInt() : 0;
    return RankingEntry(
      name: (map['name'] as String?) ?? 'Sin nombre',
      totalSteps: total < 0 ? 0 : total,
    );
  }
}

/// Error de operaciones de grupos con un mensaje listo para mostrar.
class GroupFailure implements Exception {
  const GroupFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class GroupGateway {
  Future<Group?> fetchMyGroup();

  Future<Group> createGroup(String name);

  Future<Group> joinGroup(String code);

  Future<List<RankingEntry>> weeklyRanking(String groupId);

  Future<void> leaveGroup(Group group);
}

class SupabaseGroupGateway implements GroupGateway {
  SupabaseGroupGateway(this._client);

  final SupabaseClient _client;

  String get _uid {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const GroupFailure('Tenés que iniciar sesión para usar grupos.');
    }
    return uid;
  }

  @override
  Future<Group?> fetchMyGroup() async {
    try {
      final uid = _uid;
      final row = await _client
          .from('group_members')
          .select('groups(id, name, invite_code, owner_id)')
          .eq('user_id', uid)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      final rawGroup = row['groups'];
      if (rawGroup is! Map) return null;
      return Group.fromMap(Map<String, dynamic>.from(rawGroup));
    } catch (error) {
      throw GroupFailure(_groupMessage(error));
    }
  }

  @override
  Future<Group> createGroup(String name) async {
    try {
      final response = await _client.rpc(
        'create_group',
        params: {'name': name.trim()},
      );
      return _parseGroup(response);
    } catch (error) {
      throw GroupFailure(_groupMessage(error));
    }
  }

  @override
  Future<Group> joinGroup(String code) async {
    try {
      final response = await _client.rpc(
        'join_group',
        params: {'code': code.trim().toUpperCase()},
      );
      return _parseGroup(response);
    } catch (error) {
      throw GroupFailure(_groupMessage(error));
    }
  }

  @override
  Future<List<RankingEntry>> weeklyRanking(String groupId) async {
    try {
      final response = await _client.rpc(
        'weekly_ranking',
        params: {'group_id': groupId},
      );
      if (response is! List) return const [];
      return [
        for (final item in response)
          if (item is Map)
            RankingEntry.fromMap(Map<String, dynamic>.from(item)),
      ];
    } catch (error) {
      throw GroupFailure(_groupMessage(error));
    }
  }

  @override
  Future<void> leaveGroup(Group group) async {
    try {
      final uid = _uid;
      if (group.ownerId == uid) {
        await _client.from('groups').delete().eq('id', group.id);
      } else {
        await _client
            .from('group_members')
            .delete()
            .eq('group_id', group.id)
            .eq('user_id', uid);
      }
    } catch (error) {
      throw GroupFailure(_groupMessage(error));
    }
  }

  static Group _parseGroup(Object? response) {
    if (response is Map) {
      return Group.fromMap(Map<String, dynamic>.from(response));
    }
    if (response is List && response.isNotEmpty && response.first is Map) {
      return Group.fromMap(Map<String, dynamic>.from(response.first as Map));
    }
    throw const GroupFailure('Supabase no devolvió el grupo creado.');
  }

  static String _groupMessage(Object error) {
    if (error is GroupFailure) return error.message;
    return realErrorMessage(error);
  }
}

/// Corona al primero (o a todos los que empataron primero) solo si hay pasos.
bool shouldShowCrown(int steps, int topSteps) => topSteps > 0 && steps == topSteps;

int topRankingSteps(List<RankingEntry> entries) {
  var top = 0;
  for (final entry in entries) {
    if (entry.totalSteps > top) top = entry.totalSteps;
  }
  return top;
}
