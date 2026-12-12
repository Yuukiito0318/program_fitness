import { NavLink } from 'react-router'
import { DemoNotice } from '../../demo/checkout/DemoNotice'
import { PAYMENT_FEE_NOTE, PAYOUT_DEMO_TITLE } from '../../types/sales'

/** Heading, demo notice and the two screens of 決済・売上・支払い (orders / weekly payments). */
export function SalesTabs() {
  return (
    <>
      <h1>決済・売上・支払い</h1>
      <DemoNotice title={PAYOUT_DEMO_TITLE} detail={PAYMENT_FEE_NOTE} />
      <nav className="admin-tabs" aria-label="決済・売上・支払いの切り替え">
        <NavLink to="/admin/sales" end>
          注文ごとの一覧
        </NavLink>
        <NavLink to="/admin/sales/payouts">週ごとの支払い</NavLink>
      </nav>
    </>
  )
}
