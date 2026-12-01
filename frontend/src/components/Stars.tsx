import { RATING_VALUES } from '../types/review'
import './stars.css'

/** Read-only stars, e.g. ★★★★☆ (with an accessible label). */
export function StarDisplay({ rating, size = 'normal' }: { rating: number; size?: 'normal' | 'large' }) {
  const rounded = Math.round(rating)
  return (
    <span className={size === 'large' ? 'stars large' : 'stars'} role="img" aria-label={`星${rating}（5段階）`}>
      {RATING_VALUES.map((v) => (
        <span key={v} className={v <= rounded ? 'star on' : 'star'} aria-hidden="true">
          ★
        </span>
      ))}
    </span>
  )
}

/** 1–5 star input as a radio group (keyboard and screen reader friendly, large tap targets). */
export function StarInput({ value, onChange, name, invalid }: { value: number | null; onChange: (v: number) => void; name: string; invalid?: boolean }) {
  return (
    <div className={invalid ? 'star-input invalid' : 'star-input'} role="radiogroup" aria-label="星の評価（1〜5）">
      {RATING_VALUES.map((v) => (
        <label key={v} className={value !== null && v <= value ? 'on' : ''}>
          <input type="radio" name={name} value={v} checked={value === v} onChange={() => onChange(v)} />
          <span aria-hidden="true">★</span>
          <span className="visually-hidden">星{v}</span>
        </label>
      ))}
      <span className="star-input-value">{value ? `${value} / 5` : '未選択'}</span>
    </div>
  )
}
