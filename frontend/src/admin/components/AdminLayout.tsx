import { Link, NavLink, Outlet, useNavigate } from 'react-router'
import { useMenuToggle } from '../../components/useMenuToggle'
import { useAdminAuth } from '../auth/AdminAuthContext'

// Header: menu + operator name / logout in a row on wide screens; at 900px and below they move into a
// hamburger menu (≡) so nothing overflows (admin.css). Items and their permission conditions are unchanged.
export function AdminLayout() {
  const { admin, logout } = useAdminAuth()
  const navigate = useNavigate()
  const menu = useMenuToggle<HTMLElement>()

  const handleLogout = async () => {
    await logout().catch(() => {})
    navigate('/admin/login')
  }

  return (
    <div className="admin">
      <header className="admin-header" ref={menu.containerRef}>
        <Link to="/admin" className="admin-brand">
          program fitness <span>運営</span>
        </Link>
        <button
          ref={menu.buttonRef}
          type="button"
          className="menu-toggle admin-menu-toggle"
          aria-label={menu.open ? 'メニューを閉じる' : 'メニューを開く'}
          aria-expanded={menu.open}
          aria-controls="admin-menu"
          onClick={menu.toggle}
        >
          <span aria-hidden="true">{menu.open ? '×' : '≡'}</span>
        </button>
        <div id="admin-menu" className={menu.open ? 'admin-menu is-open' : 'admin-menu'} onClick={menu.onMenuClick}>
          <nav className="admin-nav" aria-label="運営メニュー">
            <NavLink to="/admin" end>
              ダッシュボード
            </NavLink>
            <NavLink to="/admin/users">ユーザー管理</NavLink>
            <NavLink to="/admin/programs">商品管理</NavLink>
            <NavLink to="/admin/orders">購入・販売履歴</NavLink>
            <NavLink to="/admin/reviews">レビュー管理</NavLink>
            <NavLink to="/admin/reports">通報管理</NavLink>
            {admin?.inquiry_management_access && <NavLink to="/admin/inquiries">お問い合わせ</NavLink>}
            {admin?.refund_view_access && <NavLink to="/admin/refunds">返金審査</NavLink>}
            <NavLink to="/admin/news">ニュース管理</NavLink>
            <NavLink to="/admin/announcements">お知らせ配信</NavLink>
            {admin?.operator_management_access && (
              <>
                <NavLink to="/admin/operators">運営者管理</NavLink>
                <NavLink to="/admin/audit-logs">操作履歴</NavLink>
              </>
            )}
          </nav>
          <div className="admin-account">
            <span>{admin?.name}</span>
            <NavLink to="/admin/password" className="admin-account-link">
              パスワードの変更
            </NavLink>
            <button type="button" className="link-button" onClick={handleLogout}>
              ログアウト
            </button>
          </div>
        </div>
      </header>
      <main className="admin-page">
        <Outlet />
      </main>
    </div>
  )
}
