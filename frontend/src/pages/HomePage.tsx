import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { useAuth } from '../auth/AuthContext'
import { NewsList } from '../components/NewsList'
import { RecommendedPrograms } from '../components/RecommendedPrograms'
import { api } from '../lib/api'
import type { NewsListResponse, NewsSummary } from '../types/news'

const HOME_NEWS_COUNT = 5

// Home: latest published news (spec: 運営作成の筋トレニュースを表示する).
// Below it, the recommended programs (spec: おすすめプログラムを表示し、詳細・購入画面へ移動できる).
export function HomePage() {
  const { user } = useAuth()
  const [news, setNews] = useState<NewsSummary[] | null>(null)
  const [newsError, setNewsError] = useState(false)

  useEffect(() => {
    api
      .get<NewsListResponse>(`/api/news?limit=${HOME_NEWS_COUNT}`)
      .then((data) => setNews(data.articles))
      .catch(() => setNewsError(true))
  }, [])

  return (
    <>
      {/* Top of the home page: colour, gradient and a large heading in place of a photo. home-hero-visual is the
          spot where a photo can be added later (decorative only, nothing is shown in it now). */}
      <section className="home-hero">
        <div className="home-hero-text">
          <h1>
            program <span className="text-accent">fitness</span>
          </h1>
          {/* D9: 筋トレだけでなく、ダイエット・健康のプログラムも扱う */}
          <p className="lead">筋トレ・ダイエット・健康のプログラム</p>
        </div>
        <div className="home-hero-visual" aria-hidden="true" />
      </section>

      <section className="card">
        <div className="section-title-row">
          <h2>ニュース</h2>
          <Link to="/news">すべて見る →</Link>
        </div>
        {newsError && <p className="muted">ニュースを読み込めませんでした。</p>}
        {!newsError && news === null && <p className="muted">読み込み中…</p>}
        {news?.length === 0 && <p className="muted">現在お知らせはありません。</p>}
        {news && news.length > 0 && <NewsList articles={news} showExcerpt={false} />}
      </section>

      <RecommendedPrograms />

      <section className="card">
        {user ? (
          <>
            <p>
              ようこそ、{user.nickname ?? 'ゲスト'} さん
            </p>
            <Link className="button" to="/profile">
              マイページへ
            </Link>
          </>
        ) : user === null ? (
          <>
            <p>はじめての方は新規登録してください。</p>
            <div className="button-row">
              <Link className="button" to="/signup">
                新規登録
              </Link>
              <Link className="button secondary" to="/login">
                ログイン
              </Link>
            </div>
          </>
        ) : (
          <p className="muted">読み込み中…</p>
        )}
      </section>

      <p className="meta">
        <Link to="/health">開発環境の接続確認</Link>
      </p>
    </>
  )
}
