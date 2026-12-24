-- Applied to Athar Workspace as migration "stage_finder_tables"
create table public.stage_assessments (
  id text primary key check (char_length(id) between 8 and 64),
  company_name text not null default '' check (char_length(company_name) <= 60),
  stage smallint not null check (stage between 1 and 5),
  top_factor text check (top_factor in ('cash','biz','doing','goals','deleg','people','systems','strat')),
  answers jsonb not null check (jsonb_typeof(answers) = 'object' and pg_column_size(answers) < 2000),
  done jsonb not null default '{}'::jsonb check (jsonb_typeof(done) = 'object' and pg_column_size(done) < 4000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.stage_assessment_players (
  assessment_id text not null references public.stage_assessments(id) on delete cascade,
  seat smallint not null check (seat between 1 and 4),
  name text not null default '' check (char_length(name) <= 40),
  stage_guess smallint not null check (stage_guess between 1 and 5),
  coins jsonb not null default '{}'::jsonb check (jsonb_typeof(coins) = 'object' and pg_column_size(coins) < 1000),
  primary key (assessment_id, seat)
);
alter table public.stage_assessments enable row level security;
alter table public.stage_assessment_players enable row level security;
revoke all on public.stage_assessments, public.stage_assessment_players from anon, authenticated;
grant select on public.stage_assessments, public.stage_assessment_players to authenticated;
create policy stage_assessments_select_staff on public.stage_assessments for select to authenticated
  using ((select app_private.has_any_role(array['super_admin','project_manager','alumni_manager'])));
create policy stage_players_select_staff on public.stage_assessment_players for select to authenticated
  using ((select app_private.has_any_role(array['super_admin','project_manager','alumni_manager'])));

-- Visitors have no table access: they write only through these two functions.
create function public.stage_save_assessment(p jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.stage_assessments (id, company_name, stage, top_factor, answers, done)
  values (p->>'id', coalesce(p->>'company_name',''), (p->>'stage')::smallint, p->>'top_factor', p->'answers', coalesce(p->'done','{}'::jsonb))
  on conflict (id) do update set company_name = excluded.company_name, stage = excluded.stage,
    top_factor = excluded.top_factor, answers = excluded.answers, done = excluded.done, updated_at = now();
  delete from public.stage_assessment_players where assessment_id = p->>'id';
  insert into public.stage_assessment_players (assessment_id, seat, name, stage_guess, coins)
  select p->>'id', (e->>'seat')::smallint, coalesce(e->>'name',''), (e->>'stage_guess')::smallint, coalesce(e->'coins','{}'::jsonb)
  from jsonb_array_elements(coalesce(p->'players','[]'::jsonb)) e;
end $$;
create function public.stage_delete_assessment(p_id text) returns void
language sql security definer set search_path = '' as $$
  delete from public.stage_assessments where id = p_id;
$$;
revoke all on function public.stage_save_assessment(jsonb), public.stage_delete_assessment(text) from public;
grant execute on function public.stage_save_assessment(jsonb), public.stage_delete_assessment(text) to anon, authenticated;
