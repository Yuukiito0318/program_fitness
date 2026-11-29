import { useEffect, useState } from 'react'
import { Link, useLocation } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import {
  formatInquiryDateTime,
  INQUIRY_CATEGORY_LABELS,
  INQUIRY_STATUS_BADGE,
  INQUIRY_STATUS_LABELS,
  type InquirySummary,
} from '../../types/inquiry'

// 自分のお問い合わせ一覧（過去の問い合わせと受付状態）
export function InquiryListPage() {
  const flash = (useLocation().state as { flash?: string } | null)?.flash
  const [inquiries, setInquiries] = useState<InquirySummary[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<{ inquiries: InquirySummary[] }>('/api/my/inquiries')
      .then((data) => setInquiries(data.inquiries))
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <div className="page-title-row">
        <h1>お問い合わせ</h1>
        <Link className="button small" to="/inquiries/new">
          ＋ 新しく問い合わせる
        </Link>
      </div>
      <Alert kind="success">{flash}</Alert>
      <Alert kind="error">{error}</Alert>
      {inquiries === null && !error && <p className="muted">読み込み中…</p>}
      {inquiries?.length === 0 && (
        <section className="card">
          <p>お問い合わせの履歴はありません。</p>
        </section>
      )}
      {inquiries && inquiries.length > 0 && (
        <section className="card">
          <ul className="news-list">
            {inquiries.map((i) => (
              <li key={i.id}>
                <Link to={`/inquiries/${i.id}`} className="news-item">
                  <div className="news-meta">
                    <span className={INQUIRY_STATUS_BADGE[i.status]}>{INQUIRY_STATUS_LABELS[i.status]}</span>
                    <span>No.{i.id}</span>
                    <span>{INQUIRY_CATEGORY_LABELS[i.category]}</span>
                  </div>
                  <div className="news-title">{i.subject}</div>
                  <p className="news-excerpt">
                    送信 {formatInquiryDateTime(i.created_at)}
                    {i.last_message_at !== i.created_at && ` ・ 最終更新 ${formatInquiryDateTime(i.last_message_at)}`}
                  </p>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      )}
    </>
  )
}
