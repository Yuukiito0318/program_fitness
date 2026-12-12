import { useId, type ReactNode } from 'react'
import { Link, NavLink, Outlet, useNavigate } from 'react-router'
import { useMenuToggle } from '../../components/useMenuToggle'
import { useAdminAuth } from '../auth/AdminAuthContext'

/** One group of the admin menu: a small heading and its links (the heading names the group for screen readers). */
function NavGroup({ label, children }: { label: string; children: ReactNode }) {
  const id = useId()
  return (
    <div className="admin-nav-group" role="group" aria-labelledby={id}>
      <span id={id} className="admin-nav-heading">
        {label}
      </span>
      {children}
    </div>
  )
}

// Above 900px: a fixed side menu on the left (grouped items, with the operator name, password change and logout at
// its foot). At 900px and below: the same menu opens from the header's hamburger button (≡), as before (admin.css).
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
          {/* Items grouped under headings (a left side menu above 900px). The permission conditions are the same
              as before; a group whose items are all hidden is not shown at all. */}
          <nav className="admin-nav" aria-label="運営メニュー">
            <NavGroup label="概要">
              <NavLink to="/admin" end>
                ダッシュボード
              </NavLink>
            </NavGroup>
            <NavGroup label="ユーザー・商品">
              <NavLink to="/admin/users">ユーザー管理</NavLink>
              <NavLink to="/admin/programs">商品管理</NavLink>
              <NavLink to="/admin/reviews">レビュー管理</NavLink>
            </NavGroup>
            <NavGroup label="取引・返金">
              <NavLink to="/admin/orders">購入・販売履歴</NavLink>
              <NavLink to="/admin/sales">決済・売上・支払い</NavLink>
              {admin?.refund_view_access && <NavLink to="/admin/refunds">返金審査</NavLink>}
            </NavGroup>
            <NavGroup label="対応">
              {admin?.inquiry_management_access && <NavLink to="/admin/inquiries">お問い合わせ</NavLink>}
              <NavLink to="/admin/reports">通報管理</NavLink>
            </NavGroup>
            <NavGroup label="配信">
              <NavLink to="/admin/news">ニュース管理</NavLink>
              <NavLink to="/admin/announcements">お知らせ配信</NavLink>
            </NavGroup>
            {admin?.operator_management_access && (
              <NavGroup label="運営者">
                <NavLink to="/admin/operators">運営者管理</NavLink>
                <NavLink to="/admin/audit-logs">操作履歴</NavLink>
              </NavGroup>
            )}
          </nav>
          <div className="admin-account">
            <span className="admin-account-name">{admin?.name}</span>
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
