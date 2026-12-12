import { useEffect, useState } from 'react'
import { api } from '../lib/api'
import type { PublicProgramCard as Card } from '../types/program'
import { PublicProgramCard } from './PublicProgramCard'

// ホームのおすすめプログラム（選び方・並び・件数はサーバーの Program.recommended）
export function RecommendedPrograms() {
  const [programs, setPrograms] = useState<Card[] | null>(null)
  const [error, setError] = useState(false)

  useEffect(() => {
    api
      .get<{ programs: Card[] }>('/api/programs/recommended')
      .then((data) => setPrograms(data.programs))
      .catch(() => setError(true))
  }, [])

  return (
    <section id="recommended" className="recommended">
      <div className="section-title-row">
        <h2>おすすめプログラム</h2>
      </div>
      {error && <p className="muted">おすすめを読み込めませんでした。</p>}
      {!error && programs === null && <p className="muted">読み込み中…</p>}
      {programs?.length === 0 && <p className="muted">まだおすすめはありません</p>}
      {programs && programs.length > 0 && (
        <ul className="program-list recommended-list">
          {programs.map((p) => (
            <PublicProgramCard key={p.id} program={p} />
          ))}
        </ul>
      )}
    </section>
  )
}
