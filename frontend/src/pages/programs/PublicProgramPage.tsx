import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router'
import { Avatar } from '../../components/Avatar'
import { Alert } from '../../components/Form'
import { FavoriteButton } from '../../components/FavoriteButton'
import { api, ApiError } from '../../lib/api'
import { ReportButton } from '../../components/ReportButton'
import { ProgramReviews } from './ProgramReviews'
import { WellnessNotice } from '../../components/WellnessNotice'
import {
  CATEGORY_LABELS,
  formatDateTime,
  formatDuration,
  formatPrice,
  type PublicProgramDetail,
} from '../../types/program'

type State = { id: string; program?: PublicProgramDetail; error?: string }

// 公開中プログラムの詳細（購入前）。仕様：内容、対象者、必要な器具、販売者情報、価格。
// Per-exercise details (sets/reps/weight) are not shown before purchase. Only programs on sale reach this page
// (others are 404), so the purchase demo link appears only for them. Purchases are demo orders (no real payment).
export function PublicProgramPage() {
  const { id = '' } = useParams()
  const [state, setState] = useState<State | null>(null)

  useEffect(() => {
    api
      .get<{ program: PublicProgramDetail }>(`/api/programs/${id}`)
      .then((data) => setState({ id, program: data.program }))
      .catch((e: unknown) => setState({ id, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id])

  if (state?.id !== id) return <p className="muted">読み込み中…</p>
  if (!state.program) {
    return (
      <>
        <Alert kind="error">{state.error}</Alert>
        <Link to="/programs">プログラムを探す</Link>
      </>
    )
  }

  const p = state.program
  const duration = formatDuration(p.duration_value, p.duration_unit)

  return (
    <>
      <p className="meta">
        <Link to="/programs">← プログラムを探す</Link>
      </p>

      <article className="card">
        <div className="tags">
          <span className="tag genre-tag">{p.genre_label}</span>
          {p.category && <span className="tag">{CATEGORY_LABELS[p.category]}</span>}
          {duration && <span className="tag">{duration}</span>}
          {p.split_method && <span className="tag">{p.split_method}</span>}
        </div>
        <h1 className="program-title">{p.title}</h1>
        <p className="program-price">{formatPrice(p.price) ?? '価格未設定'}</p>
        {p.wellness_notice && <WellnessNotice text={p.wellness_notice} />}
        <div className="program-card-actions">
          <FavoriteButton key={p.id} programId={p.id} favorited={p.favorited} />
        </div>
        <div className="purchase-demo-cta">
          <Link className="button" to={`/programs/${p.id}/purchase-demo`}>
            購入手続きを体験する（デモ）
          </Link>
          <p className="hint">購入はデモ注文として体験できます（ログインが必要です）。実際の請求・決済は発生しません。</p>
          <p className="hint">購入できるのは{p.purchase_requirements_label}の方です（メールアドレスの確認も必要です）。</p>
        </div>

        <Section title="プログラムの内容" text={p.description} />
        <Section title="対象者" text={p.target_audience} />
        <Section title="必要な器具" text={p.equipment} />
        <section className="program-section">
          <h2>構成</h2>
          <p>
            {p.days_count}日・全{p.exercises_count}種目
          </p>
          <p className="hint">各種目のセット数・回数・重量・時間・距離と、食事のメモは購入後に表示されます。</p>
        </section>
        <ReportButton target={{ target_kind: 'program', program_id: p.id }} label="このプログラムを通報する" />
      </article>

      <section className="card">
        <h2>販売者</h2>
        {p.creator.withdrawn ? (
          // W5: a withdrawn seller has no profile to show (and cannot be reported as a user any more)
          <p className="muted">{p.creator.nickname}</p>
        ) : (
          <>
            <div className="avatar-row">
              <Avatar url={p.creator.avatar_url} name={p.creator.nickname} size={56} />
              <strong>
                {p.creator.public_id ? (
                  <Link to={`/sellers/${p.creator.public_id}`}>{p.creator.nickname ?? '名前未設定'}</Link>
                ) : (
                  (p.creator.nickname ?? '名前未設定')
                )}
              </strong>
            </div>
            <dl className="details">
              <dt>ニックネーム</dt>
              <dd>{p.creator.nickname ?? <span className="muted">名前未設定</span>}</dd>
              <dt>トレーニング歴</dt>
              <dd>{p.creator.training_years}年</dd>
              <dt>自己紹介</dt>
              <dd className="pre-wrap">{p.creator.bio || <span className="muted">未設定</span>}</dd>
            </dl>
            {p.creator.public_id && (
              <Link className="button secondary" to={`/sellers/${p.creator.public_id}`}>
                販売者ページを見る
              </Link>
            )}
            <ReportButton target={{ target_kind: 'user', context: 'program_seller', program_id: p.id }} label="この販売者を通報する" />
          </>
        )}
      </section>

      <ProgramReviews programId={p.id} seller={p.creator.public_id ? { public_id: p.creator.public_id, nickname: p.creator.nickname } : undefined} />

      {p.published_at && <p className="meta">公開 {formatDateTime(p.published_at)}</p>}
    </>
  )
}

function Section({ title, text }: { title: string; text: string | null }) {
  return (
    <section className="program-section">
      <h2>{title}</h2>
      {text ? <p className="pre-wrap">{text}</p> : <p className="muted">未入力</p>}
    </section>
  )
}
