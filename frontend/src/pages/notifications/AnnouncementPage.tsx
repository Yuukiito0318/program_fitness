import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { useUnreadCount } from '../../notifications/UnreadCount'
import { formatDateTime } from '../../types/program'
import type { AnnouncementDetail } from '../../types/notification'
import './notifications.css'
import { useConfirm } from '../../components/confirm'

type Loaded = { id: string; announcement?: AnnouncementDetail; error?: string }

// 運営からのお知らせの本文（N5, N7）。開くと既読になる。編集されたお知らせには「更新：日時」を表示する。
export function AnnouncementPage() {
  const confirm = useConfirm()
  const { id = '' } = useParams()
  const navigate = useNavigate()
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const { setCount } = useUnreadCount()

  useEffect(() => {
    api
      .get<{ announcement: AnnouncementDetail; unread_count: number }>(`/api/my/announcements/${id}`)
      .then((data) => {
        setLoaded({ id, announcement: data.announcement })
        setCount(data.unread_count)
      })
      .catch((e: unknown) => setLoaded({ id, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, setCount])

  const remove = async () => {
    if (!(await confirm({ message: 'このお知らせを自分の通知一覧から削除しますか？（ほかの人には影響しません）', confirmLabel: '削除する', danger: true }))) return
    try {
      await api.delete(`/api/my/announcements/${id}`)
      navigate('/notifications', { replace: true })
    } catch (e) {
      setLoaded((l) => l && { ...l, error: e instanceof ApiError ? e.message : '削除できませんでした。' })
    }
  }

  if (loaded?.id !== id) return <p className="muted">読み込み中…</p>
  const a = loaded.announcement

  return (
    <>
      <p className="meta">
        <Link to="/notifications">← 通知</Link>
      </p>
      <Alert kind="error">{loaded.error}</Alert>
      {a && (
        <article className="card announcement-detail">
          <p className="notification-category">運営からのお知らせ</p>
          <h1>{a.title}</h1>
          <p className="muted">
            配信：{formatDateTime(a.published_at)}
            {a.updated_at && `（更新：${formatDateTime(a.updated_at)}）`}
          </p>
          <div className="announcement-body">{a.body}</div>
          <div className="announcement-actions">
            <button type="button" className="button secondary small danger-outline" onClick={remove}>
              一覧から削除
            </button>
          </div>
        </article>
      )}
    </>
  )
}
