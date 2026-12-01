import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import type { AdminDashboard } from '../types'

// ダッシュボード（ユーザー数、対応待ちの問い合わせ・通報・返金審査の件数。取引・決済の欄は未実装）
export function AdminDashboardPage() {
  const [data, setData] = useState<AdminDashboard | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<AdminDashboard>('/api/admin/dashboard')
      .then(setData)
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <h1>ダッシュボード</h1>
      <Alert kind="error">{error}</Alert>
      <div className="stat-grid">
        <Stat label="ユーザー総数" value={data?.users.total} to="/admin/users" />
        <Stat label="停止中ユーザー" value={data?.users.suspended} to="/admin/users?status=suspended" warn />
        <Stat label="新規登録（直近7日）" value={data?.users.new_last_7_days} />
        {data?.inquiries && (
          <>
            <Stat label="未対応の問い合わせ" value={data.inquiries.open} to="/admin/inquiries?status=open" warn />
            <Stat label="対応中の問い合わせ" value={data.inquiries.in_progress} to="/admin/inquiries?status=in_progress" />
          </>
        )}
        {data?.reports && (
          <>
            <Stat label="未対応の通報" value={data.reports.open} to="/admin/reports?status=open" warn />
            <Stat label="対応中の通報" value={data.reports.in_progress} to="/admin/reports?status=in_progress" />
          </>
        )}
        {data?.refunds && (
          <>
            <Stat label="審査待ちの返金（運営審査中）" value={data.refunds.awaiting_operator} to="/admin/refunds?status=operator_reviewing" warn />
            <Stat label="販売者確認中の返金" value={data.refunds.awaiting_seller} to="/admin/refunds?status=seller_reviewing" />
          </>
        )}
      </div>
    </>
  )
}

function Stat({ label, value, to, warn }: { label: string; value?: number; to?: string; warn?: boolean }) {
  const body = (
    <>
      <span className="stat-label">{label}</span>
      <span className={warn && value ? 'stat-value warn' : 'stat-value'}>{value?.toLocaleString() ?? '—'}</span>
    </>
  )
  return to ? (
    <Link className="card stat" to={to}>
      {body}
    </Link>
  ) : (
    <div className="card stat">{body}</div>
  )
}
