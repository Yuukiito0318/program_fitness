import { useState } from 'react'
import { Link } from 'react-router'
import type { CurrentUser } from '../../../types/user'
import { CATEGORY_LABELS, formatDuration, formatPrice, isWellnessGenre, type PublicProgramDetail } from '../../../types/program'
import { WellnessNotice } from '../../../components/WellnessNotice'
import { feeBreakdown } from '../demoValidation'

type Props = {
  program: PublicProgramDetail
  user: CurrentUser | null | undefined
  onNext: () => void
  onCancel: () => void
}

// 1. 購入内容の確認
export function ConfirmStep({ program, user, onNext, onCancel }: Props) {
  const [agreed, setAgreed] = useState(false)
  const price = program.price ?? 0
  const { platformFee, sellerShare } = feeBreakdown(price)
  const duration = formatDuration(program.duration_value, program.duration_unit)
  // D6: 筋トレ = 18歳以上・トレーニング歴3年以上 / ダイエット・健康 = 18歳以上だけ（サーバーでも同じ判定）
  const wellness = isWellnessGenre(program.genre)
  const eligible = user?.seller_requirements
    ? user.seller_requirements.age.met && (wellness || user.seller_requirements.training_years.met)
    : null
  const requirements = program.purchase_requirements_label

  return (
    <>
      <h1 className="demo-title">購入内容の確認</h1>

      <section className="card demo-summary">
        <div className="tags">
          <span className="tag genre-tag">{program.genre_label}</span>
          {program.category && <span className="tag">{CATEGORY_LABELS[program.category]}</span>}
          {duration && <span className="tag">{duration}</span>}
          {program.split_method && <span className="tag">{program.split_method}</span>}
        </div>
        <h2 className="demo-program-title">{program.title}</h2>
        <p className="muted">
          販売者：{program.creator.nickname ?? '名前未設定'}
          {program.creator.training_years !== null && `（トレーニング歴${program.creator.training_years}年）`}
        </p>
        {program.wellness_notice && <WellnessNotice text={program.wellness_notice} />}

        <dl className="demo-amounts">
          <div>
            <dt>商品価格</dt>
            <dd>{formatPrice(price)}</dd>
          </div>
          <div>
            <dt>購入者の手数料</dt>
            <dd>0円</dd>
          </div>
          <div className="total">
            <dt>お支払い合計（税込）</dt>
            <dd>{formatPrice(price)}</dd>
          </div>
        </dl>

        <details className="demo-details">
          <summary>手数料の内訳（参考）</summary>
          <p className="hint">購入者が支払うのは商品価格のみです。内訳は運営と販売者の間の配分です。</p>
          <dl className="demo-amounts small">
            <div>
              <dt>運営手数料（8%・1円未満切り捨て）</dt>
              <dd>{formatPrice(platformFee)}</dd>
            </div>
            <div>
              <dt>販売者の売上分</dt>
              <dd>{formatPrice(sellerShare)}</dd>
            </div>
          </dl>
          <p className="hint">販売者の受取額は、売上分から決済サービスの処理手数料を差し引いた金額になります。</p>
        </details>
      </section>

      <section className="card">
        <h2>購入条件</h2>
        <p>
          {wellness
            ? `${program.genre_label}のプログラムは、${requirements}の方が購入できます（トレーニング歴は問いません）。`
            : `筋トレのプログラムは、${requirements}の方が購入できます。`}
        </p>
        {user && eligible && <p className="demo-ok">✓ 購入条件（{requirements}）を満たしています。</p>}
        {user && eligible === false && (
          <p className="demo-warn">
            購入条件（{requirements}）を満たしていないため、手続きを完了してもデモ注文は作成されません。操作の流れのみ体験できます。
          </p>
        )}
        {user && !user.email_verified && (
          <p className="demo-warn">
            メールアドレスの確認が済んでいないため、手続きを完了してもデモ注文は作成されません（流れは体験できます）。<Link to="/profile">マイページ</Link>から確認メールを再送できます。
          </p>
        )}
        <p className="hint">最終的な判定はサーバーで行います。条件を満たさない場合は、完了画面に理由を表示します。</p>
      </section>

      <section className="card">
        <h2>購入前にご確認ください</h2>
        <details className="demo-details">
          <summary>返金条件（要約）</summary>
          <ul className="demo-list">
            <li>返金申請は購入完了から72時間以内に、理由を添えて行えます。72時間を過ぎた申請は原則受け付けません。</li>
            <li>申請は販売者を経て運営が審査し、運営が最終判断します。</li>
            <li>承認された場合は商品代金を全額返金します。返金手数料はかかりません。</li>
            <li>審査中はプログラムを閲覧できません。否認された場合は閲覧を再開できます。</li>
            <li>クレジットカードは元の決済へ、コンビニ決済は決済サービスが案内する方法で返金します。</li>
          </ul>
        </details>
        <details className="demo-details">
          <summary>利用規約・購入時の注意（要約）</summary>
          <ul className="demo-list">
            <li>購入したプログラムの内容は、購入時点の内容のまま閲覧できます。</li>
            <li>プログラムの無断での複製・転載・配布は禁止です。</li>
            <li>コンビニ決済は、お支払いが完了するまで購入完了になりません。</li>
          </ul>
        </details>
        <p className="hint">
          ※ デモ用の要約です。全文（デモ用の仮の文章）：<Link to="/terms">利用規約</Link>・<Link to="/tokushoho">特定商取引法に基づく表示</Link>
        </p>
        <label className="demo-check">
          <input type="checkbox" checked={agreed} onChange={(e) => setAgreed(e.target.checked)} />
          <span>上記の返金条件と利用規約（要約）を確認しました</span>
        </label>
      </section>

      <div className="demo-actions">
        <button type="button" className="button secondary" onClick={onCancel}>
          プログラム詳細に戻る
        </button>
        <button type="button" className="button" onClick={onNext} disabled={!agreed}>
          支払い方法を選ぶ
        </button>
      </div>
    </>
  )
}
