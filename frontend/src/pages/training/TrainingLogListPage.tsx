import { useEffect, useState } from 'react'
import { Link, useLocation, useSearchParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatRecordedTimeDistance, formatTrainedOn, formatWeight, type TrainingLog, type TrainingLogListResponse } from '../../types/training'
import { MealNote } from '../../components/WellnessNotice'
import './training.css'
import { useConfirm } from '../../components/confirm'

const FILTER_KEYS = ['program', 'exercise', 'from', 'to'] as const

// トレーニングメモ一覧（本人の記録のみ。新しい日付順。プログラム・種目・日付で絞り込み）
export function TrainingLogListPage() {
  const confirm = useConfirm()
  const [searchParams, setSearchParams] = useSearchParams()
  const [data, setData] = useState<TrainingLogListResponse | null>(null)
  const [error, setError] = useState('')
  const location = useLocation()
  const [message, setMessage] = useState(((location.state as { message?: string } | null)?.message) ?? '')
  const [reloadKey, setReloadKey] = useState(0)
  const query = searchParams.toString()

  useEffect(() => {
    let cancelled = false
    api
      .get<TrainingLogListResponse>(`/api/my/training_logs${query ? `?${query}` : ''}`)
      .then((d) => !cancelled && (setData(d), setError('')))
      .catch((e: unknown) => !cancelled && setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
    return () => {
      cancelled = true
    }
  }, [query, reloadKey])

  const setFilter = (key: string, value: string) => {
    const next = new URLSearchParams(searchParams)
    if (value) next.set(key, value)
    else next.delete(key)
    next.delete('page')
    setSearchParams(next, { replace: true })
  }
  const setPage = (page: number) => {
    const next = new URLSearchParams(searchParams)
    next.set('page', String(page))
    setSearchParams(next)
    window.scrollTo(0, 0)
  }
  const filtered = FILTER_KEYS.some((k) => searchParams.get(k))

  const handleDelete = async (log: TrainingLog) => {
    if (!(await confirm({ message: `${formatTrainedOn(log.trained_on)}の記録を削除しますか？\n削除すると元に戻せません。`, confirmLabel: '削除する', danger: true }))) return
    try {
      await api.delete(`/api/my/training_logs/${log.id}`)
      setMessage('記録を削除しました。')
      setReloadKey((k) => k + 1)
    } catch (e) {
      setError(e instanceof ApiError ? e.message : '削除に失敗しました。')
    }
  }

  // Group the (already date-sorted) logs by training date.
  const groups: { date: string; logs: TrainingLog[] }[] = []
  for (const log of data?.logs ?? []) {
    const last = groups[groups.length - 1]
    if (last?.date === log.trained_on) last.logs.push(log)
    else groups.push({ date: log.trained_on, logs: [log] })
  }

  const programs = data?.filter_options.programs ?? []
  const titleCounts = programs.reduce<Record<string, number>>((acc, p) => ({ ...acc, [p.title]: (acc[p.title] ?? 0) + 1 }), {})

  return (
    <>
      <div className="page-title-row">
        <h1>トレーニングメモ</h1>
        <Link className="button small" to="/training/new">
          ＋ 記録する
        </Link>
      </div>
      <p className="hint training-private-note">記録はあなただけが見られます。購入したプログラムの内容は変わりません。</p>
      <Alert kind="success">{message}</Alert>
      <Alert kind="error">{error}</Alert>

      <details className="card training-filters" open={filtered}>
        <summary>絞り込み{filtered && '（適用中）'}</summary>
        <div className="field-row">
          <div className="field">
            <label htmlFor="filter-program">プログラム</label>
            <select id="filter-program" value={searchParams.get('program') ?? ''} onChange={(e) => setFilter('program', e.target.value)}>
              <option value="">すべて</option>
              {programs.map((p) => (
                <option key={p.access_id} value={p.access_id}>
                  {p.title}
                  {titleCounts[p.title] > 1 ? `（${p.granted_at.slice(0, 10)}〜）` : ''}
                </option>
              ))}
            </select>
          </div>
          <div className="field">
            <label htmlFor="filter-exercise">種目</label>
            <select id="filter-exercise" value={searchParams.get('exercise') ?? ''} onChange={(e) => setFilter('exercise', e.target.value)}>
              <option value="">すべて</option>
              {data?.filter_options.exercises.map((name) => (
                <option key={name} value={name}>
                  {name}
                </option>
              ))}
            </select>
          </div>
          <div className="field">
            <label htmlFor="filter-from">開始日</label>
            <input id="filter-from" type="date" value={searchParams.get('from') ?? ''} onChange={(e) => setFilter('from', e.target.value)} />
          </div>
          <div className="field">
            <label htmlFor="filter-to">終了日</label>
            <input id="filter-to" type="date" value={searchParams.get('to') ?? ''} onChange={(e) => setFilter('to', e.target.value)} />
          </div>
        </div>
        {filtered && (
          <button type="button" className="link-button" onClick={() => setSearchParams({}, { replace: true })}>
            絞り込みを解除
          </button>
        )}
      </details>

      {data === null && !error && <p className="muted">読み込み中…</p>}
      {data && data.total === 0 && (
        <section className="card">
          {filtered ? (
            <p>条件に合う記録はありません。</p>
          ) : (
            <>
              <p>まだ記録はありません。</p>
              <Link className="button" to="/training/new">
                最初の記録をつける
              </Link>
            </>
          )}
        </section>
      )}
      {data && data.total > 0 && <p className="hint">{data.total}件</p>}

      {groups.map((g) => (
        <section key={g.date} className="training-day-group">
          <h2 className="training-date">{formatTrainedOn(g.date)}</h2>
          {g.logs.map((log) => (
            <article key={log.id} className="card training-log">
              <div className="training-log-head">
                <strong className="training-log-program">{log.program.title}</strong>
                {!log.program.recordable && <span className="badge pending">閲覧権限なし</span>}
              </div>
              <ul className="training-log-exercises">
                {log.exercises.map((ex) => (
                  <li key={ex.key}>
                    <span className="exercise-name">{ex.name}</span>
                    <span className="training-set-summary">
                      {ex.sets.map((s, i) => (
                        <span key={i} className="training-set-chip">
                          {formatWeight(s.weight)} × {s.reps}
                        </span>
                      ))}
                      {formatRecordedTimeDistance(ex) && <span className="training-set-chip">{formatRecordedTimeDistance(ex)}</span>}
                    </span>
                  </li>
                ))}
              </ul>
              {log.note && <p className="training-log-note pre-wrap">{log.note}</p>}
              <MealNote text={log.meal_note} />
              <div className="training-log-actions">
                {log.program.recordable && (
                  <Link className="button small secondary" to={`/training/${log.id}/edit`}>
                    編集
                  </Link>
                )}
                <button type="button" className="button small danger-outline" onClick={() => handleDelete(log)}>
                  削除
                </button>
              </div>
            </article>
          ))}
        </section>
      ))}

      {data && data.total_pages > 1 && (
        <div className="pagination">
          <button type="button" className="button secondary small" disabled={data.page <= 1} onClick={() => setPage(data.page - 1)}>
            ← 前へ
          </button>
          <span className="muted">
            {data.page} / {data.total_pages}
          </span>
          <button type="button" className="button secondary small" disabled={data.page >= data.total_pages} onClick={() => setPage(data.page + 1)}>
            次へ →
          </button>
        </div>
      )}
    </>
  )
}
