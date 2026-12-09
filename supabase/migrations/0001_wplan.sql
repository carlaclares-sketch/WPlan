-- WPlan: schema inicial (Supabase / Postgres).
-- Rode no SQL Editor do Supabase (ou com `supabase db push`).
-- Todas as tabelas têm RLS: cada pessoa só vê o que é dela ou das caixinhas de que participa.

-- =========================================================
-- Perfis
-- =========================================================
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  name        text not null default '',
  code        text not null unique,
  salary_day  int  not null default 5 check (salary_day between 1 and 31),
  notify      boolean not null default true,
  notify_time text not null default '09:00',
  theme       text not null default 'auto' check (theme in ('auto','day','black','night')),
  onboarded   boolean not null default false,
  tips_hidden boolean not null default false,
  created_at  timestamptz not null default now()
);

create or replace function public.gen_profile_code() returns text
language plpgsql as $$
declare c text;
begin
  loop
    c := 'WP-' || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 4));
    exit when not exists (select 1 from public.profiles where code = c);
  end loop;
  return c;
end $$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name, code)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', ''), public.gen_profile_code());
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- =========================================================
-- Conexões (apelidos são privados: nick_a é como A chama B, nick_b é como B chama A)
-- =========================================================
create table public.connections (
  id         uuid primary key default gen_random_uuid(),
  user_a     uuid not null references public.profiles(id) on delete cascade, -- quem pediu
  user_b     uuid not null references public.profiles(id) on delete cascade, -- quem recebeu
  nick_a     text not null default '',
  nick_b     text not null default '',
  status     text not null default 'pending' check (status in ('pending','ok')),
  created_at timestamptz not null default now(),
  unique (user_a, user_b),
  check (user_a <> user_b)
);

create or replace function public.connections_guard() returns trigger
language plpgsql as $$
begin
  if new.user_a <> old.user_a or new.user_b <> old.user_b then
    raise exception 'connection members are immutable';
  end if;
  if new.status <> old.status and auth.uid() <> old.user_b then
    raise exception 'only the invited person can accept';
  end if;
  if new.nick_a <> old.nick_a and auth.uid() <> old.user_a then
    raise exception 'nick_a belongs to the requester';
  end if;
  if new.nick_b <> old.nick_b and auth.uid() <> old.user_b then
    raise exception 'nick_b belongs to the invited person';
  end if;
  return new;
end $$;

create trigger connections_guard before update on public.connections
  for each row execute function public.connections_guard();

-- =========================================================
-- Caixinhas
-- =========================================================
create table public.boxes (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  type       text not null check (type in ('joint','solo')),
  color      text not null default '#1C2DB5',
  goal       numeric not null check (goal >= 0),
  deadline   date,
  initial    numeric not null default 0,
  created_by uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.box_members (
  box_id  uuid not null references public.boxes(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  monthly numeric not null default 0 check (monthly >= 0),
  months  int[] not null default '{1,2,3,4,5,6,7,8,9,10,11,12}',
  status  text not null default 'ok' check (status in ('pending','ok')),
  primary key (box_id, user_id)
);

create table public.box_entries (
  id         uuid primary key default gen_random_uuid(),
  box_id     uuid not null references public.boxes(id) on delete cascade,
  user_id    uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  date       date not null,
  amount     numeric not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index on public.box_entries (box_id, date);

create table public.box_skips (
  id         uuid primary key default gen_random_uuid(),
  box_id     uuid not null references public.boxes(id) on delete cascade,
  user_id    uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  month      text not null check (month ~ '^[0-9]{4}-[0-9]{2}$'),
  amount     numeric not null default 0,
  created_at timestamptz not null default now(),
  unique (box_id, user_id, month)
);

-- =========================================================
-- Metas (viagem, casamento, casa, carro, reserva, livre)
-- =========================================================
create table public.goals (
  id           uuid primary key default gen_random_uuid(),
  owner        uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind         text not null check (kind in ('viagem','casamento','casa','carro','reserva','livre')),
  name         text not null,
  dest         text not null default '',
  date_start   date,
  date_end     date,
  people       int not null default 1 check (people >= 1),
  rates        jsonb not null default '{}',
  buffer       numeric not null default 0,
  cover        text,
  color        text not null default '#1C2DB5',
  box_id       uuid references public.boxes(id) on delete set null,
  monthly_cost numeric not null default 0,
  months       int not null default 0,
  items        jsonb not null default '[]',
  checklist    jsonb not null default '[]',
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$ begin new.updated_at := now(); return new; end $$;
create trigger goals_touch before update on public.goals
  for each row execute function public.touch_updated_at();

-- =========================================================
-- Avisos (ex.: "fulano pulou o mês")
-- =========================================================
create table public.notices (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade, -- quem recebe
  box_id     uuid not null references public.boxes(id) on delete cascade,
  who        uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  amount     numeric not null default 0,
  month      text not null,
  read       boolean not null default false,
  created_at timestamptz not null default now()
);

-- =========================================================
-- Funções auxiliares (security definer evita recursão de RLS)
-- =========================================================
create or replace function public.is_box_member(b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.box_members where box_id = b and user_id = auth.uid());
$$;

create or replace function public.is_active_box_member(b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.box_members where box_id = b and user_id = auth.uid() and status = 'ok');
$$;

create or replace function public.is_active_member_of(b uuid, u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.box_members where box_id = b and user_id = u and status = 'ok');
$$;

create or replace function public.can_see_profile(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p = auth.uid()
    or exists (select 1 from public.connections c
               where (c.user_a = auth.uid() and c.user_b = p) or (c.user_b = auth.uid() and c.user_a = p))
    or exists (select 1 from public.box_members m1 join public.box_members m2 on m1.box_id = m2.box_id
               where m1.user_id = auth.uid() and m2.user_id = p);
$$;

-- Busca por código de convite: devolve só id e nome.
create or replace function public.find_profile_by_code(c text)
returns table (id uuid, name text)
language sql stable security definer set search_path = public as $$
  select p.id, p.name from public.profiles p where p.code = upper(trim(c)) and p.id <> auth.uid();
$$;

-- =========================================================
-- RLS
-- =========================================================
alter table public.profiles    enable row level security;
alter table public.connections enable row level security;
alter table public.boxes       enable row level security;
alter table public.box_members enable row level security;
alter table public.box_entries enable row level security;
alter table public.box_skips   enable row level security;
alter table public.goals       enable row level security;
alter table public.notices     enable row level security;

-- profiles
create policy profiles_select on public.profiles for select to authenticated using (public.can_see_profile(id));
create policy profiles_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- connections
create policy conn_select on public.connections for select to authenticated using (auth.uid() in (user_a, user_b));
create policy conn_insert on public.connections for insert to authenticated with check (user_a = auth.uid() and status = 'pending');
create policy conn_update on public.connections for update to authenticated using (auth.uid() in (user_a, user_b)) with check (auth.uid() in (user_a, user_b));
create policy conn_delete on public.connections for delete to authenticated using (auth.uid() in (user_a, user_b));

-- boxes
create policy boxes_select on public.boxes for select to authenticated using (created_by = auth.uid() or public.is_box_member(id));
create policy boxes_insert on public.boxes for insert to authenticated with check (created_by = auth.uid());
create policy boxes_update on public.boxes for update to authenticated using (created_by = auth.uid() or public.is_active_box_member(id)) with check (created_by = (select b.created_by from public.boxes b where b.id = boxes.id));
create policy boxes_delete on public.boxes for delete to authenticated using (created_by = auth.uid());

-- box_members
create policy bm_select on public.box_members for select to authenticated using (user_id = auth.uid() or public.is_active_box_member(box_id));
create policy bm_insert on public.box_members for insert to authenticated with check (
  (user_id = auth.uid() and status = 'ok' and exists (select 1 from public.boxes b where b.id = box_id and b.created_by = auth.uid()))
  or (status = 'pending' and public.is_active_box_member(box_id))
);
create policy bm_update on public.box_members for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy bm_delete on public.box_members for delete to authenticated using (
  user_id = auth.uid() or exists (select 1 from public.boxes b where b.id = box_id and b.created_by = auth.uid())
);

-- box_entries
create policy be_select on public.box_entries for select to authenticated using (public.is_active_box_member(box_id));
create policy be_insert on public.box_entries for insert to authenticated with check (user_id = auth.uid() and public.is_active_box_member(box_id));
create policy be_update on public.box_entries for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy be_delete on public.box_entries for delete to authenticated using (user_id = auth.uid());

-- box_skips
create policy bs_select on public.box_skips for select to authenticated using (public.is_active_box_member(box_id));
create policy bs_insert on public.box_skips for insert to authenticated with check (user_id = auth.uid() and public.is_active_box_member(box_id));
create policy bs_update on public.box_skips for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy bs_delete on public.box_skips for delete to authenticated using (user_id = auth.uid());

-- goals: dona da meta e membros ativos da caixinha vinculada
create policy goals_select on public.goals for select to authenticated using (owner = auth.uid() or (box_id is not null and public.is_active_box_member(box_id)));
create policy goals_insert on public.goals for insert to authenticated with check (owner = auth.uid());
create policy goals_update on public.goals for update to authenticated using (owner = auth.uid() or (box_id is not null and public.is_active_box_member(box_id))) with check (owner = (select g.owner from public.goals g where g.id = goals.id));
create policy goals_delete on public.goals for delete to authenticated using (owner = auth.uid());

-- notices
create policy notices_select on public.notices for select to authenticated using (user_id = auth.uid());
create policy notices_insert on public.notices for insert to authenticated with check (
  who = auth.uid() and public.is_active_box_member(box_id) and public.is_active_member_of(box_id, user_id)
);
create policy notices_update on public.notices for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notices_delete on public.notices for delete to authenticated using (user_id = auth.uid());

-- =========================================================
-- Permissões e realtime
-- =========================================================
revoke all on all tables in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant execute on function public.find_profile_by_code(text) to authenticated;
revoke execute on function public.find_profile_by_code(text) from anon, public;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table
      public.profiles, public.connections, public.boxes, public.box_members,
      public.box_entries, public.box_skips, public.goals, public.notices;
  end if;
end $$;
