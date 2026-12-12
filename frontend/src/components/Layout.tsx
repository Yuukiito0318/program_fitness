import { Link, NavLink, Outlet, useNavigate } from 'react-router'
import { useAuth } from '../auth/AuthContext'
import { LegalLinks } from '../pages/legal/LegalPage'
import { UnreadCountProvider, useUnreadCount } from '../notifications/UnreadCount'
import { unreadBadge } from '../types/notification'
import { useMenuToggle } from './useMenuToggle'

// Header menu: a row of links on wide screens; a hamburger menu (≡) at 900px and below (App.css).
export function Layout() {
  return (
    <UnreadCountProvider>
      <LayoutInner />
    </UnreadCountProvider>
  )
}

// 「通知」 with the unread count (N3): no number for 0, 99+ for many.
function NotificationsNavLink() {
  const { count } = useUnreadCount()
  const badge = unreadBadge(count)
  return (
    <NavLink to="/notifications" aria-label={badge ? `通知（未読 ${count}件）` : '通知'}>
      通知
      {badge && (
        <span className="nav-badge" aria-hidden="true">
          {badge}
        </span>
      )}
    </NavLink>
  )
}

function LayoutInner() {
  const { user, logout } = useAuth()
  const navigate = useNavigate()
  const menu = useMenuToggle<HTMLElement>()

  const handleLogout = async () => {
    await logout().catch(() => {})
    navigate('/login')
  }

  return (
    <>
      <header className="site-header" ref={menu.containerRef}>
        <Link to="/" className="brand">
          program <span className="brand-accent">fitness</span>
        </Link>
        <button
          ref={menu.buttonRef}
          type="button"
          className="menu-toggle"
          aria-label={menu.open ? 'メニューを閉じる' : 'メニューを開く'}
          aria-expanded={menu.open}
          aria-controls="site-menu"
          onClick={menu.toggle}
        >
          <span aria-hidden="true">{menu.open ? '×' : '≡'}</span>
        </button>
        <nav id="site-menu" className={menu.open ? 'site-nav is-open' : 'site-nav'} aria-label="メニュー" onClick={menu.onMenuClick}>
          <NavLink to="/news">ニュース</NavLink>
          <NavLink to="/programs" end>
            探す
          </NavLink>
          {user ? (
            <>
              <NavLink to="/training">トレーニング</NavLink>
              <NavLink to="/purchases">購入履歴</NavLink>
              <NavLink to="/my/favorites">お気に入り</NavLink>
              <NavLink to="/my/programs">マイプログラム</NavLink>
              <NotificationsNavLink />
              <NavLink to="/profile">マイページ</NavLink>
              <button type="button" className="link-button" onClick={handleLogout}>
                ログアウト
              </button>
            </>
          ) : user === null ? (
            <>
              <NavLink to="/login" className="nav-cta-outline">
                ログイン
              </NavLink>
              <NavLink to="/signup" className="nav-cta">
                新規登録
              </NavLink>
            </>
          ) : null}
        </nav>
      </header>
      <main className="page">
        <Outlet />
      </main>
      <footer className="site-footer">
        <Link to="/news">ニュース</Link>
        <Link to="/programs">プログラムを探す</Link>
        {user ? <Link to="/inquiries">お問い合わせ</Link> : <Link to="/contact">お問い合わせ</Link>}
        <LegalLinks />
      </footer>
    </>
  )
}
