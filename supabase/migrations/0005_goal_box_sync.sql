-- WPlan: meta e caixinha ligadas andam juntas + lista de desejos e ajustes dentro da meta.
-- (0004 não é mais usado: a lista de desejos passou para a meta. Pode pular o 0004.)

alter table public.goals
  add column wishes   jsonb not null default '[]',
  add column settings jsonb not null default '{}';  -- { multiCur: bool, cats: [...] }

-- Quem entra numa caixinha entra nas metas ligadas a ela.
create or replace function public.sync_box_member_to_goals() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if pg_trigger_depth() > 1 then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then
    delete from public.goal_members gm using public.goals g
     where gm.goal_id = g.id and g.box_id = old.box_id and gm.user_id = old.user_id;
    return old;
  end if;
  insert into public.goal_members (goal_id, user_id, status)
    select g.id, new.user_id, new.status from public.goals g
     where g.box_id = new.box_id and g.owner <> new.user_id
  on conflict (goal_id, user_id) do update
    set status = case when public.goal_members.status = 'ok' then 'ok' else excluded.status end;
  return new;
end $$;

create trigger box_member_to_goals after insert or update or delete on public.box_members
  for each row execute function public.sync_box_member_to_goals();

-- Quem entra numa meta entra na caixinha ligada a ela (começa com valor mensal 0; a pessoa ajusta).
create or replace function public.sync_goal_member_to_box() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if pg_trigger_depth() > 1 then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then
    delete from public.box_members bm using public.goals g, public.boxes b
     where g.id = old.goal_id and g.box_id = bm.box_id and b.id = bm.box_id
       and bm.user_id = old.user_id and b.created_by <> old.user_id;
    return old;
  end if;
  insert into public.box_members (box_id, user_id, status)
    select g.box_id, new.user_id, new.status from public.goals g
     where g.id = new.goal_id and g.box_id is not null
  on conflict (box_id, user_id) do update
    set status = case when public.box_members.status = 'ok' then 'ok' else excluded.status end;
  return new;
end $$;

create trigger goal_member_to_box after insert or update or delete on public.goal_members
  for each row execute function public.sync_goal_member_to_box();

-- Ao ligar uma caixinha a uma meta, as pessoas dos dois lados passam a valer para os dois.
create or replace function public.sync_goal_link() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if pg_trigger_depth() > 1 or new.box_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.box_id is not distinct from old.box_id then return new; end if;
  insert into public.goal_members (goal_id, user_id, status)
    select new.id, bm.user_id, bm.status from public.box_members bm
     where bm.box_id = new.box_id and bm.user_id <> new.owner
  on conflict (goal_id, user_id) do nothing;
  insert into public.box_members (box_id, user_id, status)
    select new.box_id, gm.user_id, gm.status from public.goal_members gm
     where gm.goal_id = new.id
  on conflict (box_id, user_id) do nothing;
  return new;
end $$;

create trigger goal_link_sync after insert or update of box_id on public.goals
  for each row execute function public.sync_goal_link();
