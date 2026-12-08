import type { PermissionDefinition } from '../types'

// 権限のチェックボックス（権限ごとの説明つき, A1）。locked: 外せない権限とその理由（A5 / A6）。
export function PermissionCheckboxes({
  definitions,
  value,
  onChange,
  locked = {},
}: {
  definitions: PermissionDefinition[]
  value: Record<string, boolean>
  onChange: (next: Record<string, boolean>) => void
  locked?: Record<string, string[] | null | undefined>
}) {
  return (
    <fieldset className="permission-list">
      <legend>権限</legend>
      {definitions.map((d) => {
        const reasons = locked[d.key]
        const checked = value[d.key] ?? false
        return (
          <label key={d.key} className="permission-item">
            <input
              type="checkbox"
              name={d.key}
              checked={checked}
              disabled={Boolean(reasons) && checked}
              onChange={(e) => onChange({ ...value, [d.key]: e.target.checked })}
            />
            <span>
              <strong>{d.label}</strong>
              <span className="permission-description">{d.description}</span>
              {reasons && checked && <span className="permission-locked">{reasons.join(' ')}</span>}
            </span>
          </label>
        )
      })}
      <p className="hint">どの権限もない運営者は、ユーザー一覧・詳細（個人情報なし）・ダッシュボードなどの閲覧だけができます。</p>
    </fieldset>
  )
}
