import { useEffect, useState } from 'react'
import { Link, useLocation } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import {
  CATEGORY_LABELS,
  formatDateTime,
  formatDuration,
  formatPrice,
  STATUS_BADGE,
  STATUS_LABELS,
  type ProgramSummary,
} from '../../types/program'

// 自分のプログラム一覧（下書き・販売中・販売停止中と購入者の数。操作はプレビュー画面から）
export function MyProgramsPage() {
  const location = useLocation()
  const flash = (location.state as { flash?: string } | null)?.flash
  const [programs, setPrograms] = useState<ProgramSummary[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<{ programs: ProgramSummary[] }>('/api/my/programs')
      .then((data) => setPrograms(data.programs))
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <div className="page-title-row">
        <h1>マイプログラム</h1>
        <div className="title-actions">
          <Link className="button secondary small" to="/sales">
            売上
          </Link>
          <Link className="button small" to="/my/programs/new">
            ＋ 新規作成
          </Link>
        </div>
      </div>
      <Alert kind="success">{flash}</Alert>
      <Alert kind="error">{error}</Alert>

      {programs === null && !error && <p className="muted">読み込み中…</p>}
      {programs?.length === 0 && (
        <section className="card">
          <p>まだプログラムがありません。</p>
          <Link className="button" to="/my/programs/new">
            プログラムを作成する
          </Link>
        </section>
      )}

      <ul className="program-list">
        {programs?.map((p) => (
          <li key={p.id} className="card program-card">
            <Link to={`/my/programs/${p.id}`} className="program-card-link">
              <div className="program-card-head">
                <span className={STATUS_BADGE[p.status]}>{STATUS_LABELS[p.status]}</span>
                <span className="program-card-title">{p.title}</span>
              </div>
              <div className="tags">
                <span className="tag genre-tag">{p.genre_label}</span>
                {p.category && <span className="tag">{CATEGORY_LABELS[p.category]}</span>}
                {formatDuration(p.duration_value, p.duration_unit) && (
                  <span className="tag">{formatDuration(p.duration_value, p.duration_unit)}</span>
                )}
                {p.split_method && <span className="tag">{p.split_method}</span>}
              </div>
              <p className="meta">
                {p.days_count}日・{p.exercises_count}種目
                {formatPrice(p.price) && ` ・ ${formatPrice(p.price)}`} ・ 購入者 {p.buyers_count}人 ・ 更新 {formatDateTime(p.updated_at)}
              </p>
              {p.admin_suspension ? (
                <p className="hint admin-suspension-line">
                  運営により{p.admin_suspension.label}（{formatDateTime(p.admin_suspension.suspended_at)}）：{p.admin_suspension.reason}
                </p>
              ) : (
                p.return_to_draft_blocked_reason && <p className="hint">{p.return_to_draft_blocked_reason}</p>
              )}
            </Link>
          </li>
        ))}
      </ul>
    </>
  )
}
