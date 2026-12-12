import { useState } from 'react'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { useAdminAuth } from '../auth/AdminAuthContext'

/**
 * 4-1 CSV出力: exports the list with the CURRENT search conditions (`query`, without the page number).
 * Shown only to operators with the CSV permission (the server checks it too). Says next to the button whether the
 * personal columns (email addresses etc.) are included: only when the operator also has the personal information
 * permission.
 */
export function CsvExportButton({ path, query, name }: { path: string; query: string; name: string }) {
  const { admin } = useAdminAuth()
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  if (!admin?.csv_export_access) return null

  const params = new URLSearchParams(query)
  params.delete('page')
  const qs = params.toString()

  const run = async () => {
    setBusy(true)
    setError('')
    try {
      await api.download(`${path}/export${qs ? `?${qs}` : ''}`, `${name}.csv`)
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'CSVを出力できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="csv-export">
      <button type="button" className="button secondary small" disabled={busy} onClick={run}>
        {busy ? '出力中…' : 'CSVで出力'}
      </button>
      <p className="hint">
        今の絞り込みの条件のまま出力します（全件・最大10,000件）。
        {admin.personal_info_access
          ? 'メールアドレスなどの個人情報の列を含みます。'
          : '個人情報の閲覧の権限がないため、メールアドレスなどの個人情報の列は含みません。'}
        出力したことは操作履歴に残ります。
      </p>
      <Alert kind="error">{error}</Alert>
    </div>
  )
}
