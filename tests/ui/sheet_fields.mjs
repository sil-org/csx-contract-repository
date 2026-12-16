import { chromium } from 'playwright-core'
const BASE = process.env.BASE_URL || 'http://localhost:5199', SB = 'http://localhost:54321'
const ME = '00000000-0000-0000-0000-0000000000a1', C1 = '00000000-0000-0000-0000-0000000000c1', T1 = '00000000-0000-0000-0000-0000000000f1', CP = '00000000-0000-0000-0000-0000000000b1'
const fw = {
  id: C1, title: 'Freshworks CRM', system_name: 'Freshworks CRM (Customer Relationship Management)', type_id: T1, counterparty_id: CP, owner_id: ME, backup_owner_id: null,
  department: 'GRO', department_manager: 'Roy Eyre', status: 'active', effective_date: '2025-11-10', signed_date: '2025-11-10', expiration_date: '2026-11-10', evergreen: false,
  sensitivity: 'standard', tags: ['core-operational'], notes: 'https://drive.google.com/open?id=17jQN', renewal_type: 'automatic', renewal_term: '12 months',
  notice_period_days: 60, notice_terms: '60 days', notice_deadline: '2026-09-11', termination_for_convenience: null, termination_notice_days: null,
  value_amount: null, currency: 'USD', payment_terms: null, billing_frequency: null, budget_code: null, annual_amount: 35000, annual_amount_note: 'quoted as $35k',
  mission_justification: 'As a non profit, our donors are critical to our mission.', initial_contract_date: '2020-11-06', signatory_name: 'Sheryl Howe', signatory_email: 'sheryl.howe@freshworks.example', contract_length_years: 1, last_renewal_date: '2025-11-10',
  administrators: 'crm-admin@sil.org', corporate_license: true, sign_on_methods: ['google'], pricing_info: 'See most recent pricing', vendor_contact_note: 'Do not contact the vendor without speaking to the department manager.',
  amends_id: null, superseded_by_id: null, details: {}, provisions: {}, reminders_enabled: true,
  type: { id: T1, name: 'Software subscription / system', form_kind: 'vendor' }, counterparty: { id: CP, name: 'Freshworks' } }
const writes = []
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined, args: ['--no-sandbox'] })
async function open(path) {
  const ctx = await browser.newContext({ viewport: { width: 1100, height: 900 } }); const page = await ctx.newPage()
  const errors = []; page.on('pageerror', e => errors.push(e.message)); page.on('console', m => { if (m.type() === 'error') errors.push(m.text().slice(0, 200)) })
  await ctx.route(/fonts\.(googleapis|gstatic)\.com/, r => r.fulfill({ status: 200, contentType: 'text/css', body: '' }))
  await ctx.route(`${SB}/**`, async rt => {
    const req = rt.request(), url = new URL(req.url()), p = url.pathname, name = p.split('/').pop()
    const json = (b, s = 200) => rt.fulfill({ status: s, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' }, body: JSON.stringify(b) })
    if (req.method() === 'OPTIONS') return rt.fulfill({ status: 204, headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': '*' } })
    const obj = (req.headers()['accept'] || '').includes('pgrst.object')
    if (name === 'resolve_profile') return json(ME)
    if (name === 'contract_my_role') return json('admin')
    if (name === 'contract_directory') return json([{ id: ME, display_name: 'Test Admin', primary_email: 'admin@sil.org' }])
    if (req.method() !== 'GET' && p.includes('/rest/v1/contracts')) { writes.push({ method: req.method(), body: JSON.parse(req.postData()) }); return json({ id: C1 }, 201) }
    if (name === 'contracts') { const id = url.searchParams.get('id'); const rows = id ? [fw] : [fw]; return obj ? json(rows[0]) : json(rows) }
    if (name === 'contract_types') return json([{ id: T1, name: 'Software subscription / system', form_kind: 'vendor', sort_order: 25, active: true }])
    if (name === 'contract_departments') return json([{ id: 'dep1', name: 'GRO', sort_order: 10, active: true }, { id: 'dep2', name: 'IT', sort_order: 20, active: true }])
    if (name === 'contract_counterparties') return obj ? json({ id: CP }) : json([{ id: CP, name: 'Freshworks' }])
    if (name === 'profiles') return obj ? json({ id: ME, display_name: 'Test Admin', primary_email: 'admin@sil.org', role: 'member' }) : json([{ id: ME, display_name: 'Test Admin', primary_email: 'admin@sil.org', role: 'member' }])
    return obj ? json(null) : json([])
  })
  await page.addInitScript(() => localStorage.setItem('sb-localhost-auth-token', JSON.stringify({ access_token: 'x.y.z', refresh_token: 'r', token_type: 'bearer', expires_in: 99999, expires_at: Math.floor(Date.now() / 1000) + 99999, user: { id: '10000000-0000-0000-0000-000000000001', email: 'admin@sil.org', aud: 'authenticated', app_metadata: {}, user_metadata: {}, created_at: '' } })))
  await page.goto(BASE + path); return { page, errors, close: () => ctx.close() }
}
let failed = 0
const check = (n, ok) => { if (!ok) failed++; console.log((ok ? 'PASS' : 'FAIL') + '  ' + n) }

// ---- detail page shows every sheet field ----
let t = await open('/contracts/' + C1)
await t.page.getByText('Initial contract').first().waitFor({ timeout: 8000 })
// Administrator(s) is now its own linked-profile panel (its own async fetch, separate from the
// rest of the page); wait for it to resolve before reading the page's text.
await t.page.getByText('Previously recorded as free text').first().waitFor({ timeout: 8000 })
const body = await t.page.locator('main').innerText()
for (const [label, needle] of [
  ['system', 'Freshworks CRM (Customer Relationship Management)'], ['initial contract date', 'Nov 6, 2020'], ['current signatory', 'Sheryl Howe'],
  ['last renewal date', 'Nov 10, 2025'], ['next renewal date (label)', 'Expiration / next renewal date'], ['last day to cancel', 'Sep 11, 2026'],
  ['annual amount + thousands', '$35,000.00 (≈ $35k)'], ['annual amount notes', 'quoted as $35k'], ['mission paragraph', 'our donors are critical to our mission'],
  ['legacy free-text administrators shown as a fallback note', 'Previously recorded as free text: “crm-admin@sil.org”'], ['pricing info', 'See most recent pricing'], ['corporate license yes', 'Corporate (organization-wide) license?'], ['vendor contact rule', 'Do not contact the vendor without speaking to the department manager'],
  ['confidentiality notice', 'not to be shared with vendors or outside SIL'], ['drive link in notes', 'drive.google.com/open?id=17jQN'], ['department', 'GRO']]) check('detail shows ' + label, body.includes(needle))
check('the removed "Renewal notice terms (as written)" field is not shown on the detail page', !body.includes('Renewal notice terms'))
check('detail has the Essentials quick-add card and an Edit button (and no Save)', await t.page.getByRole('heading', { name: 'Essentials' }).isVisible()
  && await t.page.getByRole('link', { name: 'Edit' }).count() === 1 && await t.page.getByRole('button', { name: 'Save changes' }).count() === 0)
check('detail flags the missing signed original', body.includes('Not uploaded yet'))
check('no errors on detail', t.errors.length === 0); if (t.errors.length) console.log(t.errors)
await t.close()

// ---- edit form loads values and saves them with the right types ----
t = await open('/contracts/' + C1 + '/edit')
await t.page.getByRole('heading', { name: 'System & subscription' }).waitFor({ timeout: 8000 })
const val = async label => t.page.locator('label', { hasText: label }).first().locator('input, textarea, select').first().inputValue()
check('form loads annual amount', await val('Annual amount') === '35000')
check('form loads signatory name', await val('Current SIL signer') === 'Sheryl Howe')
check('form loads corporate license = Yes and Google sign-on checked', await val('Corporate (organization-wide) license?') === 'true'
  && await t.page.locator('label', { hasText: 'Google' }).locator('input[type=checkbox]').isChecked())
check('form loads mission paragraph', (await val('Rationale: Why this software advances our mission')).includes('donors'))
check('the removed "Renewal notice terms (as written)" field has no form control', await t.page.locator('label', { hasText: 'Renewal notice terms' }).count() === 0)
await t.page.locator('label', { hasText: 'signer' }).filter({ hasNotText: 'SIL' }).locator('input').fill('Vee Vendor')
await t.page.locator('label', { hasText: 'Vendor signed on' }).locator('input').fill('2025-11-12')
await t.page.locator('label', { hasText: 'Annual amount: notes' }).locator('input').fill('  quoted as $35k + 2% fees  ')
await t.page.locator('label', { hasText: 'Google' }).locator('input[type=checkbox]').uncheck()
await t.page.getByRole('button', { name: 'Save changes' }).first().click()
await t.page.waitForURL('**/contracts/' + C1, { timeout: 8000 })
const w = writes.at(-1)?.body || {}
check('save sends a PATCH to contracts', writes.at(-1)?.method === 'PATCH')
check('annual_amount sent as a number', w.annual_amount === 35000)
check('free-text notes are trimmed', w.annual_amount_note === 'quoted as $35k + 2% fees')
check('administrators is no longer part of the save payload (it is a linked-profile list now)', !('administrators' in w))
check('department picked from the admin-curated list is carried through unmodified', w.department === 'GRO')
check('yes stays true; unchecked sign-on method is sent as an empty array', w.corporate_license === true && Array.isArray(w.sign_on_methods) && w.sign_on_methods.length === 0)
check('dates saved', w.initial_contract_date === '2020-11-06' && w.last_renewal_date === '2025-11-10' && w.notice_terms === '60 days' && w.system_name.startsWith('Freshworks'))
check('vendor contact rule saved', w.vendor_contact_note.startsWith('Do not contact'))
check('editing an existing contract does not resend signatory_name/email (it is a history-synced cache now)', !('signatory_name' in w) && !('signatory_email' in w))
check('no errors on edit/save', t.errors.length === 0); if (t.errors.length) console.log(t.errors)
await t.close()

// ---- new contract form: fields present for a software type; required fields must be filled,
// still-optional sheet fields are saved as null/empty when left untouched ----
t = await open('/contracts/new')
await t.page.getByRole('heading', { name: 'System & subscription' }).waitFor({ timeout: 8000 })
// Nothing is pre-selected on a new contract any more (no smart-guessed contract type), so pick one
// explicitly — otherwise the party fields below read "Other party" rather than "Vendor".
await t.page.locator('label', { hasText: 'Contract type' }).locator('select').selectOption(T1)
await t.page.locator('label', { hasText: 'Title' }).first().locator('input').fill('Zoom')
await t.page.locator('label', { hasText: 'Vendor' }).first().locator('input').fill('Zoom')
await t.page.locator('label', { hasText: 'Vendor signer' }).locator('input').fill('Vee Vendor')
await t.page.locator('label', { hasText: 'Vendor signed on' }).locator('input').fill('2026-01-03')
await t.page.locator('label', { hasText: 'Internal owner' }).locator('select').selectOption(ME)
await t.page.locator('label', { hasText: 'Notice period' }).locator('input').fill('30')
await t.page.locator('label', { hasText: 'Initial contract date' }).locator('input').fill('2026-01-01')
await t.page.locator('label', { hasText: 'SIL signer' }).first().locator('input').fill('Jo Signer')
await t.page.locator('label', { hasText: 'SIL signer email' }).locator('input').fill('jo@zoom.example')
await t.page.locator('label', { hasText: 'SIL signed on' }).locator('input').fill('2026-01-01')
await t.page.locator('label', { hasText: 'Start date' }).locator('input').fill('2026-01-01')
await t.page.locator('label', { hasText: 'Expiration / next renewal date' }).locator('input').fill('2027-01-01')
await t.page.locator('label', { hasText: 'Contract length (years)' }).locator('input').fill('1')
await t.page.locator('label', { hasText: 'Annual amount' }).first().locator('input').fill('1000')
await t.page.locator('label', { hasText: 'Rationale: Why this software advances our mission' }).locator('textarea').fill('Needed for day-to-day operations.')
await t.page.locator('input[type=file]').first().setInputFiles({ name: 'signed.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4') })
check('new contract: chosen original is shown as pending upload', await t.page.getByText('uploads when you save').isVisible())
await t.page.locator('input[type=file]').first().setInputFiles([]) // the mock API has no S3/contract-documents, so save without it
await t.page.getByRole('button', { name: 'Create contract' }).first().click()
await t.page.waitForURL('**/contracts/' + C1, { timeout: 8000 })
const n = writes.at(-1)?.body || {}
check('new contract: POST', writes.at(-1)?.method === 'POST')
check('new contract: required sheet fields are sent', n.annual_amount === 1000 && n.initial_contract_date === '2026-01-01'
  && n.signatory_name === 'Jo Signer' && n.contract_length_years === 1 && n.mission_justification === 'Needed for day-to-day operations.')
check('new contract: still-untouched optional sheet fields are null/empty', n.corporate_license === null && n.system_name === null
  && n.department === null && Array.isArray(n.sign_on_methods) && n.sign_on_methods.length === 0)
check('new contract: other party signer + date sent, and no department_manager/administrators', n.counterparty_signer_name === 'Vee Vendor'
  && n.counterparty_signed_date === '2026-01-03' && n.signed_date === '2026-01-01' && !('department_manager' in n) && !('administrators' in n))
check('new contract: no errors', t.errors.length === 0); if (t.errors.length) console.log(t.errors)
await t.close(); await browser.close(); process.exit(failed ? 1 : 0)
