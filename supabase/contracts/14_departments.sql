-- Admin-managed department list (2026-12-16), from feedback: `department` has been a free-text
-- column since 11_simplified_signers.sql dropped it from department-manager tracking, and before
-- that (06_signatory_and_custom_msa.sql) it was deliberately left free-text with autocomplete
-- because no fixed department list existed to seed a lookup table. One now exists: admins curate
-- the list on the Settings page, and contributors pick from it on the contract form instead of
-- typing a name freehand -- same shape as contract_types (01_contracts_schema.sql), not a
-- foreign key: `contracts.department` stays the plain text column it already is, so existing
-- values (typed before this list existed) are kept as-is even if they don't match an active entry.
-- Run after 01; safe to re-run.

create table if not exists contract_departments (
  id         uuid primary key default gen_random_uuid(),
  name       text not null unique,
  sort_order int  not null default 100,
  active     boolean not null default true
);

alter table contract_departments enable row level security;
drop policy if exists "contract_departments: read" on contract_departments;
create policy "contract_departments: read" on contract_departments for select
  using (contract_current_role() is not null);
drop policy if exists "contract_departments: admin write" on contract_departments;
create policy "contract_departments: admin write" on contract_departments for all
  using (contract_is_admin()) with check (contract_is_admin());

-- Audited the same way every other reference table is (the generic trigger function from 01;
-- this table didn't exist when 01's fixed audit-trigger loop ran, so it gets its own trigger here).
drop trigger if exists contract_departments_audit on contract_departments;
create trigger contract_departments_audit after insert or update or delete on contract_departments
  for each row execute function contract_audit_trigger();
