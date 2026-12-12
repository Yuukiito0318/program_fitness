import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatPrice, type ProgramDetail, type SaleCheck, type SaleState } from '../../types/program'
import { ProgramContentPreview } from './ProgramContentPreview'
import { SaleChecklist } from './SaleChecklist'
import './program-sale.css'

// 販売開始の最終確認（/my/programs/:id/sale）。購入者に表示される内容・販売価格・注意事項を確認し、同意してから販売開始。
// The server checks every condition again (S3). No real sale or payment happens (demo).
export function ProgramSaleConfirmPage() {
  const { id } = useParams()
  const navigate = useNavigate()
  const [program, setProgram] = useState<ProgramDetail | null>(null)
  const [sale, setSale] = useState<SaleState | null>(null)
  const [checks, setChecks] = useState<SaleCheck[] | null>(null)
  const [agreed, setAgreed] = useState(false)
  // D8: ダイエット・健康のプログラムだけの同意（サーバーでも確認する）
  const [agreedNoClaims, setAgreedNoClaims] = useState(false)
  const [error, setError] = useState('')
  const [sending, setSending] = useState(false)

  useEffect(() => {
    Promise.all([api.get<{ program: ProgramDetail }>(`/api/my/programs/${id}`), api.get<SaleState>(`/api/my/programs/${id}/sale`)])
      .then(([p, s]) => {
        setProgram(p.program)
        setSale(s)
        setChecks(s.start_checks)
      })
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [id])

  const handleStart = async () => {
    setError('')
    setSending(true)
    try {
      const data = await api.post<{ message: string }>(`/api/my/programs/${id}/sale`, { agreed, agreed_no_claims: agreedNoClaims })
      navigate(`/my/programs/${id}`, { state: { flash: data.message } })
    } catch (e) {
      if (e instanceof ApiError) {
        setError(e.message)
        if (Array.isArray(e.payload.checks)) setChecks(e.payload.checks as SaleCheck[])
      } else setError('販売開始に失敗しました。')
      window.scrollTo(0, 0)
    } finally {
      setSending(false)
    }
  }

  if (error && !program) {
    return (
      <>
        <Alert kind="error">{error}</Alert>
        <Link to="/my/programs">マイプログラムへ戻る</Link>
      </>
    )
  }
  if (!program || !sale || !checks) return <p className="muted">読み込み中…</p>

  if (program.status !== 'draft') {
    return (
      <>
        <h1>販売開始の最終確認</h1>
        <Alert kind="info">このプログラムは下書きではないため、販売開始の手続きはできません（現在：{program.status_label}）。</Alert>
        <Link to={`/my/programs/${program.id}`}>プレビューに戻る</Link>
      </>
    )
  }

  const unmet = checks.filter((c) => c.key !== 'agreed' && c.key !== 'agreed_no_claims' && !c.met)
  const needsNoClaims = sale.no_claims_agreement !== null

  return (
    <>
      <p className="meta">
        <Link to={`/my/programs/${program.id}`}>← プレビューに戻る</Link>
      </p>
      <h1>販売開始の最終確認</h1>
      <p className="demo-sale-note">デモのため、実際の販売・決済は行われません。</p>
      <Alert kind="error">{error}</Alert>

      <section className="card">
        <h2>販売開始の条件</h2>
        <SaleChecklist checks={checks} programId={program.id} />
        {unmet.length > 0 && <p className="hint">すべての条件を満たすと、販売を開始できます。</p>}
      </section>

      <section className="card">
        <h2>販売価格</h2>
        <p className="program-price">{formatPrice(program.price) ?? '未設定'}</p>
      </section>

      <h2 className="section-heading">購入者に表示される内容</h2>
      <div className="sale-preview-frame">
        <ProgramContentPreview program={program} showStatus={false} />
      </div>

      <section className="card">
        <h2>販売開始前の注意事項</h2>
        <ul className="sale-notes">
          <li>購入者が1人でもいると、このプログラムの内容は変更できなくなります（下書きに戻すこともできません）。</li>
          <li>購入者には、購入した時点の内容が固定して表示されます。販売後に内容を変えても、購入済みの方の内容は変わりません。</li>
          <li>購入者の画面には、購入者のニックネームと注文番号の一部の透かしと、「無断での複製・転載・配布を禁止します」が表示されます。</li>
          <li>デモのため、実際の販売・決済は行われません。</li>
          {needsNoClaims && (
            <li>
              {sale.genre_label}のプログラムには、購入者の画面に「医療行為ではありません。持病や体調に不安がある人は、医師に相談してから始めてください。」と表示されます。運営による販売前の審査はありませんが、問題があれば通報と運営の商品管理で対応します。
            </li>
          )}
        </ul>
        <label className="sale-agree">
          <input type="checkbox" checked={agreed} onChange={(e) => setAgreed(e.target.checked)} />
          <span>上記の内容と、購入者に表示される内容を確認しました</span>
        </label>
        {needsNoClaims && (
          <label className="sale-agree">
            <input type="checkbox" checked={agreedNoClaims} onChange={(e) => setAgreedNoClaims(e.target.checked)} />
            <span>{sale.no_claims_agreement}</span>
          </label>
        )}
        <div className="button-row">
          <Link className="button secondary" to={`/my/programs/${program.id}`}>
            キャンセル
          </Link>
          <button type="button" className="button" disabled={!agreed || (needsNoClaims && !agreedNoClaims) || unmet.length > 0 || sending} onClick={handleStart}>
            {sending ? '処理中…' : '販売を開始する'}
          </button>
        </div>
      </section>
    </>
  )
}
