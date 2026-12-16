-- "Administrator(s)" used to be free text (a name, an email, or both, with no link to a real
-- account) -- link each administrator to an actual SIL staff profile instead, the same as
-- Signatory history (09) and named viewers (12) already do. Reuses contract_search_viewers()
-- (12_viewer_search.sql) to find one: @sil.org accounts only, scoped to people who can edit this
-- contract -- exactly the search this needs too, so no new search function.
--
-- The old `administrators` text column is left in place (existing values kept, nothing dropped),
-- but the app no longer writes to it -- the contract page shows it as a one-time fallback note
-- until someone replaces it with the real linked account(s).
-- Run after 01 and 12; safe to re-run.

create table if not exists contract_administrators (
  contract_id uuid not null references contracts(id) on delete cascade,
  profile_id  uuid not null references profiles(id) on delete cascade,
  added_by    uuid references profiles(id),
  added_at    timestamptz not null default now(),
  primary key (contract_id, profile_id)
);

alter table contract_administrators enable row level security;
drop policy if exists "contract_administrators: view" on contract_administrators;
create policy "contract_administrators: view" on contract_administrators for select
  using (contract_can_view(contract_id));
drop policy if exists "contract_administrators: edit" on contract_administrators;
create policy "contract_administrators: edit" on contract_administrators for all
  using (contract_can_edit(contract_id)) with check (contract_can_edit(contract_id));

-- Audited the same way every other contract child table is (the generic trigger function from 01;
-- this table didn't exist when 01's fixed audit-trigger loop ran, so it gets its own trigger here).
drop trigger if exists contract_administrators_audit on contract_administrators;
create trigger contract_administrators_audit after insert or update or delete on contract_administrators
  for each row execute function contract_audit_trigger();
