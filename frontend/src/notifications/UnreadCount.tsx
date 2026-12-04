import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { useLocation } from 'react-router'
import { useAuth } from '../auth/AuthContext'
import { api } from '../lib/api'

// 未読の件数（N3）。No real-time updates: fetched again whenever the page changes (and after reading / deleting).
type UnreadCountValue = { count: number; setCount: (count: number) => void; refresh: () => void }

const UnreadCountContext = createContext<UnreadCountValue>({ count: 0, setCount: () => {}, refresh: () => {} })

export function UnreadCountProvider({ children }: { children: ReactNode }) {
  const { user } = useAuth()
  const { pathname } = useLocation()
  const [count, setCount] = useState(0)
  const loggedIn = Boolean(user)

  const refresh = useCallback(() => {
    if (!loggedIn) return
    api
      .get<{ unread_count: number }>('/api/my/notifications/unread_count')
      .then((data) => setCount(data.unread_count))
      .catch(() => {})
  }, [loggedIn])

  // On every page change while logged in (the API answers quickly; no polling in the background).
  useEffect(() => {
    refresh()
  }, [refresh, pathname])

  const value = useMemo(() => ({ count: loggedIn ? count : 0, setCount, refresh }), [count, loggedIn, refresh])
  return <UnreadCountContext.Provider value={value}>{children}</UnreadCountContext.Provider>
}

// oxlint-disable-next-line react/only-export-components
export function useUnreadCount() {
  return useContext(UnreadCountContext)
}
