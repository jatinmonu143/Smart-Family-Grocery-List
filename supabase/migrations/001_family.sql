-- Run once in a new Supabase project. All writes go through the authenticated RPC.
begin;
create schema if not exists grocery;
revoke all on schema grocery from public, anon, authenticated;
create table grocery.houses(id uuid primary key, cursor bigint not null default 0);
create table grocery.access(hid uuid references grocery.houses on delete cascade, account uuid references auth.users on delete cascade, role text not null check(role in ('Owner','Editor','Viewer')), primary key(hid,account));
create unique index one_owner on grocery.access(hid) where role='Owner';
create table grocery.invites(id uuid primary key default gen_random_uuid(),hid uuid references grocery.houses on delete cascade,digest bytea unique not null,role text not null check(role in ('Viewer','Editor')),expires timestamptz not null default now()+interval '48 hours');
create table grocery.records(hid uuid references grocery.houses on delete cascade,entity text not null,target uuid not null,body jsonb not null,revision bigint not null,primary key(hid,entity,target));
create index catchup on grocery.records(hid,revision);
create unique index one_checkout on grocery.records(hid,(body->>'lid')) where entity='expenses' and body->>'lid' is not null;
create table grocery.applied(hid uuid references grocery.houses on delete cascade, op uuid, account uuid not null, primary key(hid,op));
alter table grocery.houses enable row level security;
alter table grocery.access enable row level security;
alter table grocery.records enable row level security;
alter table grocery.invites enable row level security;
alter table grocery.applied enable row level security;
create policy own_access on grocery.access for select to authenticated using(account=auth.uid());
create policy household_read on grocery.records for select to authenticated using(exists(select 1 from grocery.access a where a.hid=records.hid and a.account=auth.uid()));
-- No direct data API grants. The RPC checks membership after locking the household.
create function public.family(request jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 actor uuid:=auth.uid(); h uuid:=(request->>'hid')::uuid; cmd text:=request->>'action';
 access_role text; n bigint; invite grocery.invites; token text; result jsonb:='{}';
 entry jsonb; doc jsonb; kind text; target_id uuid; who uuid; new_role text; existing jsonb;
begin
 if actor is null then raise exception 'authentication_required'; end if;
 if cmd='accounts' then
 return jsonb_build_object('homes',coalesce((select jsonb_agg(jsonb_build_object('id',a.hid,'name',r.body->>'name')) from grocery.access a join grocery.records r on r.hid=a.hid and r.entity='homes' where a.account=actor),'[]'));
 end if;
 if cmd='delete_account' then
 if exists(select 1 from grocery.access a where a.account=actor and a.role='Owner') then raise exception 'transfer_ownership_first'; end if;
 if exists(select 1 from grocery.access a where a.account=actor) then raise exception 'leave_households_first'; end if;
 delete from auth.users where id=actor;
 return result;
 end if;
 if cmd='create' then
 insert into grocery.houses(id) values(h);
 insert into grocery.access values(h,actor,'Owner');
 elsif cmd='join' then
 select * into invite from grocery.invites i where i.digest=sha256(convert_to(request->>'token','UTF8')) and i.expires>now() for update;
 if not found then raise exception 'invalid_or_expired'; end if;
 h:=invite.hid;
 end if;
 select cursor into n from grocery.houses where id=h for update;
 if cmd='join' then
 insert into grocery.access values(h,actor,invite.role);
 delete from grocery.invites where id=invite.id;
 n:=n+1; target_id:=gen_random_uuid();
 insert into grocery.records values(h,'members',target_id,jsonb_build_object('hid',h,'id',target_id,'account',actor,'name',left(request->>'name',100),'role',invite.role,'deleted',0,'color',2,'updated',now()),n);
 end if;
 select role into access_role from grocery.access a where a.hid=h and a.account=actor;
 if access_role is null then raise exception 'membership_required'; end if;
 if cmd in ('invite','revoke','pending','role','remove','transfer','destroy') and access_role<>'Owner' then raise exception 'owner_required'; end if;
 if cmd='destroy' then
 delete from grocery.houses where id=h;
 return result;
 elsif cmd in ('invite','pending','revoke') then
 if cmd='invite' then
 token:=replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','');
 insert into grocery.invites(hid,digest,role) values(h,sha256(convert_to(token,'UTF8')),request->>'role');
 result:=jsonb_build_object('token',token);
 elsif cmd='revoke' then
 delete from grocery.invites i where i.hid=h and i.id=(request->>'id')::uuid;
 end if;
 return result||jsonb_build_object('invites',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'role',i.role,'expires',i.expires)) from grocery.invites i where i.hid=h and i.expires>now()),'[]'));
 elsif cmd in ('leave','role','transfer','remove') then
 who:=case when cmd='leave' then actor else (request->>'account')::uuid end;
 if not exists(select 1 from grocery.access a where a.hid=h and a.account=who and role<>'Owner') then raise exception 'member_required'; end if;
 n:=n+1;
 if cmd in ('leave','remove') then
 delete from grocery.access a where a.hid=h and a.account=who;
 update grocery.records r set body=body||'{"deleted":1}',revision=n where r.hid=h and entity='members' and body->>'account'=who::text;
 update grocery.records r set body=body||'{"member":null}',revision=n where r.hid=h and entity='items' and body->>'member' in (select m.target::text from grocery.records m where m.hid=h and m.entity='members' and m.body->>'account'=who::text);
 else
 if cmd='transfer' then
 update grocery.access a set role='Editor' where a.hid=h and a.account=actor;
 update grocery.records r set body=body||'{"role":"Editor"}',revision=n where r.hid=h and entity='members' and body->>'account'=actor::text;
 new_role:='Owner';
 else
 new_role:=request->>'role';
 if new_role not in ('Editor','Viewer') then raise exception 'invalid_role'; end if;
 end if;
 update grocery.access a set role=new_role where a.hid=h and a.account=who;
 update grocery.records r set body=body||jsonb_build_object('role',new_role),revision=n where r.hid=h and entity='members' and body->>'account'=who::text;
 end if;
 elsif cmd='push' then
 if access_role='Viewer' then raise exception 'read_only'; end if;
 if n is distinct from (request->>'cursor')::bigint and exists(select 1 from jsonb_array_elements(request->'batch') b where not exists(select 1 from grocery.applied a where a.hid=h and a.op=(b->>'op')::uuid and a.account=actor)) then raise exception 'revision_conflict'; end if;
 for entry in select * from jsonb_array_elements(request->'batch') loop
 kind:=entry->>'entity'; target_id:=(entry->>'target')::uuid; doc:=entry->'body';
 if kind not in ('homes','members','categories','budgets','lists','items','expenses','lines') or (access_role<>'Owner' and kind not in ('lists','items','expenses','lines')) then raise exception 'forbidden'; end if;
 if (doc->>'id')::uuid is distinct from target_id or (case when kind='homes' then target_id else (doc->>'hid')::uuid end) is distinct from h then raise exception 'invalid_scope'; end if;
 if kind='members' and doc->>'account' is not null then
 if not exists(select 1 from grocery.access a where a.hid=h and a.account=(doc->>'account')::uuid and a.role=doc->>'role') then raise exception 'invalid_role'; end if;
 end if;
 insert into grocery.applied values(h,(entry->>'op')::uuid,actor) on conflict do nothing;
 if not found then continue; end if;
 select body into existing from grocery.records r where r.hid=h and r.entity=kind and r.target=target_id;
 if kind='lines' and existing->>'item' is not null and existing is distinct from doc then raise exception 'immutable_snapshot'; end if;
 n:=n+1;
 insert into grocery.records values(h,kind,target_id,doc,n) on conflict(hid,entity,target) do update set body=excluded.body,revision=excluded.revision;
 end loop;
 elsif cmd not in ('pull','create','join') then raise exception 'unknown_action';
 end if;
 update grocery.houses set cursor=n where id=h;
 return jsonb_build_object('hid',h,'role',access_role,'cursor',n,'changes',coalesce((select jsonb_agg(to_jsonb(r) order by r.revision) from grocery.records r where r.hid=h and r.revision>coalesce((request->>'cursor')::bigint,0)),'[]'));
end $$;
revoke all on function public.family(jsonb) from public,anon;
grant execute on function public.family(jsonb) to authenticated;
commit;
