// Local PostgreSQL/WASM security and calculation tests. Never connects to a server.
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {fileURLToPath, pathToFileURL} from 'node:url';
import path from 'node:path';

const modulePath = process.env.TRIPMATE_PGLITE_MODULE;
const {PGlite} = await import(modulePath ? pathToFileURL(modulePath).href : '@electric-sql/pglite');
const directory = path.dirname(fileURLToPath(import.meta.url));
const db = new PGlite();
const ids = {
  owner: '10000000-0000-4000-8000-000000000001',
  member: '10000000-0000-4000-8000-000000000002',
  outsider: '10000000-0000-4000-8000-000000000003',
  unconfirmed: '10000000-0000-4000-8000-000000000004',
  second: '10000000-0000-4000-8000-000000000005',
};
let passed = 0;
const query = (sql, params = []) => db.query(sql, params);
const value = async (sql, params = []) => (await query(sql, params)).rows[0].value;
async function user(name) {
  await db.exec('reset role');
  await query("select set_config('request.jwt.claim.sub',$1,false)", [ids[name] ?? '']);
  await db.exec(name === 'anonymous' ? 'set role anon' : 'set role authenticated');
}
async function privileged() { await db.exec('reset role'); }
async function rejected(sql, params, expected) {
  await db.exec('savepoint expected_failure');
  try {
    await query(sql, params);
  } catch (error) {
    await db.exec('rollback to savepoint expected_failure; release savepoint expected_failure');
    assert.match(`${error.code}: ${error.message}`, expected);
    return;
  }
  await db.exec('release savepoint expected_failure');
  throw new Error(`Expected rejection ${expected}: ${sql}`);
}
async function test(name, body) {
  await db.exec('savepoint test_case');
  try {
    await body();
    await db.exec('release savepoint test_case');
    passed++;
    console.log(`PASS ${passed}: ${name}`);
  } catch (error) {
    await db.exec('rollback to savepoint test_case; release savepoint test_case');
    throw new Error(`FAIL: ${name}`, {cause:error});
  }
}
const snapshot = () => value('select public.tm_load() as value');
const save = (doc, rev) => value('select public.tm_save_trip($1,$2::jsonb,$3) as value', [doc.id, JSON.stringify(doc),rev]);
const clone = value => structuredClone(value);
const base = {
  id:'qa_trip',title:'Hunza test trip',
  destination:{name:'Hunza',region:'Gilgit-Baltistan',category:'Valley',asset:'hunza',lat:36.3167,lng:74.65,description:'Local SQL fixture.'},
  start:'2026-12-20',end:'2026-12-23',budget:100000,group:true,purpose:'Leisure',
  activities:[],tasks:[],expenses:[],
};
const sharedExpense = {
  id:'expense_1',title:'Dinner',category:'Food',amount:101,payer:ids.owner,
  participants:[ids.owner,ids.member],date:'2026-12-20T10:00:00.000Z',personal:false,
};
let trip = clone(base), revision=1, invite;

try {
  await db.exec(`
    create role anon nologin; create role authenticated nologin;
    create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as
    $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema auth,public to authenticated,anon;
    grant execute on function auth.uid() to authenticated,anon;
    create publication supabase_realtime;
  `);
  const migration = await readFile(path.join(directory,'../migrations/202612130001_tripmate.sql'),'utf8');
  await db.exec(migration);
  await db.exec(migration); // A repeated installation preserves data and privileges.
  console.log('Migration applied twice successfully.');
  console.log((await query('select version() as version')).rows[0].version);
  await db.exec('begin');
  for (const [name,id] of Object.entries(ids)) {
    await query('insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values ($1,$2,$3,$4::jsonb)',[
      id,`${name}@example.test`,name==='unconfirmed'?null:'2026-12-01T00:00:00Z',JSON.stringify({full_name:`Fixture ${name}`}),
    ]);
  }

  await test('Published realtime tables exclude personal records and account-ID primary keys', async () => {
    const names=(await query("select tablename from pg_publication_tables where pubname='supabase_realtime' order by tablename")).rows.map(r=>r.tablename);
    assert.deepEqual(names,['tm_activity_log','tm_invitations','tm_settlements','tm_trips']);
    const functions=(await query("select p.proname,p.prosecdef,p.proconfig from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'tm_%'")).rows;
    assert.equal(functions.length,13);
    assert(functions.every(f=>f.prosecdef && f.proconfig.includes('search_path=""')));
  });

  await test('Anonymous callers cannot execute RPCs or read application rows', async () => {
    await user('anonymous');
    await rejected('select public.tm_load()',[],/42501/);
    await rejected('select * from public.tm_trips',[],/42501/);
  });
  await test('Unconfirmed or absent accounts cannot call authenticated RPCs', async () => {
    await user('unconfirmed'); await rejected('select public.tm_load()',[],/TM_AUTH_REQUIRED/);
    await user('missing'); await rejected('select public.tm_load()',[],/TM_AUTH_REQUIRED/);
  });
  await test('Owner creates a trip; member identities are server-owned', async () => {
    await user('owner'); assert.equal((await save(trip,0)).revision,1);
    const s=await snapshot(); assert.equal(s.trips.length,1);
    assert.equal(s.trips[0].owner_id,ids.owner); assert.equal(s.trips[0].members.length,1);
    assert.equal(s.trips[0].members[0].role,'owner');
    assert.deepEqual(s.trips[0].private_document,{expenses:[],reminders:[]});
    assert.equal(s.preferences.revision,0);
  });
  await test('Creation retry is idempotent and cannot claim an existing trip', async () => {
    assert.equal((await save(trip,0)).revision,1);
    await user('outsider');
    await rejected('select public.tm_save_trip($1,$2::jsonb,0)',[trip.id,JSON.stringify(trip)],/TM_NOT_MEMBER/);
    assert.equal((await snapshot()).trips.length,0);
  });
  await test('Owner cannot bypass RPCs to mutate tables or forge activity events', async () => {
    await user('owner');
    await rejected("update public.tm_trips set revision=999 where id='qa_trip'",[],/42501/);
    await rejected("delete from public.tm_members where trip_id='qa_trip'",[],/42501/);
    await rejected("insert into public.tm_activity_log(trip_id,event) values('qa_trip','forged')",[],/42501/);
    await rejected("select tripmate_private.log_event('qa_trip','forged')",[],/42501/);
  });
  await test('Shared payload rejects client membership, personal records and malformed IDs', async () => {
    for(const extra of [{members:[]},{reminders:[]},{owner_id:ids.outsider},{private_document:{}}]) {
      await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,JSON.stringify({...trip,...extra}),revision],/TM_INVALID_TRIP/);
    }
    await rejected('select public.tm_save_trip(null,$1::jsonb,0)',[JSON.stringify(trip)],/TM_INVALID_TRIP/);
  });
  await test('Invitation is visible only to its recipient and trip owner', async () => {
    invite=await value("select public.tm_invite_member('qa_trip',' MEMBER@example.test ') as value");
    assert.equal(invite.email,'member@example.test');
    await user('outsider'); assert.equal((await snapshot()).invitations.length,0);
    assert.equal((await query('select * from public.tm_invitations')).rows.length,0);
    await rejected('select public.tm_accept_invite($1)',[invite.id],/TM_INVITATION_NOT_FOUND/);
    await user('member'); assert.equal((await snapshot()).invitations.length,1);
    assert.equal((await snapshot()).trips.length,0);
    await rejected("select public.tm_invite_member('qa_trip','other@example.test')",[],/TM_OWNER_REQUIRED/);
  });
  await test('Accept adds a real member and invalidates earlier trip revisions', async () => {
    await value('select public.tm_accept_invite($1) as value',[invite.id]);
    assert.equal((await snapshot()).trips[0].members.length,2);
    revision=(await snapshot()).trips[0].revision; assert.equal(revision,2);
    await value('select public.tm_accept_invite($1) as value',[invite.id]);
    assert.equal((await snapshot()).trips[0].revision,revision);
    assert.equal((await snapshot()).trips[0].invitations.length,0);
  });
  await test('Member can update itinerary; Pakistan midnight events retain correct trip day', async () => {
    trip.activities=[{id:'midnight',title:'Leave for Hunza',date:'2026-12-19T19:30:00Z',place:'Home',notes:'',done:false}];
    trip.tasks=[{id:'passport',title:'Pack documents',assignee:ids.member,done:false}];
    revision=(await save(trip,revision)).revision; assert.equal(revision,3);
    const invalid=clone(trip); invalid.activities[0].date='2026-12-19T18:59:00Z';
    await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,JSON.stringify(invalid),revision],/TM_INVALID_ACTIVITY/);
  });
  await test('Stale changed documents conflict; same-document retry returns saved revision', async () => {
    await user('owner');
    await rejected('select public.tm_save_trip($1,$2::jsonb,1)',[trip.id,JSON.stringify({...trip,title:'Stale'})],/TM_CONFLICT/);
    assert.equal((await save(trip,1)).revision,revision);
    assert.equal((await snapshot()).trips[0].document.title,base.title);
  });
  await test('Trip members edit shared work but only the owner changes trip settings', async () => {
    await user('member');
    await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,JSON.stringify({...trip,budget:999}),revision],/TM_OWNER_REQUIRED/);
    await user('owner');
  });
  await test('Fractional, zero, negative, duplicate and nonmember shared expenses are rejected', async () => {
    const invalids=[{amount:0},{amount:-1},{amount:1.5},{participants:[ids.owner,ids.owner]},
      {participants:[ids.outsider]},{payer:ids.outsider},{personal:true},{participants:[]},
      {participants:'not-an-array'},{amount:'100'},{amount:9000000000001}];
    for (const change of invalids) {
      const bad={...trip,expenses:[{...sharedExpense,...change}]};
      await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,JSON.stringify(bad),revision],/TM_INVALID_EXPENSE/);
    }
    const numericJson=JSON.stringify({...trip,expenses:[sharedExpense]}).replace('"amount":101','"amount":101.0');
    await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,numericJson,revision],/TM_INVALID_EXPENSE/);
  });
  await test('Integer paisa remainder is allocated in participant order', async () => {
    trip.expenses=[sharedExpense]; revision=(await save(trip,revision)).revision;
    await privileged();
    assert.equal(await value("select tripmate_private.member_net('qa_trip',$1) as value",[ids.owner]),50);
    assert.equal(await value("select tripmate_private.member_net('qa_trip',$1) as value",[ids.member]),-50);
  });
  await test('Private expenses and reminders stay private in both RPC and direct SELECT', async () => {
    await user('owner');
    const doc={expenses:[{...sharedExpense,id:'personal_1',title:'Private medicine',personal:true,participants:[ids.owner]}],
      reminders:[{id:'reminder_1',title:'Private reminder',kind:'activity',when:null,location:null,radius:500,activityId:'midnight',minutesBefore:30,done:false}]};
    assert.equal((await value("select public.tm_save_private('qa_trip',$1::jsonb,0) as value",[JSON.stringify(doc)])).revision,1);
    assert.equal((await snapshot()).trips[0].private_document.expenses[0].title,'Private medicine');
    await user('member'); const s=await snapshot();
    assert.deepEqual(s.trips[0].private_document,{expenses:[],reminders:[]});
    assert.equal((await query('select * from public.tm_private_data')).rows.length,0);
    assert(!JSON.stringify(s).includes('Private medicine'));
    assert(!JSON.stringify(s).includes('Private reminder'));
    await rejected("select public.tm_save_private('qa_trip',$1::jsonb,0)",[JSON.stringify(doc)],/TM_INVALID_EXPENSE/);
  });
  await test('Private documents use independent revisions and safely retry a timed-out save', async () => {
    await user('owner');
    const original=(await snapshot()).trips[0].private_document;
    const edited=clone(original); edited.reminders[0].done=true;
    assert.equal((await value("select public.tm_save_private('qa_trip',$1::jsonb,1) as value",[JSON.stringify(edited)])).revision,2);
    assert.equal((await value("select public.tm_save_private('qa_trip',$1::jsonb,1) as value",[JSON.stringify(edited)])).revision,2);
    await rejected("select public.tm_save_private('qa_trip',$1::jsonb,1)",[JSON.stringify(original)],/TM_CONFLICT/);
    assert.equal((await snapshot()).trips[0].revision,revision);
  });
  await test('Removed shared activity does not block existing private records; new invalid reminder is rejected', async () => {
    await user('member'); trip.activities=[];
    revision=(await save(trip,revision)).revision;
    await user('owner');
    const doc=(await snapshot()).trips[0].private_document;
    doc.expenses[0].amount=200;
    assert.equal((await value("select public.tm_save_private('qa_trip',$1::jsonb,2) as value",[JSON.stringify(doc)])).revision,3);
    const invalid=clone(doc); invalid.reminders.push({...doc.reminders[0],id:'new_invalid'});
    await rejected("select public.tm_save_private('qa_trip',$1::jsonb,3)",[JSON.stringify(invalid)],/TM_INVALID_REMINDER/);
  });
  await test('Preferences are isolated per account with revision conflict detection', async () => {
    const doc={favorites:['hunza'],hiddenDestinations:[],darkMode:true};
    assert.equal((await value('select public.tm_save_preferences($1::jsonb,0) as value',[JSON.stringify(doc)])).revision,1);
    const edited={...doc,favorites:['hunza','skardu']};
    assert.equal((await value('select public.tm_save_preferences($1::jsonb,1) as value',[JSON.stringify(edited)])).revision,2);
    assert.equal((await value('select public.tm_save_preferences($1::jsonb,1) as value',[JSON.stringify(edited)])).revision,2);
    await rejected('select public.tm_save_preferences($1::jsonb,1)',[JSON.stringify(doc)],/TM_CONFLICT/);
    await user('member'); assert.equal((await snapshot()).preferences.revision,0);
    assert.equal((await query('select * from public.tm_preferences')).rows.length,0);
  });
  await test('Outsider RLS hides every shared and private table', async () => {
    await user('outsider');
    for(const table of ['tm_trips','tm_members','tm_private_data','tm_preferences','tm_invitations','tm_settlements','tm_activity_log']) {
      assert.equal((await query(`select * from public.${table}`)).rows.length,0,table);
    }
    await rejected("select public.tm_save_private('qa_trip','{\"expenses\":[],\"reminders\":[]}',0)",[],/TM_NOT_MEMBER/);
  });
  await test('Members cannot delete a trip, invite, remove others, or remove the owner', async () => {
    await user('member');
    await rejected("select public.tm_delete_trip('qa_trip',$1)",[revision],/TM_OWNER_REQUIRED/);
    await rejected("select public.tm_invite_member('qa_trip','outsider@example.test')",[],/TM_OWNER_REQUIRED/);
    await rejected("select public.tm_remove_member('qa_trip',$1)",[ids.owner],/TM_OWNER_REQUIRED/);
    await user('owner'); await rejected("select public.tm_remove_member('qa_trip',$1)",[ids.owner],/TM_CANNOT_REMOVE_OWNER/);
    await rejected("select public.tm_remove_member('qa_trip',$1)",[ids.member],/TM_MEMBER_HAS_RECORDS/);
  });
  await test('Pending settlement does not change balances; sender cannot confirm', async () => {
    await user('member');
    const s=await value("select public.tm_record_settlement('qa_trip','settlement_1',$1,$2,20,'Cash') as value",[ids.member,ids.owner]);
    assert.equal(s.status,'pending');
    await rejected("select public.tm_confirm_settlement('settlement_1')",[],/TM_RECIPIENT_REQUIRED/);
    await privileged(); assert.equal(await value("select tripmate_private.member_net('qa_trip',$1) as value",[ids.member]),-50);
  });
  await test('Only recipient confirmation applies a settlement and duplicate confirmation is harmless', async () => {
    await user('owner'); await query("select public.tm_confirm_settlement('settlement_1')");
    await query("select public.tm_confirm_settlement('settlement_1')");
    await privileged(); assert.equal(await value("select tripmate_private.member_net('qa_trip',$1) as value",[ids.member]),-30);
    assert.equal(await value("select tripmate_private.member_net('qa_trip',$1) as value",[ids.owner]),30);
  });
  await test('Settlement rejects outsider, nonmember, zero, self-transfer and overpayment', async () => {
    await user('outsider');
    await rejected("select public.tm_record_settlement('qa_trip','bad_outside',$1,$2,1,'')",[ids.member,ids.owner],/TM_NOT_MEMBER/);
    await user('owner');
    for(const [from,to,amount,code] of [[ids.member,ids.owner,31,'TM_BALANCE_CHANGED'],[ids.member,ids.owner,0,'TM_INVALID_SETTLEMENT'],[ids.owner,ids.owner,1,'TM_INVALID_SETTLEMENT'],[ids.outsider,ids.owner,1,'TM_INVALID_SETTLEMENT']]) {
      await rejected("select public.tm_record_settlement('qa_trip','bad_record',$1,$2,$3,'')",[from,to,amount],new RegExp(code));
    }
  });
  await test('Receiver can record money received; stale pending confirmation rechecks the balance', async () => {
    await user('member'); await query("select public.tm_record_settlement('qa_trip','pending_stale',$1,$2,30,'')",[ids.member,ids.owner]);
    await user('owner'); const s=await value("select public.tm_record_settlement('qa_trip','received_1',$1,$2,20,'Received') as value",[ids.member,ids.owner]);
    assert.equal(s.status,'confirmed'); assert.equal(s.confirmed_by,ids.owner);
    await rejected("select public.tm_confirm_settlement('pending_stale')",[],/TM_BALANCE_CHANGED/);
    await query("select public.tm_reject_settlement('pending_stale')");
    const same=await value("select public.tm_record_settlement('qa_trip','received_1',$1,$2,20,'Received') as value",[ids.member,ids.owner]);
    assert.equal(same.id,'received_1');
    await privileged(); assert.equal(await value("select tripmate_private.member_net('qa_trip',$1) as value",[ids.member]),-10);
  });
  await test('Confirmed transfers lock historical expenses; new expenses can still change', async () => {
    await user('owner');
    const settlements=(await snapshot()).trips[0].settlements;
    assert(settlements.filter(s=>s.status==='confirmed').every(s=>s.expense_ids.includes('expense_1')));
    const edited=clone(trip); edited.expenses[0].amount=201;
    await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,JSON.stringify(edited),revision],/TM_SETTLED_EXPENSE_LOCKED/);
    await rejected('select public.tm_save_trip($1,$2::jsonb,$3)',[trip.id,JSON.stringify({...trip,expenses:[]}),revision],/TM_SETTLED_EXPENSE_LOCKED/);
    trip.expenses.push({...sharedExpense,id:'new_unsettled',amount:10});
    revision=(await save(trip,revision)).revision;
    trip.expenses[1].amount=20;
    revision=(await save(trip,revision)).revision;
    assert.equal((await snapshot()).trips[0].document.expenses[1].amount,20);
  });
  await test('Invitations can be declined or revoked without granting access', async () => {
    await user('owner'); let i=await value("select public.tm_invite_member('qa_trip','outsider@example.test') as value");
    await user('outsider'); await query('select public.tm_decline_invite($1)',[i.id]);
    assert.equal((await snapshot()).trips.length,0);
    await rejected('select public.tm_accept_invite($1)',[i.id],/TM_INVITATION_EXPIRED/);
    await user('owner'); i=await value("select public.tm_invite_member('qa_trip','outsider@example.test') as value");
    await query('select public.tm_revoke_invite($1)',[i.id]);
    await user('outsider'); await rejected('select public.tm_accept_invite($1)',[i.id],/TM_INVITATION_EXPIRED/);
  });
  await test('Unreferenced member removal revokes shared and private access', async () => {
    await user('owner'); const i=await value("select public.tm_invite_member('qa_trip','second@example.test') as value");
    await user('second'); await query('select public.tm_accept_invite($1)',[i.id]);
    await query("select public.tm_save_private('qa_trip','{\"expenses\":[],\"reminders\":[]}',0)");
    await user('owner'); await query("select public.tm_remove_member('qa_trip',$1)",[ids.second]);
    revision=(await snapshot()).trips[0].revision;
    await user('second'); assert.equal((await snapshot()).trips.length,0);
    assert.equal((await query('select * from public.tm_private_data')).rows.length,0);
  });
  await test('Server-written audit excludes email addresses and private record contents', async () => {
    await user('owner'); const activity=(await snapshot()).trips[0].activity;
    assert(activity.some(a=>a.event==='settlement_confirmed'));
    assert(activity.every(a=>a.actor_id));
    assert(!JSON.stringify(activity).includes('@example.test'));
    assert(!JSON.stringify(activity).includes('Private'));
    assert(activity.length<=50);
  });
  await test('Owner deletion checks the revision and cascades only this trip', async () => {
    await rejected("select public.tm_delete_trip('qa_trip',1)",[],/TM_CONFLICT/);
    await query("select public.tm_delete_trip('qa_trip',$1)",[revision]);
    await query("select public.tm_delete_trip('qa_trip',$1)",[revision]);
    assert.equal((await snapshot()).trips.length,0);
    await privileged();
    for (const table of ['tm_trips','tm_members','tm_private_data','tm_settlements','tm_invitations','tm_activity_log']) {
      assert.equal((await query(`select * from public.${table}`)).rows.length,0,table);
    }
    assert.equal((await query('select * from auth.users')).rows.length,5);
    assert.equal((await query('select * from public.tm_preferences')).rows.length,1);
  });
  await privileged();
  await db.exec('rollback');
  assert.equal((await query('select * from auth.users')).rows.length,0);
  console.log(`\n${passed} database test groups passed. All fixtures rolled back. No hosted services contacted.`);
  const smoke = await readFile(path.join(directory,'hosted_smoke.sql'),'utf8');
  const smokeResults = await db.exec(smoke);
  const summary = smokeResults.flatMap(result => result.rows).find(row => row.result);
  assert(summary?.result?.startsWith('PASS: '));
  console.log(`Portable SQL smoke script also passed locally: ${summary.result}`);
  assert.equal((await query('select * from auth.users')).rows.length,0);
} catch(error) {
  console.error(error);
  process.exitCode=1;
} finally {
  await db.close();
}
