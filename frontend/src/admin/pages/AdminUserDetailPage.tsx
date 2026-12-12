import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, Field, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatDate, formatDateTime } from '../format'
import { ACCOUNT_STATUS_BADGE, ACCOUNT_STATUS_LABELS, type AdminUserDetail, type Suspension, type Withdrawal } from '../types'
import { useConfirm } from '../../components/confirm'

type Loaded = { key: string; user?: AdminUserDetail; error?: string }

// ユーザー詳細・アカウント停止／停止解除（運営者専用）
// The detail view is recorded in the operator action log on the server.
export function AdminUserDetailPage() {
  const { id = '' } = useParams()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState('')

  useEffect(() => {
    api
      .get<{ user: AdminUserDetail }>(`/api/admin/users/${id}`)
      .then((data) => setLoaded({ key, user: data.user }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  const reload = (message: string) => {
    setFlash(message)
    setVersion((v) => v + 1)
  }

  const user = loaded?.user
  if (!loaded || (!user && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!user) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/users">ユーザー一覧へ</Link>
      </>
    )
  }

  const r = user.seller_requirements
  return (
    <>
      <p className="meta">
        <Link to="/admin/users">← ユーザー一覧</Link>
      </p>
      <div className="page-title-row">
        <h1>
          {user.nickname ?? '（ニックネーム未設定）'} <span className="muted">#{user.id}</span>
        </h1>
        <span className={ACCOUNT_STATUS_BADGE[user.status]}>{ACCOUNT_STATUS_LABELS[user.status]}</span>
      </div>
      <Alert kind="success">{flash}</Alert>

      {user.withdrawal && <WithdrawalRecord withdrawal={user.withdrawal} />}

      <div className="admin-columns">
        <section className="card">
          <h2>プロフィール</h2>
          {user.status === 'erased' && (
            <p className="muted">保存期間を過ぎたため、個人情報（メールアドレス・ニックネーム・生年月日など）は削除済みです。</p>
          )}
          <dl className="details">
            {user.status === 'erased' ? null : user.personal_info_visible ? (
              <>
                <dt>メールアドレス</dt>
                <dd className="break">{user.email_address}</dd>
                <dt>生年月日</dt>
                <dd>
                  {user.birth_date}（{user.age}歳）
                </dd>
              </>
            ) : (
              <>
                <dt>個人情報</dt>
                <dd className="muted">閲覧権限がないため表示されません</dd>
              </>
            )}
            <dt>メール確認</dt>
            <dd>{user.email_verified ? '確認済み' : '未確認'}</dd>
            <dt>登録日</dt>
            <dd>{formatDateTime(user.registered_at)}</dd>
            <dt>トレーニング歴</dt>
            <dd>
              {user.training_started_on ? (
                `${user.training_started_on.replace('-', '年')}月から（${user.training_years}年）`
              ) : (
                <span className="muted">—</span>
              )}
            </dd>
            <dt>自己紹介</dt>
            <dd className="pre-wrap">{user.bio || <span className="muted">未設定</span>}</dd>
          </dl>
        </section>

        <section className="card">
          <h2>販売者条件・プログラム</h2>
          <dl className="details">
            <dt>{r.age.required}歳以上</dt>
            <dd>{r.age.met ? '満たす' : '満たさない'}</dd>
            <dt>歴{r.training_years.required}年以上</dt>
            <dd>{r.training_years.met ? '満たす' : '満たさない'}</dd>
            <dt>本人確認</dt>
            <dd>
              {r.identity_verification.status === 'verified_demo'
                ? `確認済み（デモ）${r.identity_verification.verified_at ? `：${formatDateTime(r.identity_verification.verified_at)}` : ''}`
                : r.identity_verification.status === 'unverified'
                  ? '未確認（デモの本人確認が未完了）'
                  : '未実施（サービス未選定）'}
            </dd>
            <dt>プログラム</dt>
            <dd>
              {user.programs.total}件（販売中 {user.programs.published} / 販売停止中 {user.programs.suspended} / 運営の非公開{' '}
              {user.programs.admin_hidden}・販売停止 {user.programs.admin_suspended}・公開終了 {user.programs.admin_ended} / 下書き{' '}
              {user.programs.draft}）
            </dd>
          </dl>
          <div className="button-row button-row-wrap">
            <Link className="button secondary small" to={`/admin/orders?buyer_id=${user.id}`}>
              購入履歴（デモ注文）
            </Link>
            <Link className="button secondary small" to={`/admin/orders?seller_id=${user.id}`}>
              販売履歴（デモ注文）
            </Link>
            <Link className="button secondary small" to={`/admin/reviews?author_id=${user.id}`}>
              投稿したレビュー
            </Link>
            <Link className="button secondary small" to={`/admin/programs?seller_id=${user.id}`}>
              販売したプログラム（商品管理）
            </Link>
          </div>
          <h3 className="sub-heading">通報状況</h3>
          <dl className="details">
            <dt>このユーザーへの通報</dt>
            <dd>
              {user.reports.about_user.total}件（未対応 {user.reports.about_user.open}件）
            </dd>
            <dt>プログラムへの通報</dt>
            <dd>
              {user.reports.about_programs.total}件（未対応 {user.reports.about_programs.open}件）
            </dd>
            <dt>レビューへの通報</dt>
            <dd>
              {user.reports.about_reviews.total}件（未対応 {user.reports.about_reviews.open}件）
            </dd>
            <dt>このユーザーが出した通報</dt>
            <dd>{user.reports.submitted}件</dd>
          </dl>
          <div className="button-row button-row-wrap">
            <Link className="button secondary small" to={`/admin/reports?reported_user_id=${user.id}`}>
              このユーザーに関する通報
            </Link>
            <Link className="button secondary small" to={`/admin/reports?reporter_id=${user.id}`}>
              このユーザーが出した通報
            </Link>
          </div>
        </section>
      </div>

      {user.withdrawal ? (
        <section className="card">
          <h2>アカウント停止・解除・退会処理</h2>
          <p className="muted">退会済みのため、停止・解除・退会処理はできません。</p>
        </section>
      ) : !user.can_manage ? (
        <section className="card">
          <h2>アカウント停止・解除</h2>
          {user.active_suspension && (
            <p>
              {formatDate(user.active_suspension.starts_at)} から停止中／期限：
              {user.active_suspension.ends_at ? formatDateTime(user.active_suspension.ends_at) : 'なし（解除まで）'}
            </p>
          )}
          <p className="muted">あなたにはユーザーの停止・解除を行う権限がありません。</p>
        </section>
      ) : user.active_suspension ? (
        <UnsuspendForm userId={user.id} suspension={user.active_suspension} onDone={reload} />
      ) : (
        <SuspendForm userId={user.id} onDone={reload} />
      )}

      {!user.withdrawal &&
        (user.can_manage ? (
          <WithdrawForm userId={user.id} blockers={user.withdrawal_blockers} published={user.programs.published} onDone={reload} />
        ) : (
          <section className="card">
            <h2>退会処理</h2>
            <p className="muted">あなたには退会処理を行う権限がありません（ユーザーの停止・解除と同じ権限が必要です）。</p>
          </section>
        ))}

      <section className="card" id="change-history">
        <h2>ユーザー情報の変更履歴</h2>
        <p className="hint">本人が変えた項目の名前と日時だけを記録しています（変更前・変更後の内容は残しません）。退会から1年後に削除されます。</p>
        {user.change_history.length === 0 ? (
          <p className="muted">変更履歴はありません。</p>
        ) : (
          <ul className="history">
            {user.change_history.map((h) => (
              <li key={`${h.changed_at}-${h.fields.join()}`}>
                {formatDateTime(h.changed_at)}：{h.labels.join('・')}
              </li>
            ))}
          </ul>
        )}
      </section>

      <section className="card">
        <h2>停止履歴</h2>
        {user.suspensions.length === 0 ? (
          <p className="muted">停止履歴はありません。</p>
        ) : (
          <ul className="history">
            {user.suspensions.map((s) => (
              <li key={s.id}>
                <div>
                  <strong>停止</strong> {formatDateTime(s.starts_at)}（{s.suspended_by}）
                  {s.in_effect && <span className="badge ng">適用中</span>}
                </div>
                <div className="pre-wrap">
                  利用者向けの理由：{s.user_reason ?? <span className="muted">（記録なし：仕様変更前の停止）</span>}
                </div>
                {s.internal_note && <div className="pre-wrap muted">運営内部メモ：{s.internal_note}</div>}
                <div className="muted">期限：{s.ends_at ? formatDateTime(s.ends_at) : 'なし（解除まで）'}</div>
                {s.lifted_at && (
                  <div>
                    <strong>解除</strong> {formatDateTime(s.lifted_at)}（{s.lifted_by}）／理由：{s.lift_reason}
                  </div>
                )}
              </li>
            ))}
          </ul>
        )}
      </section>
    </>
  )
}

// 退会の記録（W10）：いつ・本人か運営か・運営の理由と処理者・個人情報の削除予定（W7, W8）
function WithdrawalRecord({ withdrawal: w }: { withdrawal: Withdrawal }) {
  return (
    <section className="card withdrawal-record">
      <h2>退会</h2>
      <dl className="details">
        <dt>退会日時</dt>
        <dd>{formatDateTime(w.withdrawn_at)}</dd>
        <dt>種類</dt>
        <dd>{w.kind_label}</dd>
        {w.kind === 'admin' && (
          <>
            <dt>処理者</dt>
            <dd>{w.withdrawn_by ?? '—'}</dd>
            <dt>理由</dt>
            <dd className="pre-wrap">{w.reason}</dd>
          </>
        )}
        <dt>個人情報・メモ</dt>
        <dd>
          {w.personal_data_erased_at
            ? `削除済み（${formatDateTime(w.personal_data_erased_at)}）`
            : `保存期間中（${formatDateTime(w.personal_data_erasable_at)} 以降に削除）`}
        </dd>
      </dl>
    </section>
  )
}

// 運営の退会処理（W10）：理由は必須・確認ダイアログあり。返金審査中は行えない（W3）。
function WithdrawForm({ userId, blockers, published, onDone }: {
  userId: number
  blockers: string[]
  published: number
  onDone: (msg: string) => void
}) {
  const confirm = useConfirm()
  const [reason, setReason] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!(await confirm({ message: 
      'このユーザーの退会処理を行いますか？\n' +
        'ログイン中の端末はすべてログアウトされ、今後ログインできなくなります。販売中のプログラムは販売停止になり、本人にメールで通知されます。\nこの操作は取り消せません。',
    confirmLabel: '退会処理を行う', danger: true }))) return
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(`/api/admin/users/${userId}/withdrawal`, { reason })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('退会処理を行えませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>退会処理</h2>
      <ul className="hint-list">
        <li>すべての端末でログアウトされ、ログイン・購入したプログラムとトレーニングメモの閲覧ができなくなります。</li>
        <li>販売中のプログラム（現在 {published}件）は販売停止になります。購入済みの方は購入時点の内容を引き続き閲覧できます。</li>
        <li>レビュー・デモ注文・返金・通報などの記録は残ります。返金は行われません。</li>
        <li>個人情報とトレーニングメモは保存期間（1か所の設定値）を過ぎると自動で削除されます。</li>
      </ul>
      {blockers.length > 0 ? (
        <Alert kind="error">
          {blockers.map((b) => (
            <p key={b}>{b}</p>
          ))}
        </Alert>
      ) : (
        <>
          <Alert kind="error">{message}</Alert>
          <TextAreaField
            label="退会処理の理由（必須）"
            name="reason"
            rows={3}
            maxLength={1000}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            errors={errors}
            hint="本人への通知メールにそのまま記載され、操作履歴にも残ります。"
          />
          <button type="submit" className="button danger-solid" disabled={busy || !reason.trim()}>
            {busy ? '処理中…' : '退会処理を行う'}
          </button>
        </>
      )}
    </form>
  )
}

function SuspendForm({ userId, onDone }: { userId: number; onDone: (msg: string) => void }) {
  const confirm = useConfirm()
  const [userReason, setUserReason] = useState('')
  const [internalNote, setInternalNote] = useState('')
  const [endsAt, setEndsAt] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!(await confirm({ message: 'このユーザーのアカウントを停止しますか？\nログイン中の端末はすべてログアウトされ、本人にメールで通知されます。', confirmLabel: '停止する', danger: true }))) return
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(`/api/admin/users/${userId}/suspension`, {
        user_reason: userReason,
        internal_note: internalNote,
        // datetime-local has no time zone: send it as an absolute time.
        ends_at: endsAt ? new Date(endsAt).toISOString() : null,
      })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('停止できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>アカウント停止</h2>
      <Alert kind="error">{message}</Alert>
      <TextAreaField
        label="利用者向けの停止理由（必須）"
        name="user_reason"
        rows={3}
        maxLength={1000}
        value={userReason}
        onChange={(e) => setUserReason(e.target.value)}
        errors={errors}
        hint="本人への通知メールにそのまま記載されます。本人が読んで分かる表現で書いてください。"
      />
      <TextAreaField
        label="運営内部メモ（任意）"
        name="internal_note"
        rows={2}
        maxLength={1000}
        value={internalNote}
        onChange={(e) => setInternalNote(e.target.value)}
        errors={errors}
        hint="運営画面にだけ表示され、通知メールには記載されません。"
      />
      <Field
        label="停止期限（任意）"
        name="ends_at"
        type="datetime-local"
        value={endsAt}
        onChange={(e) => setEndsAt(e.target.value)}
        errors={errors}
        hint="空欄の場合は、運営者が解除するまで停止が続きます。期限を過ぎると自動的に利用可能に戻ります。"
      />
      <button type="submit" className="button danger-solid" disabled={busy || !userReason.trim()}>
        {busy ? '処理中…' : 'アカウントを停止する'}
      </button>
    </form>
  )
}

function UnsuspendForm({ userId, suspension, onDone }: { userId: number; suspension: Suspension; onDone: (msg: string) => void }) {
  const confirm = useConfirm()
  const [reason, setReason] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!(await confirm({ message: 'このユーザーの停止を解除しますか？本人にメールで通知されます。', confirmLabel: '解除する' }))) return
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.delete<{ message: string }>(`/api/admin/users/${userId}/suspension`, { reason })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('停止を解除できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>停止中</h2>
      <p>
        {formatDate(suspension.starts_at)} から停止中（{suspension.suspended_by}）／期限：
        {suspension.ends_at ? formatDateTime(suspension.ends_at) : 'なし'}
      </p>
      <p className="pre-wrap">
        利用者向けの理由：{suspension.user_reason ?? <span className="muted">（記録なし：仕様変更前の停止）</span>}
      </p>
      {suspension.internal_note && <p className="pre-wrap muted">運営内部メモ：{suspension.internal_note}</p>}
      <Alert kind="error">{message}</Alert>
      <TextAreaField
        label="解除理由（必須）"
        name="reason"
        rows={3}
        maxLength={1000}
        value={reason}
        onChange={(e) => setReason(e.target.value)}
        errors={errors}
      />
      <button type="submit" className="button" disabled={busy || !reason.trim()}>
        {busy ? '処理中…' : '停止を解除する'}
      </button>
    </form>
  )
}
