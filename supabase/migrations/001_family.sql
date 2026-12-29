-- Apply as a Supabase database administrator. The app only uses the public key.
begin;
create schema if not exists grocery_private;
revoke all on schema grocery_private from public,anon,authenticated;

create table grocery_private.houses(
 id uuid primary key, revision bigint not null default 0
);
create table grocery_private.members(
 house uuid not null references grocery_private.houses,
 account uuid not null references auth.users on delete cascade,
 access text not null check(access in ('Owner','Editor','Viewer')),
 primary key(house,account)
);
create unique index one_owner on grocery_private.members(house) where access='Owner';
create table grocery_private.documents(
 house uuid not null references grocery_private.houses,
 id uuid not null, rev bigint not null, doc jsonb not null,
 primary key(house,id),
 check (doc->>'id'=id::text and jsonb_typeof(doc->'fields')='object')
);
create index incremental on grocery_private.documents(house,rev);
create unique index prevent_duplicate_checkout on grocery_private.documents(house,(doc#>>'{fields,list}'))
 where doc->>'kind'='trip' and coalesce(doc#>>'{fields,list}','')<>'';
create unique index monthly_budget on grocery_private.documents(house,(doc#>>'{fields,month}'),(doc#>>'{fields,currency}'))
 where doc->>'kind'='budget' and coalesce(doc#>>'{fields,deleted}','false')='false';
create table grocery_private.invites(
 id uuid primary key default gen_random_uuid(), house uuid not null references grocery_private.houses,
 digest bytea unique not null, access text not null check(access in ('Editor','Viewer')),
 expires timestamptz not null default now()+interval '48 hours'
);
create table grocery_private.applied(
 house uuid references grocery_private.houses, account uuid not null,
 batch uuid not null, rev bigint not null, primary key(house,account,batch)
);
-- No direct client policies. Only authenticated RPCs can read or mutate these tables.
do $$
declare t text;
begin
 foreach t in array array['houses','members','documents','invites','applied'] loop
 execute format('alter table grocery_private.%I enable row level security',t);
 execute format('create policy deny_direct on grocery_private.%I as restrictive for all to public using(false) with check(false)',t);
 end loop;
end $$;

create function public.family(op text,args jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,grocery_private
as $$
declare
 actor uuid:=auth.uid();
 h uuid:=(args->>'house')::uuid;
 target_id uuid:=(args->>'target')::uuid;
 invitation invites%rowtype;
 rights text;
 rev_now bigint;
 prior bigint;
 code text;
 d jsonb;
 k text;
 ident uuid;
 previous jsonb;
 result jsonb;
begin
 if actor is null then raise exception 'Authentication required'; end if;
 if op='mine' then
   select coalesce(jsonb_agg(jsonb_build_object('id',m.house,'name',d.doc#>>'{fields,name}','role',m.access)),'[]') into result
     from members m join documents d on d.house=m.house and d.id=m.house where m.account=actor;
   return jsonb_build_object('houses',result);
 end if;
 if op='delete_account' then
   if exists(select 1 from members where account=actor and access='Owner') then
     return jsonb_build_object('error','Transfer ownership before deleting your account.');
   end if;
   for h in select house from members where account=actor order by house loop
     update houses set revision=revision+1 where id=h returning revision into rev_now;
     update documents set doc=jsonb_set(doc,'{fields,deleted}','true'),rev=rev_now
     where house=h and doc->>'kind'='member' and doc#>>'{fields,account}'=actor::text;
   end loop;
   delete from auth.users where id=actor;
   return '{}'::jsonb;
 end if;
 if op='create' then
   insert into houses(id) values(h) on conflict do nothing;
   if found then insert into members values(h,actor,'Owner'); end if;
 elsif op='join' then
   select * into invitation from invites where digest=sha256(convert_to(args->>'token','UTF8')) and expires>now() for update;
   if not found then raise exception 'Invalid invitation'; end if;
   h:=invitation.house;
   if length(trim(args->>'name')) not between 1 and 120 then raise exception 'Invalid name'; end if;
   update houses set revision=revision+1 where id=h returning revision into rev_now;
   insert into members values(h,actor,invitation.access);
   ident:=gen_random_uuid();
   insert into documents values(h,ident,rev_now,jsonb_build_object('kind','member','id',ident,'fields',
     jsonb_build_object('name',args->>'name','role',invitation.access,'account',actor)));
   delete from invites where id=invitation.id;
   return jsonb_build_object('house',h,'role',invitation.access);
 end if;
 select revision into rev_now from houses where id=h for update;
 select access into rights from members where house=h and account=actor;
 if rights is null then raise exception 'No membership'; end if;
 if op='create' then return jsonb_build_object('role',rights); end if;
 if op='pull' then
   select coalesce(jsonb_agg(doc order by rev,id),'[]') into result from documents
     where house=h and rev>coalesce((args->>'cursor')::bigint,0);
   return jsonb_build_object('cursor',rev_now,'changes',result,'role',rights);
 end if;
 if op='push' then
   select rev into prior from applied where house=h and account=actor and batch=(args->>'batch')::uuid;
   if found then return jsonb_build_object('cursor',prior); end if;
   if rights='Viewer' then raise exception 'Read only'; end if;
   if (args->>'cursor')::bigint is distinct from rev_now then return '{"stale":true}'; end if;
   update houses set revision=revision+1 where id=h returning revision into rev_now;
   for d in select value from jsonb_array_elements(args->'changes') loop
     k:=d->>'kind'; ident:=(d->>'id')::uuid;
     if k is null or k not in ('list','item','category','budget','home','trip','member')
       or (rights='Editor' and k not in ('list','item','trip'))
       or ((k='home')<>(ident=h)) or coalesce(length(trim(d#>>'{fields,name}')),0) not between 1 and 120
       or (k='home' and d#>>'{fields,deleted}'='true')
     then raise exception 'Invalid change'; end if;
     select doc into previous from documents where house=h and id=ident;
     if previous is not null and previous->>'kind'<>k then raise exception 'Record type cannot change'; end if;
     if k='member' and coalesce(d#>>'{fields,account}','')<>'' and d#>>'{fields,deleted}' is distinct from 'true' then
       if not exists(select 1 from members where house=h and account=(d#>>'{fields,account}')::uuid and access=d#>>'{fields,role}') then raise exception 'Role mismatch'; end if;
     end if;
     insert into documents values(h,ident,rev_now,d)
       on conflict(house,id) do update set doc=excluded.doc, rev=excluded.rev;
   end loop;
   if exists(select 1 from documents x cross join lateral (values('list','list'),('member','member'),('cat','category')) as edge(field,kind)
    where x.house=h and x.rev=rev_now and coalesce(x.doc->'fields'->>edge.field,'')<>'' and not exists
    (select 1 from documents y where y.house=h and y.id=(x.doc->'fields'->>edge.field)::uuid and y.doc->>'kind'=edge.kind))
    then raise exception 'Invalid reference'; end if;
   insert into applied values(h,actor,(args->>'batch')::uuid,rev_now);
   return jsonb_build_object('cursor',rev_now);
 end if;
 if op='leave' and rights<>'Owner' then
   target_id:=actor;
 elsif rights<>'Owner' then raise exception 'Owner required'; end if;
 if op='invite' then
   code:=replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
   insert into invites(house,digest,access) values(h,sha256(convert_to(code,'UTF8')),args->>'role');
   return jsonb_build_object('token',code);
 elsif op='pending' then
   select coalesce(jsonb_agg(jsonb_build_object('id',id,'role',access,'expires',expires)),'[]') into result from invites where house=h and expires>now();
   return jsonb_build_object('invites',result);
 elsif op='revoke' then
   delete from invites where id=(args->>'invite')::uuid and house=h;
   return '{}'::jsonb;
 end if;
 if not exists(select 1 from members where house=h and account=target_id and access<>'Owner') then raise exception 'Invalid target'; end if;
 update houses set revision=revision+1 where id=h returning revision into rev_now;
 if op in ('remove','leave') then
   delete from members where house=h and account=target_id;
   update documents set doc=jsonb_set(doc,'{fields,deleted}','true'),rev=rev_now
     where house=h and doc->>'kind'='member' and doc#>>'{fields,account}'=target_id::text;
 elsif op in ('permission','transfer') then
   if op='transfer' then
     update members set access='Editor' where house=h and account=actor;
     update members set access='Owner' where house=h and account=target_id;
   elsif args->>'role' in ('Viewer','Editor') then
     update members set access=args->>'role' where house=h and account=target_id;
   else raise exception 'Invalid role'; end if;
   update documents x set doc=jsonb_set(x.doc,'{fields,role}',to_jsonb(m.access)), rev=rev_now
     from members m where x.house=h and m.house=h and x.doc->>'kind'='member' and x.doc#>>'{fields,account}'=m.account::text;
 else raise exception 'Unknown operation'; end if;
 return '{}'::jsonb;
end $$;
revoke all on function public.family(text,jsonb) from public,anon;
grant execute on function public.family(text,jsonb) to authenticated;
commit;
