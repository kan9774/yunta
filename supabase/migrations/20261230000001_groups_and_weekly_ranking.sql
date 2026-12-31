-- Yunta · grupos y ranking semanal
--
-- Tablas:
--   public.groups         (id, name, invite_code único, owner_id, created_at)
--   public.group_members  (group_id, user_id, joined_at), PK (group_id, user_id)
--
-- Seguridad:
--   - RLS activado en ambas tablas: cada usuario solo ve los grupos a los que
--     pertenece y su propia membresía.
--   - create_group(name), join_group(code) y weekly_ranking(group_id) son
--     SECURITY DEFINER con search_path fijo.
--   - weekly_ranking verifica la membresía y devuelve únicamente el nombre
--     visible y el total de la semana (lunes a domingo); nunca expone días ni
--     filas de daily_steps de otros usuarios.
--   - daily_steps sigue con su RLS original: nadie más puede leerla directo.
--   - Salir de un grupo: el miembro borra su propia fila de group_members;
--     si es el dueño, borra el grupo (cascade elimina las membresías).

create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 80),
  invite_code text not null unique check (char_length(invite_code) between 4 and 16),
  owner_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.group_members (
  group_id uuid not null references public.groups (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);

create index if not exists group_members_user_id_idx
  on public.group_members (user_id);

alter table public.groups enable row level security;
alter table public.group_members enable row level security;

revoke all on table public.groups from anon;
revoke all on table public.group_members from anon;
revoke all on table public.groups from authenticated;
revoke all on table public.group_members from authenticated;

-- El alta en grupos/membresías se hace por las funciones RPC.
-- El cliente solo necesita leer y borrar (salir del grupo / borrar si es dueño).
grant select, delete on table public.groups to authenticated;
grant select, delete on table public.group_members to authenticated;

-- groups: solo los miembros ven su grupo -------------------------------------------

drop policy if exists "groups_select_member" on public.groups;
create policy "groups_select_member"
  on public.groups
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.group_members gm
      where gm.group_id = groups.id
        and gm.user_id = auth.uid()
    )
  );

drop policy if exists "groups_delete_owner" on public.groups;
create policy "groups_delete_owner"
  on public.groups
  for delete
  to authenticated
  using (owner_id = auth.uid());

-- group_members: cada usuario solo ve/borra su propia membresía -------------------

drop policy if exists "group_members_select_own" on public.group_members;
create policy "group_members_select_own"
  on public.group_members
  for select
  to authenticated
  using (user_id = auth.uid());

drop policy if exists "group_members_delete_own" on public.group_members;
create policy "group_members_delete_own"
  on public.group_members
  for delete
  to authenticated
  using (user_id = auth.uid());

-- Crear grupo ----------------------------------------------------------------------

create or replace function public.create_group(name text)
returns public.groups
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  new_code text;
  result public.groups;
begin
  if uid is null then
    raise exception 'Tenés que iniciar sesión para crear un grupo.';
  end if;

  if char_length(btrim(coalesce(name, ''))) not between 1 and 80 then
    raise exception 'El nombre del grupo debe tener entre 1 y 80 caracteres.';
  end if;

  for attempt in 1..20 loop
    new_code := upper(
      substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)
    );
    begin
      insert into public.groups (name, invite_code, owner_id)
      values (btrim(create_group.name), new_code, uid)
      returning * into result;
      exit;
    exception when unique_violation then
      if attempt = 20 then
        raise exception 'No se pudo generar un código de invitación único.';
      end if;
    end;
  end loop;

  insert into public.group_members (group_id, user_id)
  values (result.id, uid);

  return result;
end;
$$;

-- Unirse a un grupo con código -----------------------------------------------------

create or replace function public.join_group(code text)
returns public.groups
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  normalized_code text := upper(btrim(coalesce(code, '')));
  result public.groups;
begin
  if uid is null then
    raise exception 'Tenés que iniciar sesión para unirte a un grupo.';
  end if;

  if normalized_code = '' then
    raise exception 'Ingresá un código de invitación.';
  end if;

  select g.*
    into result
    from public.groups g
   where g.invite_code = normalized_code;

  if not found then
    raise exception 'No existe un grupo con el código %.', normalized_code;
  end if;

  insert into public.group_members (group_id, user_id)
  values (result.id, uid)
  on conflict (group_id, user_id) do nothing;

  return result;
end;
$$;

-- Ranking semanal (lunes a domingo, fecha local de la base) ------------------------

create or replace function public.weekly_ranking(group_id uuid)
returns table (name text, total bigint)
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  week_start date := date_trunc('week', current_date)::date;
  week_end date := week_start + 6;
begin
  if uid is null then
    raise exception 'Tenés que iniciar sesión para ver el ranking.';
  end if;

  if not exists (
    select 1
      from public.group_members gm
     where gm.group_id = weekly_ranking.group_id
       and gm.user_id = uid
  ) then
    raise exception 'No pertenecés a este grupo.';
  end if;

  return query
    select p.name::text as member_name,
           coalesce(sum(ds.steps), 0)::bigint as total_steps
      from public.group_members gm
      join public.profiles p on p.id = gm.user_id
      left join public.daily_steps ds
        on ds.user_id = gm.user_id
       and ds.day between week_start and week_end
     where gm.group_id = weekly_ranking.group_id
     group by p.id, p.name
     order by total_steps desc, member_name asc;
end;
$$;

-- Permisos de ejecución: solo usuarios autenticados ---------------------------------

revoke all on function public.create_group(text) from public;
revoke all on function public.create_group(text) from anon;
grant execute on function public.create_group(text) to authenticated;

revoke all on function public.join_group(text) from public;
revoke all on function public.join_group(text) from anon;
grant execute on function public.join_group(text) to authenticated;

revoke all on function public.weekly_ranking(uuid) from public;
revoke all on function public.weekly_ranking(uuid) from anon;
grant execute on function public.weekly_ranking(uuid) to authenticated;
