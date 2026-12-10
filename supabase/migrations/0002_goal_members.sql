-- WPlan: convidar pessoas para metas (independente da caixinha).
-- Rode no SQL Editor depois do 0001.

create table public.goal_members (
  goal_id uuid not null references public.goals(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  status  text not null default 'pending' check (status in ('pending','ok')),
  created_at timestamptz not null default now(),
  primary key (goal_id, user_id)
);

create or replace function public.is_goal_owner(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.goals where id = g and owner = auth.uid());
$$;
create or replace function public.is_goal_member(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.goal_members where goal_id = g and user_id = auth.uid());
$$;
create or replace function public.is_active_goal_member(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.goal_members where goal_id = g and user_id = auth.uid() and status = 'ok');
$$;

-- quem divide uma meta (dona ou membro) também enxerga o nome um do outro
create or replace function public.can_see_profile(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p = auth.uid()
    or exists (select 1 from public.connections c
               where (c.user_a = auth.uid() and c.user_b = p) or (c.user_b = auth.uid() and c.user_a = p))
    or exists (select 1 from public.box_members m1 join public.box_members m2 on m1.box_id = m2.box_id
               where m1.user_id = auth.uid() and m2.user_id = p)
    or exists (select 1 from public.goals g
               where (g.owner = auth.uid() and exists (select 1 from public.goal_members gm where gm.goal_id = g.id and gm.user_id = p))
                  or (g.owner = p and exists (select 1 from public.goal_members gm where gm.goal_id = g.id and gm.user_id = auth.uid())))
    or exists (select 1 from public.goal_members a join public.goal_members b on a.goal_id = b.goal_id
               where a.user_id = auth.uid() and b.user_id = p);
$$;

alter table public.goal_members enable row level security;

create policy gm_select on public.goal_members for select to authenticated using (
  user_id = auth.uid() or public.is_goal_owner(goal_id) or public.is_active_goal_member(goal_id));
create policy gm_insert on public.goal_members for insert to authenticated with check (
  status = 'pending' and user_id <> auth.uid()
  and (public.is_goal_owner(goal_id) or public.is_active_goal_member(goal_id)));
create policy gm_update on public.goal_members for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy gm_delete on public.goal_members for delete to authenticated using (user_id = auth.uid() or public.is_goal_owner(goal_id));

-- metas: dona, membros da meta (inclusive convite pendente, para poder aceitar) e membros da caixinha ligada
drop policy goals_select on public.goals;
drop policy goals_update on public.goals;
create policy goals_select on public.goals for select to authenticated using (
  owner = auth.uid() or public.is_goal_member(id) or (box_id is not null and public.is_active_box_member(box_id)));
create policy goals_update on public.goals for update to authenticated
  using (owner = auth.uid() or public.is_active_goal_member(id) or (box_id is not null and public.is_active_box_member(box_id)))
  with check (owner = (select g.owner from public.goals g where g.id = goals.id));

revoke all on public.goal_members from anon;
grant select, insert, update, delete on public.goal_members to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.goal_members;
  end if;
end $$;
