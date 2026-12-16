-- Lets anyone who can edit a contract search the full profiles table for a person to add as a
-- named viewer (contract_access) -- not just people contract_directory() already knows about
-- (owners, document uploaders, decision-makers, etc.), which was all the "Access" picker on the
-- contract page could previously offer. Run after 01; safe to re-run.
--
-- Scoped to @sil.org addresses only: this picker is for adding SIL staff as a named viewer of a
-- restricted contract, not for browsing the whole shared profiles table (which also holds
-- license-manager profiles outside sil.org).
create or replace function contract_search_viewers(p_contract uuid, p_query text, p_limit int default 10)
returns table (profile_id uuid, display_name text, primary_email text)
language sql stable security definer set search_path = public as $$
  with q as (
    select '%' || replace(replace(replace(btrim(coalesce(p_query, '')), '\', '\\'), '%', '\%'), '_', '\_') || '%' as pat,
           length(btrim(coalesce(p_query, ''))) as len
  )
  select p.id, p.display_name, p.primary_email
  from profiles p, q
  where contract_can_edit(p_contract)
    and q.len >= 2
    and p.primary_email ilike '%@sil.org'
    and (p.display_name ilike q.pat escape '\' or p.primary_email ilike q.pat escape '\')
  order by p.display_name, p.primary_email
  limit least(greatest(coalesce(p_limit, 10), 1), 25)
$$;
