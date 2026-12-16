-- Tests for 13_contract_administrators.sql: administrators are linked profiles, not free text.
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
-- Run a DML statement as the user and require exactly `want` rows affected.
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
-- Run a DML statement as a given user and require it to FAIL.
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
  ('00000000-0000-0000-0000-00000000f3a1', 'Owen Owner',    'owen@sil.org'),
  ('00000000-0000-0000-0000-00000000f3a2', 'Vic Viewer',    'vic@sil.org'),
  ('00000000-0000-0000-0000-00000000f3a3', 'Ada Admin2',    'ada@sil.org');
insert into linked_accounts (supabase_user_id, profile_id, email) values
  ('10000000-0000-0000-0000-00000000f3a1', '00000000-0000-0000-0000-00000000f3a1', 'owen@sil.org'),
  ('10000000-0000-0000-0000-00000000f3a2', '00000000-0000-0000-0000-00000000f3a2', 'vic@sil.org');
insert into contract_roles (profile_id, role) values
  ('00000000-0000-0000-0000-00000000f3a1', 'admin'),
  ('00000000-0000-0000-0000-00000000f3a2', 'viewer');
\set owen '10000000-0000-0000-0000-00000000f3a1'
\set vic  '10000000-0000-0000-0000-00000000f3a2'

insert into contract_counterparties (id, name) values ('00000000-0000-0000-0000-00000000f3c1', 'Acme Ltd');
-- Standard (not restricted) contract: unlike named viewers (contract_access), administrators are
-- useful information regardless of sensitivity, so this must work here too.
insert into contracts (id, title, type_id, counterparty_id, owner_id, sensitivity, administrators)
values ('00000000-0000-0000-0000-00000000f3d1', 'Standard one', (select id from contract_types limit 1),
        '00000000-0000-0000-0000-00000000f3c1', '00000000-0000-0000-0000-00000000f3a1', 'standard', 'legacy free text');
\set c1 '00000000-0000-0000-0000-00000000f3d1'

select t_denied('a viewer cannot add an administrator', :'vic', format(
  $q$insert into contract_administrators (contract_id, profile_id) values (%L, '00000000-0000-0000-0000-00000000f3a3')$q$, :'c1'));
select t_affects('an editor can add an administrator', :'owen', format(
  $q$insert into contract_administrators (contract_id, profile_id) values (%L, '00000000-0000-0000-0000-00000000f3a3')$q$, :'c1'), 1);
select t_affects('a second administrator can be linked too (more than one allowed)', :'owen', format(
  $q$insert into contract_administrators (contract_id, profile_id) values (%L, '00000000-0000-0000-0000-00000000f3a1')$q$, :'c1'), 1);
select t_eq('both administrators are listed', t_count(:'owen', format($q$select * from contract_administrators where contract_id = %L$q$, :'c1')), 2);
select t_eq('a viewer (who can see the contract) can still read the administrator list', t_count(:'vic', format($q$select * from contract_administrators where contract_id = %L$q$, :'c1')), 2);
select t_denied('a viewer cannot remove an administrator', :'vic', format(
  $q$delete from contract_administrators where contract_id = %L and profile_id = '00000000-0000-0000-0000-00000000f3a3'$q$, :'c1'));
select t_affects('an editor can remove an administrator', :'owen', format(
  $q$delete from contract_administrators where contract_id = %L and profile_id = '00000000-0000-0000-0000-00000000f3a3'$q$, :'c1'), 1);
select t_eq('removal leaves the other administrator in place', t_count(:'owen', format($q$select * from contract_administrators where contract_id = %L$q$, :'c1')), 1);
select t_eq('the old free-text column is untouched', (select administrators from contracts where id = :'c1'), 'legacy free text');
select t_eq('linking an administrator is audited', (select count(*)::int from contract_audit_log where entity = 'contract_administrators' and action = 'insert'), 2);
select t_eq('removing an administrator is audited', (select count(*)::int from contract_audit_log where entity = 'contract_administrators' and action = 'delete'), 1);

rollback;
