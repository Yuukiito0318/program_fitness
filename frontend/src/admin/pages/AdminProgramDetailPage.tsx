import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { CATEGORY_LABELS, exerciseSpec, formatDuration, formatPrice, STATUS_BADGE, STATUS_LABELS } from '../../types/program'
import { MealNote } from '../../components/WellnessNotice'
import { formatDateTime } from '../format'
import type { AdminProgramDetail } from '../types'
import { useConfirm } from '../../components/confirm'

type Loaded = { key: string; program?: AdminProgramDetail; error?: string }

// 商品管理の詳細：現在の内容・販売者・購入者の数・状態の履歴、非公開・販売停止・公開終了と解除（4-4。理由は必須・確認あり）。
// Viewing and operations are recorded in the operator action log. No refund is made on suspension.
export function AdminProgramDetailPage() {
  const { id = '' } = useParams()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState('')

  useEffect(() => {
    api
      .get<{ program: AdminProgramDetail }>(`/api/admin/programs/${id}`)
      .then((data) => setLoaded({ key, program: data.program }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  const p = loaded?.program
  if (!loaded || (!p && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!p) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/programs">商品一覧へ</Link>
      </>
    )
  }

  return (
    <>
      <p className="meta">
        <Link to="/admin/programs">← 商品一覧</Link>
      </p>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <div className="news-meta">
          <span className={STATUS_BADGE[p.status]}>{p.status_label}</span>
          <span>No.{p.id}</span>
        </div>
        <h1 className="news-article-title break">{p.title}</h1>
        <div className="button-row admin-link-row">
          <Link className="button secondary small" to={`/admin/orders?program_id=${p.id}`}>
            購入・販売履歴（このプログラム）
          </Link>
          <Link className="button secondary small" to={`/admin/reviews?program_id=${p.id}`}>
            レビュー（このプログラム）
          </Link>
        </div>
      </section>

      <div className="admin-columns">
        <section className="card">
          <h2>基本情報</h2>
          <dl className="details">
            <dt>販売者</dt>
            <dd className="break">
              <Link to={`/admin/users/${p.seller.id}`}>{p.seller.nickname ?? '（ニックネーム未設定）'}</Link> #{p.seller.id}
              {p.seller.email_address && <div className="muted">{p.seller.email_address}</div>}
            </dd>
            <dt>価格</dt>
            <dd>{formatPrice(p.price) ?? '—'}</dd>
            <dt>ジャンル</dt>
            <dd>{p.genre_label}</dd>
            <dt>区分</dt>
            <dd>{p.category ? CATEGORY_LABELS[p.category] : '—'}</dd>
            <dt>期間</dt>
            <dd>{formatDuration(p.duration_value, p.duration_unit) ?? '—'}</dd>
            <dt>分割法</dt>
            <dd className="break">{p.split_method || '—'}</dd>
            <dt>購入者</dt>
            <dd>{p.buyers_count}人（デモ注文の件数）</dd>
            <dt>登録日時</dt>
            <dd>{formatDateTime(p.created_at)}</dd>
            <dt>販売開始</dt>
            <dd>{p.published_at ? formatDateTime(p.published_at) : '—'}</dd>
          </dl>
          {!p.personal_info_visible && <p className="hint">個人情報の閲覧権限がないため、メールアドレスは表示されません。</p>}
        </section>

        <section className="card">
          <h2>状態の履歴</h2>
          {p.history.length === 0 ? (
            <p className="muted">記録はありません。</p>
          ) : (
            <ul className="history">
              {p.history.map((h, i) => (
                <li key={i}>
                  {formatDateTime(h.created_at)} {STATUS_LABELS[h.from]} → {STATUS_LABELS[h.to]} <span className="muted">（{h.actor}）</span>
                  {h.reason && <div className="pre-wrap break">理由：{h.reason}</div>}
                </li>
              ))}
            </ul>
          )}
        </section>
      </div>

      <section className="card">
        <h2>現在の内容</h2>
        <Text title="プログラムの内容" text={p.description} />
        <Text title="対象者" text={p.target_audience} />
        <Text title="必要な器具" text={p.equipment} />
        {p.days.map((day, i) => (
          <div key={i} className="program-section">
            <h3 className="day-title">{day.name}</h3>
            <ol className="exercise-list">
              {day.exercises.map((ex, j) => (
                <li key={j}>
                  <div className="exercise-name">{ex.name}</div>
                  <div className="exercise-spec">{exerciseSpec(ex)}</div>
                  {ex.note && <div className="hint pre-wrap">{ex.note}</div>}
                </li>
              ))}
            </ol>
            {day.note && <p className="hint pre-wrap">{day.note}</p>}
            <MealNote text={day.meal_note} />
          </div>
        ))}
        <p className="hint">購入者には、それぞれの購入時点の内容が表示されます（この内容と異なる場合があります）。</p>
      </section>

      {(p.can_suspend || p.can_unsuspend) && (
        <SuspensionForm key={p.status} program={p} onDone={(m) => { setFlash(m); setVersion((v) => v + 1) }} />
      )}
      {p.restriction === 'end' && (
        <section className="card">
          <h2>公開終了</h2>
          <p className="hint">公開終了のプログラムは解除できません（二度と販売できません）。購入済みの方は閲覧・記録できます。</p>
        </section>
      )}
    </>
  )
}

const RESTRICTION_TEXT: Record<'hide' | 'stop' | 'end', { action: string; effect: string }> = {
  hide: {
    action: '非公開にする',
    effect: '検索・公開ページ・購入の対象から外れます。購入済みの方は、これまでどおり閲覧・記録できます。解除すると「販売停止中」に戻ります。',
  },
  stop: {
    action: '販売停止にする',
    effect: '検索・公開ページ・購入の対象から外れ、購入済みの方も閲覧・記録できなくなります（以前の「運営停止」）。解除すると「販売停止中」に戻ります。',
  },
  end: {
    action: '公開終了にする',
    effect: '検索・公開ページ・購入の対象から外れます。購入済みの方は閲覧・記録できます。解除できず、二度と販売できません（取り消せません）。',
  },
}

// 4-4 非公開・販売停止・公開終了と解除。理由は必須で、確認ダイアログを出してから行う。公開終了は取り消せないため危険な操作の色。
function SuspensionForm({ program: p, onDone }: { program: AdminProgramDetail; onDone: (message: string) => void }) {
  const confirm = useConfirm()
  const [kind, setKind] = useState<'hide' | 'stop' | 'end'>('hide')
  const [reason, setReason] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [sending, setSending] = useState(false)
  const restricting = p.can_suspend
  const current = p.restrictions.find((r) => r.kind === p.restriction)
  const text = RESTRICTION_TEXT[kind]

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    if (!reason.trim()) {
      setFieldErrors({ reason: ['理由を入力してください'] })
      return
    }
    setFieldErrors({})
    const message = restricting
      ? `このプログラムを${text.action.replace('にする', '')}にしますか？
${text.effect}
販売者に画面・メールで通知します（返金は自動では行いません）。`
      : `${current?.label ?? ''}を解除しますか？
「販売停止中」に戻り、購入済みの方は閲覧できます。販売を再開するかは販売者が決めます。販売者にメールで通知します。`
    const label = restricting ? text.action : '解除する'
    if (!(await confirm({ message, confirmLabel: label, danger: restricting && kind === 'end' }))) return
    setSending(true)
    try {
      const path = `/api/admin/programs/${p.id}/suspension`
      const data = restricting
        ? await api.post<{ message: string }>(path, { kind, reason })
        : await api.delete<{ message: string }>(path, { reason })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('操作に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  return (
    <form className={restricting ? 'card form danger-zone' : 'card form'} onSubmit={handleSubmit} noValidate>
      <h2>{restricting ? '非公開・販売停止・公開終了' : `${current?.label ?? ''}を解除する`}</h2>
      <Alert kind="error">{error}</Alert>
      {restricting ? (
        <fieldset className="fieldset">
          <legend>区分（必須）</legend>
          {p.restrictions.map((r) => (
            <label key={r.kind} className="radio-line radio-line-top">
              <input type="radio" name="kind" value={r.kind} checked={kind === r.kind} onChange={() => setKind(r.kind)} />
              <span className="radio-text">
                <strong>{r.label}</strong>
                <span className="hint">{RESTRICTION_TEXT[r.kind].effect}</span>
              </span>
            </label>
          ))}
        </fieldset>
      ) : (
        <p className="hint">解除すると「販売停止中」に戻り、購入済みの方は閲覧できます。販売を再開するかは販売者が決めます。</p>
      )}
      <TextAreaField
        label={restricting ? '理由（必須・販売者に通知されます）' : '解除の理由（必須・運営内部）'}
        name="reason"
        rows={3}
        maxLength={1000}
        value={reason}
        onChange={(e) => setReason(e.target.value)}
        errors={fieldErrors}
        hint={`${reason.length} / 1000文字`}
      />
      {restricting && <p className="hint">理由は販売者に表示・メールで通知され、購入者には表示されません。販売者はこの間、何も操作できません。</p>}
      <button type="submit" className={restricting && kind === 'end' ? 'button danger-solid' : 'button'} disabled={sending}>
        {sending ? '処理中…' : restricting ? text.action : '解除する'}
      </button>
    </form>
  )
}

function Text({ title, text }: { title: string; text: string | null }) {
  return (
    <div className="program-section">
      <h3>{title}</h3>
      {text ? <p className="pre-wrap break">{text}</p> : <p className="muted">未入力</p>}
    </div>
  )
}

