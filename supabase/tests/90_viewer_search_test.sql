-- Tests for 12_viewer_search.sql: search the whole profiles table for a named viewer to add to
-- a restricted contract, scoped to people who can edit that contract and to @sil.org addresses.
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

insert into profiles (id, display_name, primary_email) values
  ('00000000-0000-0000-0000-00000000f2a1', 'Owen Owner',  'owen@sil.org'),
  ('00000000-0000-0000-0000-00000000f2a2', 'Vic Viewer',  'vic@sil.org'),
  -- Never referenced by any contract/document/decision/etc., so contract_directory() would never
  -- surface this person -- exactly who the old directory-only picker couldn't offer as a viewer.
  ('00000000-0000-0000-0000-00000000f2a3', 'Priya Unrelated', 'priya@sil.org'),
  -- Shares the license-manager project but isn't SIL staff; must never be suggested here.
  ('00000000-0000-0000-0000-00000000f2a4', 'Outside Vendor', 'outside@example.com');
insert into linked_accounts (supabase_user_id, profile_id, email) values
  ('10000000-0000-0000-0000-00000000f2a1', '00000000-0000-0000-0000-00000000f2a1', 'owen@sil.org'),
  ('10000000-0000-0000-0000-00000000f2a2', '00000000-0000-0000-0000-00000000f2a2', 'vic@sil.org');
insert into contract_roles (profile_id, role) values
  ('00000000-0000-0000-0000-00000000f2a1', 'admin'),
  ('00000000-0000-0000-0000-00000000f2a2', 'viewer');
\set owen '10000000-0000-0000-0000-00000000f2a1'
\set vic  '10000000-0000-0000-0000-00000000f2a2'

insert into contract_counterparties (id, name) values ('00000000-0000-0000-0000-00000000f2c1', 'Acme Ltd');
insert into contracts (id, title, type_id, counterparty_id, owner_id, sensitivity)
values ('00000000-0000-0000-0000-00000000f2d1', 'Restricted one', (select id from contract_types limit 1),
        '00000000-0000-0000-0000-00000000f2c1', '00000000-0000-0000-0000-00000000f2a1', 'restricted');
\set c1 '00000000-0000-0000-0000-00000000f2d1'

select t_eq('finds someone never referenced by any contract (directory would have missed them)',
  t_count(:'owen', format($q$select * from contract_search_viewers(%L, 'priya')$q$, :'c1')), 1);
select t_eq('matches by email too', t_count(:'owen', format($q$select * from contract_search_viewers(%L, 'priya@sil.org')$q$, :'c1')), 1);
select t_eq('excludes a profile outside the @sil.org domain even when the name matches', t_count(:'owen', format($q$select * from contract_search_viewers(%L, 'outside')$q$, :'c1')), 0);
select t_eq('a plain "sil.org" query does not also return the outside address', t_count(:'owen', format($q$select * from contract_search_viewers(%L, 'example.com')$q$, :'c1')), 0);
select t_eq('queries under 2 characters return nothing', t_count(:'owen', format($q$select * from contract_search_viewers(%L, 'p')$q$, :'c1')), 0);
select t_eq('the contract owner (can edit) gets results', t_count(:'owen', format($q$select * from contract_search_viewers(%L, 'owen')$q$, :'c1')), 1);
select t_eq('a viewer with no edit rights on this contract gets nothing, even for a valid query', t_count(:'vic', format($q$select * from contract_search_viewers(%L, 'priya')$q$, :'c1')), 0);

rollback;
