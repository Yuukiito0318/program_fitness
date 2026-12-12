import { useState } from 'react'
import { Link, useLocation } from 'react-router'
import { useAuth } from '../auth/AuthContext'
import { Avatar } from '../components/Avatar'
import { Alert } from '../components/Form'
import { api, ApiError, apiUrl } from '../lib/api'
import type { CurrentUser, MessageResponse } from '../types/user'
import { useConfirm } from '../components/confirm'

export function ProfilePage() {
  const { user } = useAuth()
  const location = useLocation()
  const flash = (location.state as { flash?: string } | null)?.flash
  if (!user) return null

  return (
    <>
      <h1>マイページ</h1>
      <Alert kind="success">{flash}</Alert>
      {!user.email_verified && <EmailVerificationNotice />}

      <section className="card">
        <h2>プロフィール</h2>
        <AvatarEditor user={user} />
        <dl className="details">
          <dt>ニックネーム</dt>
          <dd>{user.nickname ?? <span className="muted">未設定</span>}</dd>
          <dt>自己紹介</dt>
          <dd className="pre-wrap">{user.bio || <span className="muted">未設定</span>}</dd>
          <dt>生年月日</dt>
          <dd>
            {formatDate(user.birth_date)}（{user.age}歳）
          </dd>
          <dt>トレーニング歴</dt>
          <dd>
            {formatMonth(user.training_started_on)}から（{user.training_years}年）
          </dd>
        </dl>
        <Link className="button" to="/profile/edit">
          プロフィールを編集
        </Link>
      </section>

      <SellerRequirements user={user} />

      <section className="card">
        <h2>アカウント</h2>
        <dl className="details">
          <dt>メールアドレス</dt>
          <dd>
            {user.email_address}{' '}
            <span className={user.email_verified ? 'badge ok' : 'badge ng'}>
              {user.email_verified ? '確認済み' : '未確認'}
            </span>
          </dd>
          {user.unconfirmed_email && (
            <>
              <dt>変更の確認待ち</dt>
              <dd className="break">
                {user.unconfirmed_email}
                <div className="hint">新しいアドレスに届いたメールのリンクを開くと、変更が完了します。</div>
              </dd>
            </>
          )}
        </dl>
        <div className="button-row button-row-wrap">
          <Link className="button secondary" to="/profile/email">
            メールアドレスを変更
          </Link>
          <Link className="button secondary" to="/profile/password">
            パスワードを変更
          </Link>
        </div>
      </section>

      <section className="card">
        <h2>購入・返金（デモ）</h2>
        <p className="hint">購入したプログラムの確認と返金申請、販売したプログラムの売上と返金申請の確認ができます。</p>
        <div className="button-row button-row-wrap">
          <Link className="button secondary" to="/purchases">
            購入履歴
          </Link>
          <Link className="button secondary" to="/sales">
            売上
          </Link>
          <Link className="button secondary" to="/sales/refunds">
            販売したプログラムの返金申請
          </Link>
        </div>
      </section>

      <section className="card">
        <h2>お問い合わせ・通報</h2>
        <p className="hint">運営へのお問い合わせと、これまでのお問い合わせ・返信、通報した内容の対応状況を確認できます。</p>
        <div className="button-row button-row-wrap">
          <Link className="button secondary" to="/inquiries">
            お問い合わせ一覧
          </Link>
          <Link className="button secondary" to="/reports">
            通報した内容
          </Link>
        </div>
      </section>

      <section className="card">
        <h2>トレーニングメモのダウンロード</h2>
        <p className="hint">
          これまでのトレーニングメモを CSV ファイル（Excel で開けます）でダウンロードできます。退会すると、メモは閲覧できなくなります。
        </p>
        <a className="button secondary" href={TRAINING_LOG_CSV_URL} download>
          トレーニングメモを CSV でダウンロード
        </a>
      </section>

      <section className="card">
        <h2>退会</h2>
        <p className="hint">退会すると、ログイン・購入したプログラムとトレーニングメモの閲覧ができなくなります。</p>
        <Link className="button danger-outline" to="/withdrawal">
          退会について確認する
        </Link>
      </section>
    </>
  )
}

const TRAINING_LOG_CSV_URL = apiUrl('/api/my/training_logs/export')

// Spec: プロフィールで販売条件の確認状態を表示する。
// Seller conditions: 18歳以上・トレーニング歴3年以上・メール確認済み（S2）・本人確認済み。
// Identity verification is a DEMO (S1): development only, records only the time, no documents.
function SellerRequirements({ user }: { user: CurrentUser }) {
  const { setUser } = useAuth()
  const r = user.seller_requirements
  const iv = r.identity_verification
  const [result, setResult] = useState<{ kind: 'success' | 'error'; message: string } | null>(null)
  const [busy, setBusy] = useState(false)

  const toggleIdentity = async (verify: boolean) => {
    setBusy(true)
    try {
      const data = verify
        ? await api.post<{ message: string; user: CurrentUser }>('/api/my/identity_verification_demo')
        : await api.delete<{ message: string; user: CurrentUser }>('/api/my/identity_verification_demo')
      setUser(data.user)
      setResult({ kind: 'success', message: data.message })
    } catch (error) {
      setResult({ kind: 'error', message: error instanceof ApiError ? error.message : '処理に失敗しました。' })
    } finally {
      setBusy(false)
    }
  }

  const badge = (met: boolean, yes = '満たす', no = '満たさない') => (
    <span className={met ? 'badge ok' : 'badge ng'}>{met ? yes : no}</span>
  )

  return (
    <section className="card">
      <h2>販売条件の確認状態</h2>
      <div className="row">
        <span>{r.age.required}歳以上</span>
        {badge(r.age.met)}
      </div>
      <div className="row">
        <span>トレーニング歴{r.training_years.required}年以上</span>
        {badge(r.training_years.met)}
      </div>
      <div className="row">
        <span>メールアドレスの確認</span>
        {badge(r.email_verified.met, '確認済み', '未確認')}
      </div>
      <div className="row">
        <span>本人確認</span>
        {iv.status === 'verified_demo' ? (
          <span className="badge ok">確認済み（デモ）</span>
        ) : iv.status === 'unverified' ? (
          <span className="badge ng">未確認</span>
        ) : (
          <span className="badge pending">準備中</span>
        )}
      </div>
      {result && <p className={result.kind === 'error' ? 'error' : 'hint'}>{result.message}</p>}
      {iv.demo_available ? (
        <div className="alert alert-info">
          <p>デモのため実際の本人確認は行われません。身分証などは不要です（確認した日時だけを記録します）。</p>
          {iv.status === 'verified_demo' ? (
            <button type="button" className="button secondary small" onClick={() => toggleIdentity(false)} disabled={busy}>
              本人確認（デモ）を取り消す
            </button>
          ) : (
            <button type="button" className="button small" onClick={() => toggleIdentity(true)} disabled={busy}>
              本人確認を完了したことにする（デモ）
            </button>
          )}
        </div>
      ) : (
        <p className="hint">プログラムの販売には本人確認が必要です。本人確認サービスは準備中のため、現在は販売を開始できません。</p>
      )}
      <p className="hint">
        {r.ready_to_sell
          ? '販売者の条件をすべて満たしています。マイプログラムのプレビューから販売を開始できます。'
          : '販売を開始するには、上記の条件をすべて満たす必要があります。'}
      </p>
    </section>
  )
}

// プロフィール画像の登録・変更・削除（1-2）。JPEG・PNG・WebP、2MBまで（サーバーでも確認する）。
function AvatarEditor({ user }: { user: CurrentUser }) {
  const confirm = useConfirm()
  const { setUser } = useAuth()
  const [result, setResult] = useState<{ kind: 'success' | 'error'; message: string } | null>(null)
  const [busy, setBusy] = useState(false)

  const choose = async (file: File | undefined) => {
    if (!file) return
    if (file.size > 2 * 1024 * 1024) {
      setResult({ kind: 'error', message: '画像は2MBまでです。' })
      return
    }
    setBusy(true)
    try {
      const form = new FormData()
      form.append('avatar', file)
      const data = await api.upload<{ message: string; user: CurrentUser }>('/api/my/avatar', form)
      setUser(data.user)
      setResult({ kind: 'success', message: data.message })
    } catch (e) {
      const message = e instanceof ApiError ? (e.fieldErrors.avatar?.[0] ?? e.message) : '登録できませんでした。'
      setResult({ kind: 'error', message })
    } finally {
      setBusy(false)
    }
  }

  const remove = async () => {
    if (!(await confirm({ message: 'プロフィール画像を削除しますか？', confirmLabel: '削除する', danger: true }))) return
    setBusy(true)
    try {
      const data = await api.delete<{ message: string; user: CurrentUser }>('/api/my/avatar')
      setUser(data.user)
      setResult({ kind: 'success', message: data.message })
    } catch (e) {
      setResult({ kind: 'error', message: e instanceof ApiError ? e.message : '削除できませんでした。' })
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="avatar-editor">
      <div className="avatar-row">
        <Avatar url={user.avatar_url} name={user.nickname} size={72} />
        <div>
          <label className="button secondary small avatar-upload">
            {user.avatar_url ? '画像を変更' : '画像を登録'}
            <input type="file" accept="image/jpeg,image/png,image/webp" disabled={busy}
              onChange={(e) => {
                void choose(e.target.files?.[0])
                e.target.value = ''
              }} />
          </label>
          {user.avatar_url && (
            <button type="button" className="link-button avatar-remove" onClick={remove} disabled={busy}>
              画像を削除
            </button>
          )}
          <p className="hint">JPEG・PNG・WebP、2MBまで。</p>
        </div>
      </div>
      {result && <p className={result.kind === 'error' ? 'error' : 'hint'}>{result.message}</p>}
    </div>
  )
}

function EmailVerificationNotice() {
  const [result, setResult] = useState<{ kind: 'success' | 'error'; message: string } | null>(null)
  const [sending, setSending] = useState(false)

  const resend = async () => {
    setSending(true)
    try {
      const data = await api.post<MessageResponse>('/api/email_verification/resend')
      setResult({ kind: 'success', message: data.message })
    } catch (error) {
      setResult({ kind: 'error', message: error instanceof ApiError ? error.message : '送信に失敗しました。' })
    } finally {
      setSending(false)
    }
  }

  return (
    <div className="alert alert-info">
      <p>メールアドレスが未確認です。登録時に送信したメールのリンクを開いて確認してください。</p>
      {result && <p className={result.kind === 'error' ? 'error' : ''}>{result.message}</p>}
      <button type="button" className="button secondary small" onClick={resend} disabled={sending}>
        {sending ? '送信中…' : '確認メールを再送'}
      </button>
    </div>
  )
}

function formatDate(iso: string) {
  const [y, m, d] = iso.split('-').map(Number)
  return `${y}年${m}月${d}日`
}

function formatMonth(yyyymm: string) {
  const [y, m] = yyyymm.split('-').map(Number)
  return `${y}年${m}月`
}
