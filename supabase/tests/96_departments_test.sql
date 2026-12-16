-- Tests for 14_departments.sql: admin-managed department list, same shape as contract_types.
begin;

create function t_eq(label text, got anyelement, want anyelement) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception 'FAIL [%]: got %, want %', label, got, want; end if;
  raise notice 'ok   %', label;
end $$;
create function t_count(uid uuid, q text) returns int language plpgsql as $$
declare n int;
begin
  perform set_config('request.jwt.claim.sub', uid::text, true);
  execute 'set local role authenticated';
  execute 'select count(*)::int from (' || q || ') s' into n;
  execute 'reset role';
  return n;
end $$;
create function t_affects(label text, uid uuid, stmt text, want int) returns void language plpgsql as $$
declare n bigint;
begin
  perform set_config('request.jwt.claim.sub', uid::text, true);
  execute 'set local role authenticated';
  execute stmt; get diagnostics n = row_count;
  execute 'reset role';
  if n <> want then raise exception 'FAIL [%]: % row(s) affected, want %', label, n, want; end if;
  raise notice 'ok   %', label;
end $$;
create function t_denied(label text, uid uuid, stmt text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', uid::text, true);
  execute 'set local role authenticated';
  begin
    execute stmt;
    execute 'reset role';
    raise exception 'FAIL [%]: statement was allowed', label;
  exception
    when raise_exception then
      execute 'reset role';
      if sqlerrm like 'FAIL [[]%' then raise; end if;
      raise notice 'ok   % (denied)', label;
    when insufficient_privilege or others then
      execute 'reset role';
      raise notice 'ok   % (denied: %)', label, left(sqlerrm, 60);
  end;
end $$;

insert into profiles (id, display_name, primary_email) values
  ('00000000-0000-0000-0000-00000000f4a1', 'Ada Admin',  'ada4@sil.org'),
  ('00000000-0000-0000-0000-00000000f4a2', 'Vic Viewer', 'vic4@sil.org');
insert into linked_accounts (supabase_user_id, profile_id, email) values
  ('10000000-0000-0000-0000-00000000f4a1', '00000000-0000-0000-0000-00000000f4a1', 'ada4@sil.org'),
  ('10000000-0000-0000-0000-00000000f4a2', '00000000-0000-0000-0000-00000000f4a2', 'vic4@sil.org');
insert into contract_roles (profile_id, role) values
  ('00000000-0000-0000-0000-00000000f4a1', 'admin'),
  ('00000000-0000-0000-0000-00000000f4a2', 'viewer');
\set ada '10000000-0000-0000-0000-00000000f4a1'
\set vic '10000000-0000-0000-0000-00000000f4a2'

select t_denied('a viewer cannot add a department', :'vic',
  $q$insert into contract_departments (name) values ('Shadow IT')$q$);
select t_affects('an admin can add a department', :'ada',
  $q$insert into contract_departments (name, sort_order) values ('Finance', 10)$q$, 1);
select t_eq('a viewer can read the department list', t_count(:'vic', $q$select * from contract_departments where name = 'Finance'$q$), 1);
select t_denied('a viewer cannot retire a department', :'vic',
  $q$update contract_departments set active = false where name = 'Finance'$q$);
select t_affects('an admin can retire a department', :'ada',
  $q$update contract_departments set active = false where name = 'Finance'$q$, 1);
select t_eq('retiring keeps the row (not deleted)', t_count(:'ada', $q$select * from contract_departments where name = 'Finance' and active = false$q$), 1);
select t_denied('duplicate department names are rejected', :'ada',
  $q$insert into contract_departments (name) values ('Finance')$q$);
select t_eq('adding a department is audited', (select count(*)::int from contract_audit_log where entity = 'contract_departments' and action = 'insert'), 1);
select t_eq('retiring a department is audited', (select count(*)::int from contract_audit_log where entity = 'contract_departments' and action = 'update'), 1);

rollback;
