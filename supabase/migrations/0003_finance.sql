-- WPlan: planejador financeiro individual (perfil, contas fixas, envelopes e compras).
-- Um documento por pessoa. Só a própria pessoa lê e escreve.
create table public.finance (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  data       jsonb not null default '{}',
  updated_at timestamptz not null default now()
);

create trigger finance_touch before update on public.finance
  for each row execute function public.touch_updated_at();

alter table public.finance enable row level security;
create policy fin_select on public.finance for select to authenticated using (user_id = auth.uid());
create policy fin_insert on public.finance for insert to authenticated with check (user_id = auth.uid());
create policy fin_update on public.finance for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy fin_delete on public.finance for delete to authenticated using (user_id = auth.uid());

revoke all on public.finance from anon;
grant select, insert, update, delete on public.finance to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.finance;
  end if;
end $$;
