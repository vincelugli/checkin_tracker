-- Supabase schema for Check-In Track (per-slice two-partner weekly check-in sync)

create extension if not exists pgcrypto;

create table if not exists public.spaces (
  id uuid primary key default gen_random_uuid(),
  invite_code text not null unique check (char_length(invite_code) between 10 and 16),
  invite_expires_at timestamptz,
  partner_a_id uuid not null references auth.users(id) on delete cascade,
  partner_a_name text not null check (char_length(trim(partner_a_name)) between 1 and 64),
  partner_b_id uuid references auth.users(id) on delete set null,
  partner_b_name text not null default 'Partner' check (char_length(trim(partner_b_name)) between 1 and 64),
  created_at timestamptz not null default now(),
  constraint distinct_partners check (partner_b_id is null or partner_a_id <> partner_b_id)
);

create table if not exists public.weekly_checkins (
  space_id uuid not null references public.spaces(id) on delete cascade,
  week_start date not null,
  partner_a jsonb not null default '{}'::jsonb check (pg_column_size(partner_a) <= 32768),
  partner_a_updated_at timestamptz not null default to_timestamp(0),
  partner_b jsonb not null default '{}'::jsonb check (pg_column_size(partner_b) <= 32768),
  partner_b_updated_at timestamptz not null default to_timestamp(0),
  fun_items jsonb not null default '[]'::jsonb check (pg_column_size(fun_items) <= 16384),
  fun_updated_at timestamptz not null default to_timestamp(0),
  primary key (space_id, week_start)
);

alter table public.spaces enable row level security;
alter table public.weekly_checkins enable row level security;

-- Read-only direct table access for members; all mutations go through validated RPCs.
create policy "Members can view their space"
  on public.spaces
  for select
  to authenticated
  using (auth.uid() = partner_a_id or auth.uid() = partner_b_id);

create policy "Members can read weekly checkins"
  on public.weekly_checkins
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.spaces s
      where s.id = weekly_checkins.space_id
        and (s.partner_a_id = auth.uid() or s.partner_b_id = auth.uid())
    )
  );

create or replace function public.generate_invite_code()
returns text
language plpgsql
set search_path = public, extensions
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea := gen_random_bytes(10);
  v_result text := '';
  v_idx int;
begin
  for i in 0..9 loop
    v_idx := (get_byte(v_bytes, i) % 32) + 1;
    v_result := v_result || substr(v_alphabet, v_idx, 1);
  end loop;
  return v_result;
end;
$$;

create or replace function public.create_space(
  p_my_name text,
  p_partner_placeholder text default 'Partner'
)
returns public.spaces
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_my_name text := trim(coalesce(p_my_name, ''));
  v_partner_name text := trim(coalesce(p_partner_placeholder, ''));
  v_code text;
  v_space public.spaces;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if char_length(v_my_name) < 1 or char_length(v_my_name) > 64 then
    raise exception 'Display name must be 1 to 64 characters';
  end if;

  if v_partner_name = '' then
    v_partner_name := 'Partner';
  end if;

  if char_length(v_partner_name) > 64 then
    raise exception 'Partner name must be at most 64 characters';
  end if;

  for attempt in 1..5 loop
    v_code := public.generate_invite_code();
    begin
      insert into public.spaces (
        invite_code,
        invite_expires_at,
        partner_a_id,
        partner_a_name,
        partner_b_name
      )
      values (
        v_code,
        now() + interval '48 hours',
        v_uid,
        v_my_name,
        v_partner_name
      )
      returning * into v_space;

      return v_space;
    exception
      when unique_violation then
        continue;
    end;
  end loop;

  raise exception 'Unable to generate unique invite code';
end;
$$;

create or replace function public.join_space_by_code(
  p_invite_code text,
  p_display_name text
)
returns public.spaces
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_clean_code text := upper(trim(coalesce(p_invite_code, '')));
  v_clean_name text := trim(coalesce(p_display_name, ''));
  v_space public.spaces;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if char_length(v_clean_name) < 1 or char_length(v_clean_name) > 64 then
    raise exception 'Display name must be 1 to 64 characters';
  end if;

  select *
    into v_space
    from public.spaces
   where invite_code = v_clean_code
   for update;

  if not found then
    raise exception 'Invalid or expired invite code';
  end if;

  if v_space.partner_a_id = v_uid then
    update public.spaces
       set partner_a_name = v_clean_name
     where id = v_space.id
     returning * into v_space;
    return v_space;
  end if;

  if v_space.partner_b_id = v_uid then
    update public.spaces
       set partner_b_name = v_clean_name
     where id = v_space.id
     returning * into v_space;
    return v_space;
  end if;

  if v_space.partner_b_id is not null
     or (v_space.invite_expires_at is not null and v_space.invite_expires_at <= now()) then
    raise exception 'Invalid or expired invite code';
  end if;

  update public.spaces
     set partner_b_id = v_uid,
         partner_b_name = v_clean_name,
         invite_expires_at = null
   where id = v_space.id
   returning * into v_space;

  return v_space;
end;
$$;

create or replace function public.update_space_names(
  p_space_id uuid,
  p_partner_a_name text,
  p_partner_b_name text
)
returns public.spaces
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_name_a text := trim(coalesce(p_partner_a_name, ''));
  v_name_b text := trim(coalesce(p_partner_b_name, ''));
  v_space public.spaces;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if char_length(v_name_a) < 1 or char_length(v_name_a) > 64
     or char_length(v_name_b) < 1 or char_length(v_name_b) > 64 then
    raise exception 'Partner names must be 1 to 64 characters';
  end if;

  update public.spaces
     set partner_a_name = v_name_a,
         partner_b_name = v_name_b
   where id = p_space_id
     and (partner_a_id = v_uid or partner_b_id = v_uid)
   returning * into v_space;

  if not found then
    raise exception 'Space not found or access denied';
  end if;

  return v_space;
end;
$$;

create or replace function public.leave_space(
  p_space_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_space public.spaces;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  select *
    into v_space
    from public.spaces
   where id = p_space_id
   for update;

  if not found then
    return;
  end if;

  if v_space.partner_b_id = v_uid then
    update public.spaces
       set partner_b_id = null,
           invite_code = public.generate_invite_code(),
           invite_expires_at = now() + interval '48 hours'
     where id = p_space_id;
  elsif v_space.partner_a_id = v_uid and v_space.partner_b_id is not null then
    update public.spaces
       set partner_a_id = v_space.partner_b_id,
           partner_a_name = v_space.partner_b_name,
           partner_b_id = null,
           invite_code = public.generate_invite_code(),
           invite_expires_at = now() + interval '48 hours'
     where id = p_space_id;
  end if;
end;
$$;

create or replace function public.upsert_checkin_slices(
  p_space_id uuid,
  p_week_start date,
  p_partner_a jsonb default null,
  p_partner_b jsonb default null,
  p_fun_items jsonb default null
)
returns public.weekly_checkins
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := now();
  v_row public.weekly_checkins;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if not exists (
    select 1
      from public.spaces s
     where s.id = p_space_id
       and (s.partner_a_id = v_uid or s.partner_b_id = v_uid)
  ) then
    raise exception 'Access denied';
  end if;

  insert into public.weekly_checkins (
    space_id,
    week_start,
    partner_a,
    partner_a_updated_at,
    partner_b,
    partner_b_updated_at,
    fun_items,
    fun_updated_at
  )
  values (
    p_space_id,
    p_week_start,
    coalesce(p_partner_a, '{}'::jsonb),
    case when p_partner_a is not null then v_now else to_timestamp(0) end,
    coalesce(p_partner_b, '{}'::jsonb),
    case when p_partner_b is not null then v_now else to_timestamp(0) end,
    coalesce(p_fun_items, '[]'::jsonb),
    case when p_fun_items is not null then v_now else to_timestamp(0) end
  )
  on conflict (space_id, week_start) do update
    set partner_a = case
          when p_partner_a is not null then excluded.partner_a
          else public.weekly_checkins.partner_a
        end,
        partner_a_updated_at = case
          when p_partner_a is not null then v_now
          else public.weekly_checkins.partner_a_updated_at
        end,
        partner_b = case
          when p_partner_b is not null then excluded.partner_b
          else public.weekly_checkins.partner_b
        end,
        partner_b_updated_at = case
          when p_partner_b is not null then v_now
          else public.weekly_checkins.partner_b_updated_at
        end,
        fun_items = case
          when p_fun_items is not null then excluded.fun_items
          else public.weekly_checkins.fun_items
        end,
        fun_updated_at = case
          when p_fun_items is not null then v_now
          else public.weekly_checkins.fun_updated_at
        end
  returning * into v_row;

  return v_row;
end;
$$;

revoke all on function public.generate_invite_code() from public;
revoke all on function public.create_space(text, text) from public;
revoke all on function public.join_space_by_code(text, text) from public;
revoke all on function public.update_space_names(uuid, text, text) from public;
revoke all on function public.leave_space(uuid) from public;
revoke all on function public.upsert_checkin_slices(uuid, date, jsonb, jsonb, jsonb) from public;

grant usage on schema public to authenticated;
revoke all on table public.spaces, public.weekly_checkins from anon, authenticated;
grant select on table public.spaces, public.weekly_checkins to authenticated;

grant execute on function public.create_space(text, text) to authenticated;
grant execute on function public.join_space_by_code(text, text) to authenticated;
grant execute on function public.update_space_names(uuid, text, text) to authenticated;
grant execute on function public.leave_space(uuid) to authenticated;
grant execute on function public.upsert_checkin_slices(uuid, date, jsonb, jsonb, jsonb) to authenticated;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'weekly_checkins'
  ) then
    alter publication supabase_realtime add table public.weekly_checkins;
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'spaces'
  ) then
    alter publication supabase_realtime add table public.spaces;
  end if;
end;
$$;
