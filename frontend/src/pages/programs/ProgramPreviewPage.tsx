import { useEffect, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { ADMIN_LOCKED_STATUSES, formatDateTime, STATUS_BADGE, STATUS_LABELS, type ProgramDetail, type SaleCheck, type SaleState } from '../../types/program'
import { ProgramContentPreview } from './ProgramContentPreview'
import { SaleChecklist } from './SaleChecklist'
import './program-sale.css'
import { useConfirm } from '../../components/confirm'

// 運営の非公開・販売停止・公開終了（M7, 4-4）：区分・理由・日時・問い合わせへの案内。販売者はこの間、何も操作できない（M6）。
function AdminSuspensionNotice({ suspension }: { suspension: ProgramDetail['admin_suspension'] }) {
  const label = suspension?.label ?? '販売停止'
  return (
    <div className="alert alert-error admin-suspension-notice">
      <p>
        <strong>運営により「{label}」になっています。</strong>検索・プログラム詳細に表示されず、新しく購入できません。
        {suspension?.buyers_can_view === false ? '購入済みの方も閲覧できません。' : '購入済みの方は、これまでどおり閲覧・記録できます。'}
        この間は、販売の再開・下書きに戻す・編集・削除はできません。
        {suspension?.releasable === false && '公開終了のため、再び販売することはできません。'}
      </p>
      {suspension && (
        <>
          <p className="pre-wrap">理由：{suspension.reason}</p>
          <p>日時：{formatDateTime(suspension.suspended_at)}</p>
        </>
      )}
      <p>
        内容について確認したいことがある場合は、<Link to="/inquiries/new">運営へお問い合わせ</Link>ください。
      </p>
    </div>
  )
}

// プレビュー：購入者に表示される内容（購入前の詳細）と、販売の状態・操作（最終確認へ／販売停止／販売再開／下書きに戻す）。
// Owner only (the API returns 404 for other users' programs). The API also refuses every operation that is not allowed.
export function ProgramPreviewPage() {
  const confirm = useConfirm()
  const { id } = useParams()
  const navigate = useNavigate()
  const location = useLocation()
  const [flash, setFlash] = useState((location.state as { flash?: string } | null)?.flash ?? '')
  const [program, setProgram] = useState<ProgramDetail | null>(null)
  const [sale, setSale] = useState<SaleState | null>(null)
  const [resumeChecks, setResumeChecks] = useState<SaleCheck[] | null>(null)
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    Promise.all([
      api.get<{ program: ProgramDetail }>(`/api/my/programs/${id}`),
      api.get<SaleState>(`/api/my/programs/${id}/sale`),
    ])
      .then(([p, s]) => {
        setProgram(p.program)
        setSale(s)
      })
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [id, version])

  const run = async (action: 'suspend' | 'resume' | 'return_to_draft', confirmText?: string) => {
    if (confirmText && !(await confirm({ message: confirmText, confirmLabel: action === 'suspend' ? '販売を停止する' : '下書きに戻す', danger: action === 'suspend' }))) return
    setBusy(true)
    setError('')
    setResumeChecks(null)
    try {
      const data = await api.post<{ message: string }>(`/api/my/programs/${id}/sale/${action}`)
      setFlash(data.message)
      setVersion((v) => v + 1)
    } catch (e) {
      if (e instanceof ApiError) {
        setError(e.message)
        const checks = e.payload.checks
        if (Array.isArray(checks)) setResumeChecks(checks as SaleCheck[])
      } else setError('操作に失敗しました。')
    } finally {
      setBusy(false)
    }
  }

  const handleDelete = async () => {
    if (!program || !(await confirm({ message: `「${program.title}」を削除しますか？この操作は取り消せません。`, confirmLabel: '削除する', danger: true }))) return
    setBusy(true)
    try {
      await api.delete(`/api/my/programs/${program.id}`)
      navigate('/my/programs', { state: { flash: '下書きを削除しました。' } })
    } catch (e) {
      setError(e instanceof ApiError ? e.message : '削除に失敗しました。')
      setBusy(false)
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
  if (!program || !sale) return <p className="muted">読み込み中…</p>

  const isDraft = program.status === 'draft'

  return (
    <>
      <p className="meta">
        <Link to="/my/programs">← マイプログラム</Link>
      </p>
      <Alert kind="success">{flash}</Alert>
      <Alert kind="error">{error}</Alert>

      <section className="card sale-panel">
        <div className="sale-panel-head">
          <span className={STATUS_BADGE[program.status]}>{STATUS_LABELS[program.status]}</span>
          <span className="muted">購入者 {program.buyers_count}人（デモ注文の件数）</span>
        </div>
        {program.status === 'draft' && (
          <p>
            <strong>プレビュー（下書き）</strong>：購入者に表示される内容です。この画面はあなただけが見られます。
          </p>
        )}
        {program.status === 'published' && (
          <p>
            <strong>販売中</strong>です（デモ）。検索とプログラム詳細に表示されています。<Link to={`/programs/${program.id}`}>公開ページを見る</Link>
          </p>
        )}
        {program.status === 'suspended' && (
          <p>
            <strong>販売停止中</strong>です。検索とプログラム詳細には表示されず、新しく購入できません。購入済みの方は購入時点の内容を引き続き閲覧できます。
          </p>
        )}
        {ADMIN_LOCKED_STATUSES.includes(program.status) && <AdminSuspensionNotice suspension={program.admin_suspension} />}
        {program.buyers_count > 0 && !ADMIN_LOCKED_STATUSES.includes(program.status) && (
          <p className="hint">購入者がいるため、内容の変更・削除と、下書きに戻すことはできません。</p>
        )}

        {isDraft && sale.start_checks.length > 0 && (
          <>
            <h3 className="sub-heading">販売開始の条件</h3>
            <SaleChecklist checks={sale.start_checks} programId={program.id} />
          </>
        )}
        {resumeChecks && <SaleChecklist checks={resumeChecks} programId={program.id} />}

        <div className="sale-actions">
          {program.can_start_sale && (
            <Link className={sale.can_start_sale ? 'button' : 'button secondary'} to={`/my/programs/${program.id}/sale`}>
              販売開始の最終確認へ
            </Link>
          )}
          {program.can_suspend && (
            <button type="button" className="button danger-outline" disabled={busy}
              onClick={() => run('suspend', '販売を停止しますか？\n検索とプログラム詳細に表示されなくなり、新しく購入できなくなります。購入済みの方は引き続き閲覧できます。')}>
              販売停止
            </button>
          )}
          {program.can_resume && (
            <button type="button" className="button" disabled={busy} onClick={() => run('resume')}>
              販売再開
            </button>
          )}
          {!isDraft && (
            <button type="button" className="button secondary" disabled={busy || !program.can_return_to_draft}
              onClick={() => run('return_to_draft', '下書きに戻しますか？\n検索とプログラム詳細に表示されなくなります。販売するには、もう一度最終確認が必要です。')}>
              下書きに戻す
            </button>
          )}
        </div>
        {program.return_to_draft_blocked_reason && <p className="hint">{program.return_to_draft_blocked_reason}</p>}
        {isDraft && !sale.can_start_sale && <p className="hint">条件をすべて満たすと、最終確認から販売を開始できます。</p>}
      </section>

      {program.missing_items.length > 0 && (
        <section className="card">
          <h2>販売に向けて未入力の項目</h2>
          <ul className="missing-list">
            {program.missing_items.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </section>
      )}

      <ProgramContentPreview program={program} />

      {sale.history.length > 0 && (
        <section className="card">
          <h2>販売状態の履歴</h2>
          <ul className="history">
            {sale.history.map((h, i) => (
              <li key={i}>
                {formatDateTime(h.created_at)} {STATUS_LABELS[h.from]} → {STATUS_LABELS[h.to]}
                {h.actor_type === 'dev_command' && <span className="muted">（開発用コマンド）</span>}
                {h.actor_type === 'admin' && <span className="muted">（運営）</span>}
                {h.reason && <div className="hint pre-wrap">理由：{h.reason}</div>}
              </li>
            ))}
          </ul>
        </section>
      )}

      <p className="meta">
        作成 {formatDateTime(program.created_at)} ・ 更新 {formatDateTime(program.updated_at)}
      </p>

      {program.can_edit && (
        <div className="button-row">
          <Link className="button" to={`/my/programs/${program.id}/edit`}>
            編集する
          </Link>
          <button type="button" className="button danger-outline" onClick={handleDelete} disabled={busy}>
            {busy ? '処理中…' : '削除する'}
          </button>
        </div>
      )}
    </>
  )
}
