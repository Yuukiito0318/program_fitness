import { useEffect } from 'react'
import { Link, useLocation } from 'react-router'
import { useAuth } from '../../auth/AuthContext'
import type { WithdrawalResult } from '../../types/withdrawal'
import './withdrawal.css'

// 退会の完了（ログアウトした状態で表示する）
export function WithdrawalCompletePage() {
  const result = useLocation().state as WithdrawalResult | null
  const { refresh } = useAuth()

  // The server already deleted every session: ask it again so the header shows the logged-out state.
  useEffect(() => {
    refresh().catch(() => {})
  }, [refresh])

  return (
    <>
      <h1>退会が完了しました</h1>
      <section className="card">
        <p>{result?.message ?? '退会の手続きは完了しています。'}</p>
        <p>ログイン中だったすべての端末でログアウトしました。今後はこのアカウントでログインできません。</p>
        {result && result.suspended_programs.length > 0 && (
          <p>
            販売中だったプログラム（{result.suspended_programs.map((t) => `「${t}」`).join('')}）を販売停止にしました。
          </p>
        )}
        {result && (
          <p className="hint">
            個人情報とトレーニングメモは、退会から{result.retention.label}保存した後に削除します。保存期間中は、同じメールアドレスで新しく登録できません。
          </p>
        )}
        <Link className="button secondary" to="/">
          トップページへ
        </Link>
      </section>
    </>
  )
}
