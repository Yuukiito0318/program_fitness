import { Link } from 'react-router'
import {
  CATEGORY_LABELS,
  formatDuration,
  formatPrice,
  type PublicProgramCard as Card,
} from '../types/program'
import { FavoriteButton } from './FavoriteButton'
import { StarDisplay } from './Stars'

type Props = {
  program: Card
  onFavoriteChange?: (favorited: boolean) => void
}

export function PublicProgramCard({ program: p, onFavoriteChange }: Props) {
  const duration = formatDuration(p.duration_value, p.duration_unit)
  return (
    <li className="card program-card">
      <Link to={`/programs/${p.id}`} className="program-card-link">
        <div className="tags">
          <span className="tag genre-tag">{p.genre_label}</span>
          {p.category && <span className="tag">{CATEGORY_LABELS[p.category]}</span>}
          {duration && <span className="tag">{duration}</span>}
          {p.split_method && <span className="tag">{p.split_method}</span>}
        </div>
        <div className="program-card-title">{p.title}</div>
        <p className="meta">
          {p.creator.nickname ?? '名前未設定'}
          {p.creator.training_years !== null && `（トレーニング歴${p.creator.training_years}年）`} ・ {p.days_count}日・
          {p.exercises_count}種目
        </p>
        {p.review_summary && (
          <p className="meta rating-line">
            <StarDisplay rating={p.review_summary.average} /> {p.review_summary.average.toFixed(1)}（{p.review_summary.count}件）
          </p>
        )}
        <p className="program-card-price">{formatPrice(p.price) ?? '価格未設定'}</p>
      </Link>
      <div className="program-card-actions">
        <FavoriteButton programId={p.id} favorited={p.favorited} onChange={onFavoriteChange} />
      </div>
    </li>
  )
}
