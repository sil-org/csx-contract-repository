-- ─── DEFAULT ROLE: CONTRIBUTOR, SEEING ONLY THEIR OWN CONTRACTS ─────────────────
-- Run after 01–14; safe to re-run. Changes two functions only (no table changes).
--
-- 1. Anyone with an @sil.org profile and NO row in contract_roles is treated as a
--    contributor, so every signed-in staff member can create contracts. An explicit
--    contract_roles row still wins (viewer / auditor / admin / contributor), and
--    deleting a row now means "back to the default", not "no access".
--    The @sil.org condition matters: this project is shared with license-manager,
--    which holds profiles (and Google sign-ins) outside that domain — those people
--    must not get contract access just by existing. Grant them a role explicitly.
--
-- 2. A contributor sees only contracts they own, back up, or were named on
--    (contract_access). Previously a contributor, like a viewer, could read every
--    Standard contract. Now only the Viewer role (plus admin/auditor) reads Standard
--    contracts they have no direct link to.
--
-- Everything that checks "has any contract role" (contract_current_role() is not null:
-- types, settings, directory, ...) now passes for default contributors; admin-only
-- checks are unaffected.

create or replace function contract_role_of(p_profile uuid)
returns contract_role language sql stable security definer set search_path = public as $$
  select coalesce(
    (select r.role from contract_roles r where r.profile_id = p_profile),
    (select 'contributor'::contract_role from profiles p
      where p.id = p_profile and p.primary_email ilike '%@sil.org'))
$$;

create or replace function contract_can_view_as(p_profile uuid, p_contract uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_profile is not null and exists (
    select 1 from contracts c
    where c.id = p_contract and (
      contract_role_of(p_profile) in ('admin', 'auditor')
      or c.owner_id = p_profile
      or c.backup_owner_id = p_profile
      or (c.sensitivity = 'standard' and contract_role_of(p_profile) = 'viewer')
      or exists (select 1 from contract_access a where a.contract_id = c.id and a.profile_id = p_profile)
    )
  )
$$;
