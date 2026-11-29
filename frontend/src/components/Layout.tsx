import { Link, NavLink, Outlet, useNavigate } from 'react-router'
import { useAuth } from '../auth/AuthContext'

export function Layout() {
  const { user, logout } = useAuth()
  const navigate = useNavigate()

  const handleLogout = async () => {
    await logout().catch(() => {})
    navigate('/login')
  }

  return (
    <>
      <header className="site-header">
        <Link to="/" className="brand">
          program fitness
        </Link>
        <nav className="site-nav">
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
              <NavLink to="/profile">マイページ</NavLink>
              <button type="button" className="link-button" onClick={handleLogout}>
                ログアウト
              </button>
            </>
          ) : user === null ? (
            <>
              <NavLink to="/login">ログイン</NavLink>
              <NavLink to="/signup">新規登録</NavLink>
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
      </footer>
    </>
  )
}
