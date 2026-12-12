import { MealNote, WellnessNotice } from '../../components/WellnessNotice'
import {
  CATEGORY_LABELS,
  exerciseSpec,
  formatDuration,
  formatPrice,
  GENRE_LABELS,
  isWellnessGenre,
  STATUS_BADGE,
  STATUS_LABELS,
  type ProgramDetail,
} from '../../types/program'

// What buyers will see (used by the preview and the final check before the sale starts).
export function ProgramContentPreview({ program, showStatus = true }: { program: ProgramDetail; showStatus?: boolean }) {
  const duration = formatDuration(program.duration_value, program.duration_unit)
  const price = formatPrice(program.price)

  return (
    <>
      <article className="card">
        <div className="tags">
          {showStatus && <span className={STATUS_BADGE[program.status]}>{STATUS_LABELS[program.status]}</span>}
          <span className="tag genre-tag">{GENRE_LABELS[program.genre]}</span>
          {program.category && <span className="tag">{CATEGORY_LABELS[program.category]}</span>}
          {duration && <span className="tag">{duration}</span>}
          {program.split_method && <span className="tag">{program.split_method}</span>}
        </div>
        <h1 className="program-title">{program.title}</h1>
        <p className="program-price">{price ?? <span className="muted">価格未設定</span>}</p>
        {isWellnessGenre(program.genre) && <WellnessNotice text={program.wellness_notice} />}

        <Section title="プログラムの内容" text={program.description} />
        <Section title="対象者" text={program.target_audience} />
        <Section title="必要な器具" text={program.equipment} />
      </article>

      <h2 className="section-heading">トレーニング内容</h2>
      {program.days.length === 0 && <p className="muted">トレーニング日が登録されていません。</p>}
      {program.days.map((day, i) => (
        <section key={i} className="card">
          <h3 className="day-title">{day.name}</h3>
          {day.exercises.length === 0 ? (
            <p className="muted">種目が登録されていません。</p>
          ) : (
            <ol className="exercise-list">
              {day.exercises.map((ex, j) => (
                <li key={j}>
                  <div className="exercise-name">{ex.name}</div>
                  <div className="exercise-spec">{exerciseSpec(ex)}</div>
                  {ex.note && <div className="hint pre-wrap">{ex.note}</div>}
                </li>
              ))}
            </ol>
          )}
          {day.note && <p className="hint pre-wrap">{day.note}</p>}
          <MealNote text={day.meal_note} />
        </section>
      ))}

      <section className="card">
        <h2>販売者</h2>
        <dl className="details">
          <dt>ニックネーム</dt>
          <dd>{program.creator.nickname ?? <span className="muted">未設定（プロフィールで設定できます）</span>}</dd>
          <dt>トレーニング歴</dt>
          <dd>{program.creator.training_years}年</dd>
          <dt>自己紹介</dt>
          <dd className="pre-wrap">{program.creator.bio || <span className="muted">未設定</span>}</dd>
        </dl>
      </section>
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
