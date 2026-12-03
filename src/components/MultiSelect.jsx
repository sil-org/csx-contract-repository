import { useEffect, useRef, useState } from 'react'
import { ChevronDown } from 'lucide-react'
import { inputCls } from './ui'

// Checkbox-list dropdown for filter sidebars. `value`/`onChange` deal in
// arrays of option values; an empty array means "no filter" (all match).
export default function MultiSelect({ options, value, onChange, placeholder = 'All' }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const ref = useRef(null)

  useEffect(() => {
    if (!open) return
    const onDocClick = e => { if (ref.current && !ref.current.contains(e.target)) setOpen(false) }
    document.addEventListener('mousedown', onDocClick)
    return () => document.removeEventListener('mousedown', onDocClick)
  }, [open])

  // Cleared each time the dropdown closes, so it doesn't still be filtered next time it opens.
  useEffect(() => { if (!open) setQuery('') }, [open])

  const toggle = v => onChange(value.includes(v) ? value.filter(x => x !== v) : [...value, v])
  const label = !value.length ? placeholder
    : value.length === 1 ? (options.find(o => o.value === value[0])?.label ?? value[0])
    : `${value.length} selected`
  const q = query.trim().toLowerCase()
  const filtered = q ? options.filter(o => o.label?.toLowerCase().includes(q)) : options
  // Operate on whatever's currently visible (the filtered subset, when searching), not every
  // option — so "select all" while searching only selects the matches, not the hidden rest.
  const filteredValues = filtered.map(o => o.value)
  const allFilteredSelected = !filtered.length || filteredValues.every(v => value.includes(v))
  const noneFilteredSelected = !filteredValues.some(v => value.includes(v))
  const selectAll = () => onChange([...new Set([...value, ...filteredValues])])
  const deselectAll = () => onChange(value.filter(v => !filteredValues.includes(v)))

  return (
    <div className="relative" ref={ref}>
      <button
        type="button"
        onClick={() => setOpen(o => !o)}
        className={`${inputCls} flex items-center justify-between gap-1 text-left bg-white`}
      >
        <span className={`truncate ${value.length ? '' : 'text-gray-400'}`}>{label}</span>
        <ChevronDown size={14} className={`flex-shrink-0 transition-transform ${open ? 'rotate-180' : ''}`} />
      </button>

      {open && (
        <div className="absolute z-10 mt-1 w-full max-h-72 flex flex-col bg-white border border-gray-200 rounded-lg shadow-lg">
          {options.length > 5 && (
            <input
              type="text"
              autoFocus
              value={query}
              onChange={e => setQuery(e.target.value)}
              placeholder="Search…"
              className="m-1.5 border border-gray-300 rounded-md px-2 py-1 text-sm focus:outline-none focus:ring-2 focus:ring-brand/30 focus:border-brand"
            />
          )}
          <div className="flex items-center justify-between gap-2 px-3 py-1.5 text-xs border-b border-gray-100">
            <button type="button" className="font-medium text-brand hover:underline disabled:text-gray-300 disabled:no-underline" onClick={selectAll} disabled={allFilteredSelected}>Select all</button>
            <button type="button" className="font-medium text-brand hover:underline disabled:text-gray-300 disabled:no-underline" onClick={deselectAll} disabled={noneFilteredSelected}>Deselect all</button>
          </div>
          <div className="overflow-y-auto py-1">
            {filtered.map(o => (
              <label key={o.value} className="flex items-center gap-2 px-3 py-1.5 text-sm hover:bg-gray-50 cursor-pointer">
                <input
                  type="checkbox"
                  className="rounded border-gray-300 text-brand focus:ring-brand/30"
                  checked={value.includes(o.value)}
                  onChange={() => toggle(o.value)}
                />
                <span className="truncate">{o.label}</span>
              </label>
            ))}
            {!filtered.length && <p className="px-3 py-1.5 text-xs text-gray-400">{options.length ? 'No matches' : 'No options'}</p>}
          </div>
        </div>
      )}
    </div>
  )
}
