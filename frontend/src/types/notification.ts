/** One row of the notification list: an event notification or an announcement from the operators (N1, N5). */
export type NotificationItem = {
  /** "notification-12" / "announcement-3" */
  key: string
  type: 'notification' | 'announcement'
  id: number
  kind?: string
  /** purchase / refund / inquiry / operator / announcement */
  category: string
  category_label: string
  title: string
  /** Event text, or the start of an announcement (the detail shows all of it) */
  body: string
  link_path: string | null
  read: boolean
  created_at: string
  /** Announcements edited after publishing (N7) */
  updated_at?: string | null
}

export type NotificationListResponse = {
  items: NotificationItem[]
  unread_count: number
  total: number
  page: number
  per_page: number
  total_pages: number
}

export type AnnouncementDetail = {
  id: number
  title: string
  body: string
  published_at: string
  updated_at: string | null
}

/** The badge: nothing for 0, 99+ for many (N3). */
export function unreadBadge(count: number): string | null {
  if (count <= 0) return null
  return count > 99 ? '99+' : String(count)
}
