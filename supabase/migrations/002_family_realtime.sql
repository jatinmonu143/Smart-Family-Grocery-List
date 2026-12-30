-- Realtime signals contain only a household ID and revision. Clients always
-- fetch actual changes through public.family, including permission checks.
begin;

create table public.family_revisions (
  house uuid primary key references grocery_private.houses(id),
  revision bigint not null
);
alter table public.family_revisions enable row level security;
revoke all on public.family_revisions from public, anon, authenticated;
grant select on public.family_revisions to authenticated;

create function grocery_private.can_read_revision(h uuid)
returns boolean language sql stable security definer
set search_path = pg_catalog, grocery_private
as $$
  select exists (
    select 1 from members where house = h and account = auth.uid()
  )
$$;
revoke all on function grocery_private.can_read_revision(uuid) from public, anon;
grant execute on function grocery_private.can_read_revision(uuid) to authenticated;

create policy members_read_revisions on public.family_revisions
  for select to authenticated
  using (grocery_private.can_read_revision(house));

create function grocery_private.signal_revision()
returns trigger language plpgsql
set search_path = pg_catalog, grocery_private
as $$
begin
  insert into public.family_revisions(house, revision) values (new.id, new.revision)
    on conflict (house) do update set revision = excluded.revision;
  return new;
end
$$;
revoke all on function grocery_private.signal_revision() from public, anon, authenticated;
create trigger signal_family_revision after insert or update of revision
  on grocery_private.houses for each row execute function grocery_private.signal_revision();

insert into public.family_revisions(house, revision)
  select id, revision from grocery_private.houses on conflict do nothing;

-- Standalone PostgreSQL test databases can run without a Realtime server.
do $$
begin
  if exists (select 1 from pg_publication where pubname='supabase_realtime') then
    alter publication supabase_realtime add table public.family_revisions;
  end if;
end
$$;
commit;
