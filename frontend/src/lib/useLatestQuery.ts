import { useEffect, useState } from 'react'
import { api, ApiError } from './api'

/** The answer of one GET request: `key` is the URL it was made for, so the screen can tell which search it belongs to. */
export type QueryResult<T> = { key: string; data?: T; error?: string }

/**
 * GET `url` whenever it changes (search conditions are in the URL), and keep only the answer of the LATEST request.
 * An answer that arrives after a newer request has started is ignored, so a slow earlier search can never overwrite the
 * result of the search the user made last. `url` null: nothing is requested (e.g. no permission).
 * `loading` is true until the answer for the current URL has arrived. `reload()` asks again for the same URL.
 */
export function useLatestQuery<T>(url: string | null) {
  const [result, setResult] = useState<QueryResult<T> | null>(null)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    if (url === null) return
    let stale = false // a newer request has started (or the screen closed): ignore this answer, even if it arrives later
    api
      .get<T>(url)
      .then((data) => {
        if (!stale) setResult({ key: url, data })
      })
      .catch((e: unknown) => {
        if (!stale) setResult({ key: url, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' })
      })
    return () => {
      stale = true
    }
  }, [url, version])

  return { result, loading: result?.key !== url, reload: () => setVersion((v) => v + 1) }
}
