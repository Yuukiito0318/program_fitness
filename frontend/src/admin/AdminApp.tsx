import { Route, Routes } from 'react-router'
import { AdminAuthProvider } from './auth/AdminAuthContext'
import { RequireAdmin } from './auth/RequireAdmin'
import { AdminLayout } from './components/AdminLayout'
import { AdminAnnouncementEditorPage } from './pages/AdminAnnouncementEditorPage'
import { AdminAnnouncementListPage } from './pages/AdminAnnouncementListPage'
import { AdminDashboardPage } from './pages/AdminDashboardPage'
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
          <Route path="*" element={<p>ページが見つかりません。</p>} />
        </Route>
      </Routes>
    </AdminAuthProvider>
  )
}
