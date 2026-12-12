import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { Alert, FieldMessages } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { todayIso } from '../../lib/date'
import {
  DISTANCE_MAX,
  DURATION_MAX,
  isTimeOnlyPlan,
  MAX_EXERCISES,
  MAX_SETS,
  MEAL_NOTE_MAX_LENGTH,
  NOTE_MAX_LENGTH,
  planText,
  type SnapshotExercise,
  type TrainingLog,
  type TrainingProgram,
} from '../../types/training'
import './training.css'
import { useConfirm } from '../../components/confirm'

type SetInput = { weight: string; reps: string }
// D4: time (minutes) and distance (km) actually done, per exercise
type Entry = { key: string; name: string; plan: string; sets: SetInput[]; duration: string; distance: string }

const WEIGHT_STEP = 2.5
const DURATION_STEP = 5
const DISTANCE_STEP = 0.5

function step(value: string, delta: number, min: number): string {
  const n = Number(value.replace(/[０-９．]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0xfee0)))
  const base = Number.isFinite(n) && value.trim() !== '' ? n : 0
  return String(Math.max(min, Math.round((base + delta) * 100) / 100))
}

// トレーニングメモの記録（/training/new）・編集（/training/:id/edit）
export function TrainingLogEditorPage() {
  const confirm = useConfirm()
  const { id } = useParams()
  const editing = id !== undefined
  const navigate = useNavigate()

  const [programs, setPrograms] = useState<TrainingProgram[] | null>(null)
  const [devDemoEnabled, setDevDemoEnabled] = useState(false)
  const [accessId, setAccessId] = useState<number | null>(null)
  const [trainedOn, setTrainedOn] = useState(todayIso())
  const [note, setNote] = useState('')
  const [mealNote, setMealNote] = useState('')
  const [entries, setEntries] = useState<Entry[]>([])
  const [loadError, setLoadError] = useState('')
  const [notRecordable, setNotRecordable] = useState(false)
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [saving, setSaving] = useState(false)

  useEffect(() => {
    const fail = (e: unknown) => setLoadError(e instanceof ApiError ? e.message : '読み込みに失敗しました。')
    if (editing) {
      api
        .get<{ log: TrainingLog }>(`/api/my/training_logs/${id}`)
        .then(({ log }) => {
          setPrograms([log.program])
          setNotRecordable(!log.program.recordable)
          setAccessId(log.program.access_id)
          setTrainedOn(log.trained_on)
          setNote(log.note ?? '')
          setMealNote(log.meal_note ?? '')
          const byKey = new Map((log.program.days ?? []).flatMap((d) => d.exercises).map((e) => [e.key, e]))
          setEntries(
            log.exercises.map((ex) => ({
              key: ex.key,
              name: ex.name,
              plan: byKey.get(ex.key) ? planText(byKey.get(ex.key)!) : '',
              sets: ex.sets.map((s) => ({ weight: String(s.weight), reps: String(s.reps) })),
              duration: ex.duration_minutes?.toString() ?? '',
              distance: ex.distance_km != null ? String(Number(ex.distance_km)) : '',
            })),
          )
        })
        .catch(fail)
    } else {
      api
        .get<{ programs: TrainingProgram[]; dev_demo_access_enabled: boolean }>('/api/my/training_programs')
        .then((data) => {
          setPrograms(data.programs)
          setDevDemoEnabled(data.dev_demo_access_enabled)
          if (data.programs.length === 1) setAccessId(data.programs[0].access_id)
        })
        .catch(fail)
    }
  }, [editing, id])

  const program = programs?.find((p) => p.access_id === accessId) ?? null

  const changeProgram = async (value: string) => {
    if (entries.length > 0 && !(await confirm({ message: 'プログラムを変えると、入力中の種目は消えます。よろしいですか？', confirmLabel: '変更する', danger: true }))) return
    setAccessId(value ? Number(value) : null)
    setEntries([])
  }

  const toggleExercise = (ex: SnapshotExercise) => {
    setEntries((list) =>
      list.some((e) => e.key === ex.key)
        ? list.filter((e) => e.key !== ex.key)
        : list.length >= MAX_EXERCISES
          ? list
          : [
              ...list,
              // A time / distance-only plan (walking, stretching) starts without a set row (D4)
              { key: ex.key, name: ex.name, plan: planText(ex), sets: isTimeOnlyPlan(ex) ? [] : [{ weight: '', reps: '' }], duration: '', distance: '' },
            ],
    )
    setFieldErrors({})
  }

  const updateSet = (i: number, j: number, patch: Partial<SetInput>) =>
    setEntries((list) => list.map((e, k) => (k !== i ? e : { ...e, sets: e.sets.map((s, l) => (l === j ? { ...s, ...patch } : s)) })))

  // New set copies the previous one so repeated sets need only a tap.
  const addSet = (i: number) =>
    setEntries((list) =>
      list.map((e, k) => (k !== i || e.sets.length >= MAX_SETS ? e : { ...e, sets: [...e.sets, { ...(e.sets[e.sets.length - 1] ?? { weight: '', reps: '' }) }] })),
    )

  const updateEntry = (i: number, patch: Partial<Entry>) => setEntries((list) => list.map((e, k) => (k === i ? { ...e, ...patch } : e)))

  const removeSet = (i: number, j: number) =>
    setEntries((list) => list.map((e, k) => (k !== i ? e : { ...e, sets: e.sets.filter((_, l) => l !== j) })))

  const moveEntry = (i: number, delta: number) =>
    setEntries((list) => {
      const next = [...list]
      const [item] = next.splice(i, 1)
      next.splice(i + delta, 0, item)
      return next
    })

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!accessId) return
    setSaving(true)
    setError('')
    setFieldErrors({})
    const body = {
      training_log: {
        ...(editing ? {} : { program_access_id: accessId }),
        trained_on: trainedOn,
        note,
        meal_note: mealNote,
        exercises: entries.map((en) => {
          const timed = en.duration.trim() !== '' || en.distance.trim() !== ''
          // With a time or distance, set rows left completely empty are not sent (they are not an error then)
          const sets = en.sets.filter((s) => !timed || s.weight.trim() !== '' || s.reps.trim() !== '')
          return { key: en.key, sets: sets.map((s) => ({ weight: s.weight, reps: s.reps })), duration_minutes: en.duration, distance_km: en.distance }
        }),
      },
    }
    try {
      if (editing) await api.patch(`/api/my/training_logs/${id}`, body)
      else await api.post('/api/my/training_logs', body)
      navigate('/training', { state: { message: editing ? '記録を更新しました。' : '記録しました。' } })
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('保存に失敗しました。')
      window.scrollTo(0, 0)
    } finally {
      setSaving(false)
    }
  }

  const title = editing ? '記録を編集' : 'トレーニングを記録'

  if (loadError) {
    return (
      <>
        <h1>{title}</h1>
        <Alert kind="error">{loadError}</Alert>
        <Link to="/training">← トレーニングメモに戻る</Link>
      </>
    )
  }
  if (programs === null) return <p className="muted">読み込み中…</p>

  if (notRecordable) {
    return (
      <>
        <h1>{title}</h1>
        <Alert kind="info">このプログラムの閲覧権限が有効ではないため、記録を編集できません。記録の確認・削除は一覧からできます。</Alert>
        <Link to="/training">← トレーニングメモに戻る</Link>
      </>
    )
  }

  if (programs.length === 0) {
    return (
      <>
        <h1>{title}</h1>
        <section className="card">
          <p>記録できるプログラムがありません。</p>
          <p className="hint">トレーニングメモは、購入済みで閲覧権限が有効なプログラムについて記録できます。</p>
          {devDemoEnabled ? (
            <p className="hint training-dev-hint">
              プログラムの詳細ページの「購入手続きを体験する（デモ）」から購入（デモ注文）すると記録できます。開発用コマンド{' '}
              <code>ruby bin/rails dev:grant_program_access EMAIL=… PROGRAM=…</code> でも作成できます。
            </p>
          ) : (
            <p className="hint">購入機能は準備中です。</p>
          )}
          <Link className="button secondary" to="/training">
            トレーニングメモに戻る
          </Link>
        </section>
      </>
    )
  }

  const selectedKeys = new Set(entries.map((e) => e.key))

  return (
    <form className="form training-editor" onSubmit={handleSubmit} noValidate>
      <h1>{title}</h1>
      <Alert kind="error">{error}</Alert>
      <FieldMessages messages={fieldErrors.base ?? []} />

      <section className="card">
        {editing ? (
          <p className="training-program-fixed">
            <span className="hint">プログラム</span>
            <strong>{program?.title}</strong>
          </p>
        ) : (
          <div className="field">
            <label htmlFor="training-program">プログラム</label>
            <select id="training-program" value={accessId ?? ''} onChange={(e) => changeProgram(e.target.value)}>
              <option value="">選んでください</option>
              {programs.map((p) => (
                <option key={p.access_id} value={p.access_id}>
                  {p.title}
                </option>
              ))}
            </select>
          </div>
        )}
        {program?.access_kind === 'dev_demo' && (
          <p className="hint training-dev-hint">デモ注文で記録しています（実際の購入ではありません）。</p>
        )}
        <div className="field">
          <label htmlFor="training-date">トレーニング日</label>
          <input
            id="training-date"
            type="date"
            value={trainedOn}
            max={todayIso()}
            onChange={(e) => setTrainedOn(e.target.value)}
            aria-invalid={(fieldErrors.trained_on ?? []).length > 0}
          />
          <FieldMessages messages={fieldErrors.trained_on ?? []} />
        </div>
      </section>

      {program && (
        <section className="card">
          <h2>実施した種目を選ぶ</h2>
          <p className="hint">購入時点のプログラム内容です。タップで追加・解除できます。</p>
          {(program.days ?? []).map((day, di) => (
            <div key={di} className="training-picker-day">
              <h3 className="sub-heading">{day.name}</h3>
              <div className="training-picker">
                {day.exercises.map((ex) => (
                  <button
                    key={ex.key}
                    type="button"
                    className={selectedKeys.has(ex.key) ? 'training-pick selected' : 'training-pick'}
                    aria-pressed={selectedKeys.has(ex.key)}
                    onClick={() => toggleExercise(ex)}
                  >
                    {selectedKeys.has(ex.key) ? '✓ ' : '＋ '}
                    {ex.name}
                  </button>
                ))}
              </div>
            </div>
          ))}
          <FieldMessages messages={fieldErrors.exercises ?? []} />
        </section>
      )}

      {entries.map((entry, i) => (
        <section key={entry.key} className="card training-entry" aria-label={entry.name}>
          <div className="day-head">
            <h2 className="training-entry-name">{entry.name}</h2>
            <div className="icon-buttons">
              <button type="button" onClick={() => moveEntry(i, -1)} disabled={i === 0} aria-label="上へ">
                ↑
              </button>
              <button type="button" onClick={() => moveEntry(i, 1)} disabled={i === entries.length - 1} aria-label="下へ">
                ↓
              </button>
              <button type="button" className="danger" onClick={() => setEntries((l) => l.filter((_, k) => k !== i))}>
                外す
              </button>
            </div>
          </div>
          {entry.plan && <p className="hint">{entry.plan}</p>}
          <ol className="training-sets">
            {entry.sets.map((s, j) => (
              <li key={j} className="training-set-row">
                <span className="training-set-no">{j + 1}</span>
                <div className="training-stepper">
                  <button type="button" aria-label={`${j + 1}セット目の重量を減らす`} onClick={() => updateSet(i, j, { weight: step(s.weight, -WEIGHT_STEP, 0) })}>
                    −
                  </button>
                  <input
                    type="text"
                    inputMode="decimal"
                    aria-label={`${j + 1}セット目の重量（kg）`}
                    placeholder="kg"
                    value={s.weight}
                    onChange={(e) => updateSet(i, j, { weight: e.target.value })}
                  />
                  <button type="button" aria-label={`${j + 1}セット目の重量を増やす`} onClick={() => updateSet(i, j, { weight: step(s.weight, WEIGHT_STEP, 0) })}>
                    ＋
                  </button>
                </div>
                <span className="training-times" aria-hidden="true">
                  kg ×
                </span>
                <div className="training-stepper">
                  <button type="button" aria-label={`${j + 1}セット目の回数を減らす`} onClick={() => updateSet(i, j, { reps: step(s.reps, -1, 1) })}>
                    −
                  </button>
                  <input
                    type="text"
                    inputMode="numeric"
                    aria-label={`${j + 1}セット目の回数`}
                    placeholder="回"
                    value={s.reps}
                    onChange={(e) => updateSet(i, j, { reps: e.target.value })}
                  />
                  <button type="button" aria-label={`${j + 1}セット目の回数を増やす`} onClick={() => updateSet(i, j, { reps: step(s.reps, 1, 1) })}>
                    ＋
                  </button>
                </div>
                <button type="button" className="training-set-remove" aria-label={`${j + 1}セット目を削除`} onClick={() => removeSet(i, j)}>
                  ×
                </button>
              </li>
            ))}
          </ol>
          <button type="button" className="button secondary" onClick={() => addSet(i)} disabled={entry.sets.length >= MAX_SETS}>
            ＋ セットを追加（前のセットをコピー）
          </button>
          <p className="hint">重量はkg、自重の場合は0を入力します。</p>
          {/* D4: 時間・距離（任意。セット・時間・距離のどれか1つがあれば記録できる） */}
          <div className="training-extra">
            <div className="training-extra-field">
              <span className="training-extra-label" id={`duration-label-${i}`}>時間（分）</span>
              <div className="training-stepper">
                <button type="button" aria-label="時間を減らす" onClick={() => updateEntry(i, { duration: step(entry.duration, -DURATION_STEP, 1) })}>
                  −
                </button>
                <input
                  type="text"
                  inputMode="numeric"
                  aria-label={`${entry.name}の時間（分）`}
                  placeholder="分"
                  value={entry.duration}
                  onChange={(e) => updateEntry(i, { duration: e.target.value })}
                />
                <button type="button" aria-label="時間を増やす" onClick={() => updateEntry(i, { duration: String(Math.min(DURATION_MAX, Number(step(entry.duration, DURATION_STEP, 1)))) })}>
                  ＋
                </button>
              </div>
            </div>
            <div className="training-extra-field">
              <span className="training-extra-label" id={`distance-label-${i}`}>距離（km）</span>
              <div className="training-stepper">
                <button type="button" aria-label="距離を減らす" onClick={() => updateEntry(i, { distance: step(entry.distance, -DISTANCE_STEP, 0.5) })}>
                  −
                </button>
                <input
                  type="text"
                  inputMode="decimal"
                  aria-label={`${entry.name}の距離（km）`}
                  placeholder="km"
                  value={entry.distance}
                  onChange={(e) => updateEntry(i, { distance: e.target.value })}
                />
                <button type="button" aria-label="距離を増やす" onClick={() => updateEntry(i, { distance: String(Math.min(DISTANCE_MAX, Number(step(entry.distance, DISTANCE_STEP, 0.5)))) })}>
                  ＋
                </button>
              </div>
            </div>
          </div>
          <p className="hint">時間・距離は任意です。セット・時間・距離のどれか1つを入力すれば記録できます。</p>
          <FieldMessages messages={fieldErrors[`exercises.${i}`] ?? []} />
        </section>
      ))}

      {program && (
        <section className="card">
          <div className="field">
            <label htmlFor="training-note">メモ（任意）</label>
            <textarea
              id="training-note"
              rows={3}
              maxLength={NOTE_MAX_LENGTH}
              placeholder="体調、フォームの気づきなど"
              value={note}
              onChange={(e) => setNote(e.target.value)}
              aria-invalid={(fieldErrors.note ?? []).length > 0}
            />
            <p className="hint">
              {note.length} / {NOTE_MAX_LENGTH}文字
            </p>
            <FieldMessages messages={fieldErrors.note ?? []} />
          </div>
          <div className="field">
            <label htmlFor="training-meal-note">食事のメモ（任意）</label>
            <textarea
              id="training-meal-note"
              rows={3}
              maxLength={MEAL_NOTE_MAX_LENGTH}
              placeholder="例：朝 ごはん・納豆／昼 そば／夜 鶏むね肉とサラダ"
              value={mealNote}
              onChange={(e) => setMealNote(e.target.value)}
              aria-invalid={(fieldErrors.meal_note ?? []).length > 0}
            />
            <p className="hint">
              自由に書けます（カロリーの計算・体重の記録はありません）。{mealNote.length} / {MEAL_NOTE_MAX_LENGTH}文字
            </p>
            <FieldMessages messages={fieldErrors.meal_note ?? []} />
          </div>
        </section>
      )}

      <div className="sticky-actions button-row">
        <Link className="button secondary" to="/training">
          キャンセル
        </Link>
        <button type="submit" className="button" disabled={saving || !program || entries.length === 0}>
          {saving ? '保存中…' : editing ? '更新する' : '記録する'}
        </button>
      </div>
    </form>
  )
}
