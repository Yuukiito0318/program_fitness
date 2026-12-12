import { Link } from 'react-router'
import type { SaleCheck } from '../../types/program'

// Sale start / resume conditions with the reason and where to fix each unmet one.
export function SaleChecklist({ checks, programId, hideAgreement = true }: { checks: SaleCheck[]; programId: number; hideAgreement?: boolean }) {
  // The agreements (agreed, D8 agreed_no_claims) are the checkboxes of the confirmation page, not list items
  const shown = hideAgreement ? checks.filter((c) => c.key !== 'agreed' && c.key !== 'agreed_no_claims') : checks
  return (
    <ul className="sale-checklist">
      {shown.map((c) => (
        <li key={c.key} className={c.met ? 'met' : 'unmet'}>
          <span className={c.met ? 'badge ok' : 'badge ng'}>{c.met ? '満たす' : '未完了'}</span>
          <div>
            <strong>{c.label}</strong>
            {!c.met && c.message && (
              <p className="hint">
                {c.message}{' '}
                {c.fix === 'profile' && <Link to="/profile">マイページで確認・設定する</Link>}
                {c.fix === 'editor' && <Link to={`/my/programs/${programId}/edit`}>プログラムを編集する</Link>}
              </p>
            )}
          </div>
        </li>
      ))}
    </ul>
  )
}
