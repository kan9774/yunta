import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('migración de grupos y ranking mantiene seguridad y semana local', () {
    final sql = File(
      'supabase/migrations/20261230000001_groups_and_weekly_ranking.sql',
    ).readAsStringSync();
    expect(sql, contains('create table if not exists public.groups'));
    expect(sql, contains('invite_code text not null unique'));
    expect(sql, contains('create table if not exists public.group_members'));
    expect(sql, contains('primary key (group_id, user_id)'));
    expect(sql, contains('alter table public.groups enable row level security'));
    expect(
      sql,
      contains('alter table public.group_members enable row level security'),
    );
    expect(sql, contains('create or replace function public.create_group(name text)'));
    expect(sql, contains('create or replace function public.join_group(code text)'));
    expect(
      sql,
      contains('create or replace function public.weekly_ranking(group_id uuid)'),
    );
    expect(RegExp('security definer').allMatches(sql).length, greaterThanOrEqualTo(3));
    expect(RegExp("set search_path = public").allMatches(sql).length, greaterThanOrEqualTo(3));
    expect(sql, contains("date_trunc('week', current_date)"));
    expect(sql, contains('between week_start and week_end'));
    expect(sql, contains('No pertenecés a este grupo.'));
    expect(sql, contains('coalesce(sum(ds.steps), 0)::bigint'));
    expect(sql, contains('left join public.daily_steps ds'));
    expect(sql, isNot(contains('grant select on table public.daily_steps to anon')));
  });
}
