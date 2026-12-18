// Run against disposable, in-memory PostgreSQL with a minimal stand-in for Supabase Auth.
import fs from 'node:fs';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { randomUUID } from 'node:crypto';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');
const db = new PGlite();
const [owner, guest, outsider, hid, target] = Array.from({length: 5}, () => randomUUID());
try {
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql as $$ select current_setting('mock.actor')::uuid $$;
    insert into auth.users values ('${owner}'),('${guest}'),('${outsider}');
  `);
  await db.exec(fs.readFileSync(new URL('./migrations/001_family.sql', import.meta.url), 'utf8'));
  async function call(user, action, data = {}) {
    await db.query("select set_config('mock.actor', $1, false)", [user]);
    return (await db.query('select public.family($1::jsonb) as result', [JSON.stringify({hid, action, ...data})])).rows[0].result;
  }
  assert.equal((await call(owner, 'create')).role, 'Owner');
  await assert.rejects(call(outsider,'pull'), /membership_required/);
  const batch = [{op:randomUUID(), entity:'lists', target, body:{id:target,hid,name:'Market'}}];
  const first = await call(owner, 'push', {cursor:0, batch});
  assert.equal(first.changes.length, 1);
  assert.equal((await call(owner, 'push', {cursor:0, batch})).cursor,first.cursor);
  await assert.rejects(call(owner,'push',{cursor:0,batch:[{...batch[0],op:randomUUID()}]}), /revision_conflict/);
  const invited = await call(owner, 'invite', {role:'Viewer'});
  const joined = await call(guest, 'join', {token:invited.token, name:'Sam'});
  assert.equal(joined.role,'Viewer');
  await assert.rejects(call(outsider,'join',{token:invited.token,name:'Sam'}), /invalid_or_expired/);
  await assert.rejects(call(guest,'push',{cursor:joined.cursor,batch}), /read_only/);
  await assert.rejects(call(guest,'invite',{role:'Editor'}), /owner_required/);
  await call(owner,'role',{account:guest,role:'Editor'});
  const delta = await call(guest,'pull',{cursor:joined.cursor});
  assert.equal(delta.role,'Editor');
  assert.equal(delta.changes.length,1);
  await assert.rejects(call(guest,'push',{cursor:delta.cursor,batch:[{...batch[0],entity:'budgets'}]}),/forbidden/);
  await call(owner,'transfer',{account:guest});
  assert.equal((await call(guest,'pull')).role,'Owner');
  await call(guest,'remove',{account:owner});
  await assert.rejects(call(owner,'pull'), /membership_required/);
  console.log('Passed migration, isolation, idempotency, stale revision, invitation, roles, transfer and revocation checks');
} finally {
  await db.close();
}
