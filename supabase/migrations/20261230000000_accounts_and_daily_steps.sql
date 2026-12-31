-- Yunta · cuentas y pasos diarios (sin grupos ni ranking todavía)
--
-- Tablas:
--   public.profiles     (id = auth.users.id, name)
--   public.daily_steps  (user_id, day, steps, updated_at), PK (user_id, day)
--
-- Seguridad:
--   - RLS activado en ambas tablas: cada usuario lee y escribe solo sus filas.
--   - El trigger preserve_daily_steps_max garantiza que ningún upsert,
--     inserción o actualización baje los pasos ya guardados para ese día.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.daily_steps (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  steps integer not null check (steps >= 0),
  updated_at timestamptz not null default now(),
  primary key (user_id, day)
);

alter table public.profiles enable row level security;
alter table public.daily_steps enable row level security;

revoke all on table public.profiles from anon;
revoke all on table public.daily_steps from anon;
grant select, insert, update on table public.profiles to authenticated;
grant select, insert, update on table public.daily_steps to authenticated;

-- profiles: solo el propio usuario -------------------------------------------------

drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own"
  on public.profiles
  for select
  to authenticated
  using (auth.uid() = id);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles
  for insert
  to authenticated
  with check (auth.uid() = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- daily_steps: solo el propio usuario ----------------------------------------------

drop policy if exists "daily_steps_select_own" on public.daily_steps;
create policy "daily_steps_select_own"
  on public.daily_steps
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "daily_steps_insert_own" on public.daily_steps;
create policy "daily_steps_insert_own"
  on public.daily_steps
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "daily_steps_update_own" on public.daily_steps;
create policy "daily_steps_update_own"
  on public.daily_steps
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Ningún cliente puede borrar filas (no hay política de delete).

-- updated_at y "nunca bajar los pasos" ---------------------------------------------

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at
  before update on public.profiles
  for each row
  execute function public.touch_updated_at();

-- En un INSERT OLD es null (se conserva NEW.steps).
-- En un UPDATE (incluido ON CONFLICT DO UPDATE de un upsert) se toma el máximo
-- entre los pasos guardados y los nuevos, y no se permite mover la fila de
-- usuario/día.
create or replace function public.preserve_daily_steps_max()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'UPDATE' then
    new.user_id := old.user_id;
    new.day := old.day;
    new.steps := greatest(old.steps, new.steps);
  else
    new.steps := greatest(coalesce(new.steps, 0), 0);
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists daily_steps_preserve_max on public.daily_steps;
create trigger daily_steps_preserve_max
  before insert or update on public.daily_steps
  for each row
  execute function public.preserve_daily_steps_max();

-- Perfil automático al registrarse -------------------------------------------------
-- El nombre visible llega en auth signUp options.data.name.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  visible_name text;
begin
  visible_name := btrim(coalesce(new.raw_user_meta_data ->> 'name', ''));
  if visible_name = '' then
    visible_name := split_part(coalesce(new.email, 'usuario'), '@', 1);
  end if;
  if char_length(visible_name) > 80 then
    visible_name := left(visible_name, 80);
  end if;

  insert into public.profiles (id, name)
  values (new.id, visible_name)
  on conflict (id) do nothing;

  return new;
end;
$$;

revoke all on function public.handle_new_user() from public;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();
