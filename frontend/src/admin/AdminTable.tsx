import { Children, cloneElement, createContext, isValidElement, useContext, type ReactElement, type ReactNode } from 'react'

// Shared list table for the admin screens.
// 901px and wider: a normal table. 900px and narrower: one card per row (admin.css), where every cell shows
// its column name as "項目名：値". The column names are written once (headers) and given to each cell as
// data-label, so the table and the cards use the same markup and the same data (including what
// personal_info_access hides).

const LabelsContext = createContext<string[]>([])

type Header = string | false | null | undefined

/** headers: column names in cell order. A falsy entry (e.g. `showEmail && 'メールアドレス'`) leaves that column out. */
export function AdminTable({ headers, loading, children }: { headers: Header[]; loading?: boolean; children: ReactNode }) {
  const labels = headers.filter((h): h is string => typeof h === 'string' && h !== '')
  return (
    <div className={loading ? 'table-wrap is-loading' : 'table-wrap'}>
      <table className="admin-table">
        <thead>
          <tr>
            {labels.map((label) => (
              <th key={label}>{label}</th>
            ))}
          </tr>
        </thead>
        <LabelsContext.Provider value={labels}>
          <tbody>{children}</tbody>
        </LabelsContext.Provider>
      </table>
    </div>
  )
}

/**
 * One row (one card on narrow screens). Children are the <td> cells in header order; falsy children
 * (conditional columns) are skipped the same way as in the headers. On narrow screens the row's detail link
 * covers the whole card.
 */
export function AdminRow({ children }: { children: ReactNode }) {
  const labels = useContext(LabelsContext)
  const cells = Children.toArray(children).filter(isValidElement)
  return (
    <tr className="admin-row">
      {cells.map((cell, i) => cloneElement(cell as ReactElement<{ 'data-label'?: string }>, { 'data-label': labels[i] }))}
    </tr>
  )
}

/** "No results" row spanning every column. */
export function AdminEmptyRow({ children }: { children: ReactNode }) {
  const labels = useContext(LabelsContext)
  return (
    <tr className="admin-empty-row">
      <td colSpan={labels.length} className="muted">
        {children}
      </td>
    </tr>
  )
}
