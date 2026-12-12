import { Route, Routes } from 'react-router'
import { AdminAuthProvider } from './auth/AdminAuthContext'
import { RequireAdmin } from './auth/RequireAdmin'
import { AdminLayout } from './components/AdminLayout'
import { AdminAnnouncementEditorPage } from './pages/AdminAnnouncementEditorPage'
import { AdminAnnouncementListPage } from './pages/AdminAnnouncementListPage'
import { AdminAuditLogDetailPage } from './pages/AdminAuditLogDetailPage'
import { AdminAuditLogListPage } from './pages/AdminAuditLogListPage'
import { AdminDashboardPage } from './pages/AdminDashboardPage'
import { AdminOperatorDetailPage } from './pages/AdminOperatorDetailPage'
import { AdminOperatorInvitePage } from './pages/AdminOperatorInvitePage'
import { AdminOperatorListPage } from './pages/AdminOperatorListPage'
import { AdminPasswordChangePage } from './pages/AdminPasswordChangePage'
import { AdminPasswordSetupPage } from './pages/AdminPasswordSetupPage'
import { AdminLoginPage } from './pages/AdminLoginPage'
import { AdminInquiryDetailPage } from './pages/AdminInquiryDetailPage'
import { AdminInquiryListPage } from './pages/AdminInquiryListPage'
import { AdminNewsDetailPage } from './pages/AdminNewsDetailPage'
import { AdminNewsEditorPage } from './pages/AdminNewsEditorPage'
import { AdminNewsListPage } from './pages/AdminNewsListPage'
import { AdminOrderDetailPage } from './pages/AdminOrderDetailPage'
import { AdminProgramDetailPage } from './pages/AdminProgramDetailPage'
import { AdminReportDetailPage } from './pages/AdminReportDetailPage'
import { AdminReportListPage } from './pages/AdminReportListPage'
import { AdminProgramListPage } from './pages/AdminProgramListPage'
import { AdminOrderListPage } from './pages/AdminOrderListPage'
import { AdminRefundDetailPage } from './pages/AdminRefundDetailPage'
import { AdminReviewDetailPage } from './pages/AdminReviewDetailPage'
import { AdminReviewListPage } from './pages/AdminReviewListPage'
import { AdminRefundExceptionPage } from './pages/AdminRefundExceptionPage'
import { AdminPayoutsPage } from './pages/AdminPayoutsPage'
import { AdminSalesPage } from './pages/AdminSalesPage'
import { AdminRefundListPage } from './pages/AdminRefundListPage'
import { AdminUserDetailPage } from './pages/AdminUserDetailPage'
import { AdminUsersPage } from './pages/AdminUsersPage'
import './admin.css'

// Admin (operator) screens under /admin. Loaded lazily from App.tsx, so this code is
// downloaded only when someone opens /admin. Access control is enforced by Rails on every API call.
export default function AdminApp() {
  return (
    <AdminAuthProvider>
      <Routes>
        <Route path="login" element={<AdminLoginPage />} />
        {/* 招待のリンクから開くパスワード設定（ログイン不要, A2） */}
        <Route path="set-password" element={<AdminPasswordSetupPage key="invitation" mode="invitation" />} />
        {/* 管理者が送ったパスワード再設定のリンクから開く（ログイン不要, P2）。ログイン画面に「パスワードを忘れた」は置かない */}
        <Route path="reset-password" element={<AdminPasswordSetupPage key="reset" mode="reset" />} />
        <Route
          element={
            <RequireAdmin>
              <AdminLayout />
            </RequireAdmin>
          }
        >
          <Route index element={<AdminDashboardPage />} />
          <Route path="users" element={<AdminUsersPage />} />
          <Route path="users/:id" element={<AdminUserDetailPage />} />
          <Route path="inquiries" element={<AdminInquiryListPage />} />
          <Route path="inquiries/:id" element={<AdminInquiryDetailPage />} />
          <Route path="reports" element={<AdminReportListPage />} />
          <Route path="reports/:id" element={<AdminReportDetailPage />} />
          <Route path="programs" element={<AdminProgramListPage />} />
          <Route path="programs/:id" element={<AdminProgramDetailPage />} />
          <Route path="reviews" element={<AdminReviewListPage />} />
          <Route path="reviews/:id" element={<AdminReviewDetailPage />} />
          <Route path="orders" element={<AdminOrderListPage />} />
          <Route path="orders/:id" element={<AdminOrderDetailPage />} />
          <Route path="sales" element={<AdminSalesPage />} />
          <Route path="sales/payouts" element={<AdminPayoutsPage />} />
          <Route path="refunds" element={<AdminRefundListPage />} />
          <Route path="refunds/exception" element={<AdminRefundExceptionPage />} />
          <Route path="refunds/:id" element={<AdminRefundDetailPage />} />
          <Route path="news" element={<AdminNewsListPage />} />
          <Route path="news/new" element={<AdminNewsEditorPage key="new" />} />
          <Route path="news/:id" element={<AdminNewsDetailPage />} />
          <Route path="news/:id/edit" element={<AdminNewsEditorPage />} />
          <Route path="announcements" element={<AdminAnnouncementListPage />} />
          <Route path="announcements/new" element={<AdminAnnouncementEditorPage key="new" />} />
          <Route path="announcements/:id" element={<AdminAnnouncementEditorPage />} />
          <Route path="operators" element={<AdminOperatorListPage />} />
          <Route path="operators/new" element={<AdminOperatorInvitePage />} />
          <Route path="operators/:id" element={<AdminOperatorDetailPage />} />
          <Route path="password" element={<AdminPasswordChangePage />} />
          <Route path="audit-logs" element={<AdminAuditLogListPage />} />
          <Route path="audit-logs/:id" element={<AdminAuditLogDetailPage />} />
          <Route path="*" element={<p>ページが見つかりません。</p>} />
        </Route>
      </Routes>
    </AdminAuthProvider>
  )
}
