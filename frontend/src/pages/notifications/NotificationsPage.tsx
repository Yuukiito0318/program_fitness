import { useEffect, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { useUnreadCount } from '../../notifications/UnreadCount'
import { formatDateTime } from '../../types/program'
import type { NotificationItem, NotificationListResponse } from '../../types/notification'
import './notifications.css'
import { useConfirm } from '../../components/confirm'

const CATEGORY_ICONS: Record<string, string> = {
  purchase: '🛒',
  refund: '↩',
  inquiry: '✉',
  operator: '⚑',
  announcement: '📢',
}

type Loaded = { key: string; data?: NotificationListResponse; error?: string }

// 通知一覧（N1-N4, N8）：出来事の通知と運営からのお知らせを新しい順に。押すと既読にして関係する画面へ移る。
// 未読・既読の見分け、すべて既読、1件ずつの削除（確認あり）、ページ分け。
export function NotificationsPage() {
  const confirm = useConfirm()
  const navigate = useNavigate()
  const [params, setParams] = useSearchParams()
  const page = Math.max(Number(params.get('page')) || 1, 1)
  const [version, setVersion] = useState(0)
  const key = `${page}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [message, setMessage] = useState<{ kind: 'success' | 'error'; text: string } | null>(null)
  const { setCount } = useUnreadCount()

  useEffect(() => {
    api
      .get<NotificationListResponse>(`/api/my/notifications?page=${page}`)
      .then((data) => {
        setLoaded({ key, data })
        setCount(data.unread_count)
      })
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [key, page, setCount])

  const open = async (item: NotificationItem) => {
    if (item.type === 'announcement') {
      navigate(`/notifications/announcements/${item.id}`) // the detail marks it read
      return
    }
    if (!item.read) {
      try {
        const data = await api.post<{ unread_count: number }>(`/api/my/notifications/${item.id}/read`)
        setCount(data.unread_count)
      } catch {
        // Opening the linked screen matters more than the read mark.
      }
    }
    if (item.link_path) navigate(item.link_path)
    else setVersion((v) => v + 1)
  }

  const remove = async (item: NotificationItem) => {
    if (!(await confirm({ message: `「${item.title}」を削除しますか？\n自分の通知一覧から消えます（ほかの人には影響しません）。`, confirmLabel: '削除する', danger: true }))) return
    try {
      const path = item.type === 'announcement' ? `/api/my/announcements/${item.id}` : `/api/my/notifications/${item.id}`
      const data = await api.delete<{ message: string; unread_count: number }>(path)
      setCount(data.unread_count)
      setMessage({ kind: 'success', text: data.message })
      setVersion((v) => v + 1)
    } catch (e) {
      setMessage({ kind: 'error', text: e instanceof ApiError ? e.message : '削除できませんでした。' })
    }
  }

  const readAll = async () => {
    try {
      const data = await api.post<{ message: string; unread_count: number }>('/api/my/notifications/read_all')
      setCount(data.unread_count)
      setMessage({ kind: 'success', text: data.message })
      setVersion((v) => v + 1)
    } catch (e) {
      setMessage({ kind: 'error', text: e instanceof ApiError ? e.message : '既読にできませんでした。' })
    }
  }

  const data = loaded?.data
  const loading = loaded?.key !== key
  const unread = data?.unread_count ?? 0

  return (
    <>
      <div className="page-title-row">
        <h1>通知</h1>
        {data && unread > 0 && (
          <button type="button" className="button secondary small" onClick={readAll}>
            すべて既読にする
          </button>
        )}
      </div>
      {message && <Alert kind={message.kind}>{message.text}</Alert>}
      <Alert kind="error">{loaded?.error}</Alert>
      {!loaded && <p className="muted">読み込み中…</p>}
      {data && (
        <p className="muted notification-summary">
          {data.total}件{unread > 0 ? `（未読 ${unread}件）` : ''}
        </p>
      )}
      {data && data.items.length === 0 && (
        <section className="card">
          <p>通知はまだありません。</p>
          <p className="hint">購入・返金・お問い合わせへの回答・運営の対応と、運営からのお知らせがここに届きます。</p>
        </section>
      )}
      {data && data.items.length > 0 && (
        <ul className={loading ? 'notification-list is-loading' : 'notification-list'}>
          {data.items.map((item) => (
            <li key={item.key} className={item.read ? 'notification-item' : 'notification-item is-unread'}>
              <button type="button" className="notification-open" onClick={() => open(item)}>
                <span className="notification-icon" aria-hidden="true">
                  {CATEGORY_ICONS[item.category] ?? '•'}
                </span>
                <span className="notification-main">
                  <span className="notification-meta">
                    {!item.read && <span className="badge ng notification-unread">未読</span>}
                    <span className="notification-category">{item.category_label}</span>
                    <time dateTime={item.created_at}>{formatDateTime(item.created_at)}</time>
                    {item.updated_at && <span className="muted">（更新：{formatDateTime(item.updated_at)}）</span>}
                  </span>
                  <span className="notification-title">{item.title}</span>
                  <span className="notification-body">{item.body}</span>
                </span>
              </button>
              <button type="button" className="notification-delete" onClick={() => remove(item)} aria-label={`「${item.title}」を削除`}>
                削除
              </button>
            </li>
          ))}
        </ul>
      )}
      {data && data.total_pages > 1 && (
        <nav className="pagination" aria-label="ページ">
          <button type="button" className="button secondary small" disabled={page <= 1}
            onClick={() => setParams(page - 1 > 1 ? { page: String(page - 1) } : {})}>
            ← 前へ
          </button>
          <span>
            {page} / {data.total_pages}
          </span>
          <button type="button" className="button secondary small" disabled={page >= data.total_pages}
            onClick={() => setParams({ page: String(page + 1) })}>
            次へ →
          </button>
        </nav>
      )}
      <p className="meta">
        <Link to="/profile">← マイページ</Link>
      </p>
    </>
  )
}
