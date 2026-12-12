import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { CATEGORY_LABELS, formatDuration, formatPrice } from '../../types/program'
import { REFUND_STATUS_BADGE } from '../../types/refund'
import { formatDateTime } from '../format'
import { ORDER_VIEWING_LABELS, type AdminOrderDetail } from '../types'

type Loaded = { id: string; order?: AdminOrderDetail; error?: string }

// 購入・販売履歴（デモ注文）詳細。閲覧専用。閲覧は運営操作履歴に記録されます。
// Program info comes from the purchase-time snapshot (shown even if the program was deleted).
export function AdminOrderDetailPage() {
  const { id = '' } = useParams()
  const [loaded, setLoaded] = useState<Loaded | null>(null)

  useEffect(() => {
    api
      .get<{ order: AdminOrderDetail }>(`/api/admin/orders/${id}`)
      .then((data) => setLoaded({ id, order: data.order }))
      .catch((e: unknown) => setLoaded({ id, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id])

  if (!loaded || loaded.id !== id) return <p className="muted">読み込み中…</p>
  const o = loaded.order
  if (!o) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/orders">購入・販売履歴へ</Link>
      </>
    )
  }

  const p = o.program
  const notRecorded = <span className="muted">記録なし</span>
  const user = (u: AdminOrderDetail['buyer']) =>
    u ? (
      <>
        <Link to={`/admin/users/${u.id}`}>{u.nickname ?? '（ニックネーム未設定）'}</Link> #{u.id}
        {u.email_address && <div className="muted">{u.email_address}</div>}
      </>
    ) : (
      <span className="muted">—</span>
    )

  return (
    <>
      <p className="meta">
        <Link to="/admin/orders">← 購入・販売履歴</Link>
      </p>
      <section className="card">
        <div className="news-meta">
          <span className="badge pending">デモ注文</span>
          <span className="break">{o.order_number}</span>
        </div>
        <h1 className="news-article-title">{p.title}</h1>
        <p className="hint">デモ注文です。実際の決済は行われていません。閲覧専用で、注文の変更・取消・返金はできません。</p>
      </section>

      <div className="admin-columns">
        <section className="card">
          <h2>注文</h2>
          <dl className="details">
            <dt>注文番号</dt>
            <dd className="break">{o.order_number}</dd>
            <dt>購入完了日時</dt>
            <dd>{formatDateTime(o.purchased_at)}</dd>
            <dt>販売価格</dt>
            <dd>{formatPrice(o.price) ?? '—'}</dd>
            <dt>支払い方法</dt>
            <dd>{o.payment_method_label}</dd>
            <dt>購入者</dt>
            <dd className="break">{user(o.buyer)}</dd>
            <dt>販売者</dt>
            <dd className="break">{user(o.seller)}</dd>
            <dt>閲覧の状態</dt>
            <dd>
              <span className={o.viewing_state === 'viewable' ? 'badge ok' : 'badge ng'}>{ORDER_VIEWING_LABELS[o.viewing_state]}</span>
            </dd>
          </dl>
          {!o.personal_info_visible && <p className="hint">個人情報の閲覧権限がないため、メールアドレスは表示されません。</p>}
        </section>

        <section className="card">
          <h2>プログラム（購入時点）</h2>
          <dl className="details">
            <dt>タイトル</dt>
            <dd className="break">{p.title}</dd>
            <dt>ジャンル</dt>
            <dd>{p.genre_label}</dd>
            <dt>区分</dt>
            <dd>{p.category ? CATEGORY_LABELS[p.category] : notRecorded}</dd>
            <dt>期間</dt>
            <dd>{p.duration_value === undefined ? notRecorded : formatDuration(p.duration_value ?? null, p.duration_unit ?? null) ?? '未設定'}</dd>
            <dt>分割法</dt>
            <dd className="break">{p.split_method === undefined ? notRecorded : p.split_method || '未設定'}</dd>
            <dt>内容</dt>
            <dd>
              {p.days_count}日・{p.exercises_count}種目
            </dd>
            <dt>元のプログラム</dt>
            <dd>{p.deleted ? <span className="badge pending">削除済み（購入時点の内容で表示）</span> : `#${p.id}`}</dd>
          </dl>
        </section>
      </div>

      <section className="card">
        <h2>返金申請</h2>
        {o.refund ? (
          <dl className="details">
            <dt>状態</dt>
            <dd>
              <span className={REFUND_STATUS_BADGE[o.refund.status]}>{o.refund.status_label}</span>
            </dd>
            <dt>申請日時</dt>
            <dd>{formatDateTime(o.refund.requested_at)}</dd>
            <dt>返金審査</dt>
            <dd>
              {o.refund.id !== undefined ? (
                <Link to={`/admin/refunds/${o.refund.id}`}>返金審査の詳細を見る</Link>
              ) : (
                <span className="muted">返金申請を閲覧する権限がないため、詳細は表示できません。</span>
              )}
            </dd>
          </dl>
        ) : (
          <p className="muted">返金申請はありません。</p>
        )}
      </section>
    </>
  )
}
