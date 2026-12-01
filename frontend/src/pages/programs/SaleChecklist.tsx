import { Link } from 'react-router'
import type { SaleCheck } from '../../types/program'

// Sale start / resume conditions with the reason and where to fix each unmet one.
export function SaleChecklist({ checks, programId, hideAgreement = true }: { checks: SaleCheck[]; programId: number; hideAgreement?: boolean }) {
  const shown = hideAgreement ? checks.filter((c) => c.key !== 'agreed') : checks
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
