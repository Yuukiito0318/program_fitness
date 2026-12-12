import { lazy, Suspense } from 'react'
import { Route, Routes } from 'react-router'
import { GuestOnly, RequireAuth } from './auth/RequireAuth'
import { Layout } from './components/Layout'
import { ChangePasswordPage } from './pages/ChangePasswordPage'
import { ForgotPasswordPage } from './pages/ForgotPasswordPage'
import { HealthCheckPage } from './pages/HealthCheckPage'
import { HomePage } from './pages/HomePage'
import { LoginPage } from './pages/LoginPage'
import { ProfileEditPage } from './pages/ProfileEditPage'
import { ProfilePage } from './pages/ProfilePage'
import { ResetPasswordPage } from './pages/ResetPasswordPage'
import { SignupPage } from './pages/SignupPage'
import { VerifyEmailPage } from './pages/VerifyEmailPage'
import { MyProgramsPage } from './pages/programs/MyProgramsPage'
import { ProgramEditorPage } from './pages/programs/ProgramEditorPage'
import { ProgramPreviewPage } from './pages/programs/ProgramPreviewPage'
import { ProgramSaleConfirmPage } from './pages/programs/ProgramSaleConfirmPage'
import { FavoritesPage } from './pages/programs/FavoritesPage'
import { ProgramSearchPage } from './pages/programs/ProgramSearchPage'
import { PublicProgramPage } from './pages/programs/PublicProgramPage'
import { NewsDetailPage } from './pages/news/NewsDetailPage'
import { NewsListPage } from './pages/news/NewsListPage'
import { InquiryDetailPage } from './pages/inquiries/InquiryDetailPage'
import { InquiryListPage } from './pages/inquiries/InquiryListPage'
import { InquiryNewPage } from './pages/inquiries/InquiryNewPage'
import { ContactPage } from './pages/inquiries/ContactPage'
import { DemoCheckoutPage } from './demo/checkout/DemoCheckoutPage'
import { TrainingLogEditorPage } from './pages/training/TrainingLogEditorPage'
import { TrainingLogListPage } from './pages/training/TrainingLogListPage'
import { PurchaseDetailPage } from './pages/purchases/PurchaseDetailPage'
import { PurchaseListPage } from './pages/purchases/PurchaseListPage'
import { RefundRequestPage } from './pages/purchases/RefundRequestPage'
import { SellerPage } from './pages/sellers/SellerPage'
import { SalesRefundDetailPage } from './pages/sales/SalesRefundDetailPage'
import { SalesPage } from './pages/sales/SalesPage'
import { SalesRefundListPage } from './pages/sales/SalesRefundListPage'
import { MyReportsPage } from './pages/reports/MyReportsPage'
import { ConfirmEmailChangePage } from './pages/ConfirmEmailChangePage'
import { EmailChangePage } from './pages/EmailChangePage'
import { LegalPage } from './pages/legal/LegalPage'
import { AnnouncementPage } from './pages/notifications/AnnouncementPage'
import { NotificationsPage } from './pages/notifications/NotificationsPage'
import { WithdrawalCompletePage } from './pages/withdrawal/WithdrawalCompletePage'
import { WithdrawalPage } from './pages/withdrawal/WithdrawalPage'
import './App.css'

// Admin screens (/admin) live in src/admin and are split into their own bundle.
const AdminApp = lazy(() => import('./admin/AdminApp'))

function App() {
  return (
    <Routes>
      {/* Admin (operator) screens: separate layout and separate login */}
      <Route
        path="admin/*"
        element={
          <Suspense fallback={<p className="muted">読み込み中…</p>}>
            <AdminApp />
          </Suspense>
        }
      />

      <Route element={<Layout />}>
        <Route index element={<HomePage />} />
        <Route path="health" element={<HealthCheckPage />} />

        {/* Account (not logged in) */}
        <Route path="signup" element={<GuestOnly><SignupPage /></GuestOnly>} />
        <Route path="login" element={<GuestOnly><LoginPage /></GuestOnly>} />
        <Route path="forgot-password" element={<ForgotPasswordPage />} />
        <Route path="reset-password" element={<ResetPasswordPage />} />
        <Route path="verify-email" element={<VerifyEmailPage />} />

        {/* Account (logged in) */}
        <Route path="profile" element={<RequireAuth><ProfilePage /></RequireAuth>} />
        <Route path="profile/edit" element={<RequireAuth><ProfileEditPage /></RequireAuth>} />
        <Route path="profile/password" element={<RequireAuth><ChangePasswordPage /></RequireAuth>} />
        <Route path="profile/email" element={<RequireAuth><EmailChangePage /></RequireAuth>} />
        <Route path="confirm-email-change" element={<ConfirmEmailChangePage />} />
        {/* 利用規約など（ログイン不要, 1-3） */}
        <Route path="terms" element={<LegalPage key="terms" kind="terms" />} />
        <Route path="privacy" element={<LegalPage key="privacy" kind="privacy" />} />
        <Route path="tokushoho" element={<LegalPage key="tokushoho" kind="tokushoho" />} />
        <Route path="data-after-withdrawal" element={<LegalPage key="data" kind="data" />} />
        {/* 通知（出来事の通知と運営からのお知らせ） */}
        <Route path="notifications" element={<RequireAuth><NotificationsPage /></RequireAuth>} />
        <Route path="notifications/announcements/:id" element={<RequireAuth><AnnouncementPage /></RequireAuth>} />
        {/* 退会（本人）。完了画面はログアウトした状態で表示する */}
        <Route path="withdrawal" element={<RequireAuth><WithdrawalPage /></RequireAuth>} />
        <Route path="withdrawal/complete" element={<WithdrawalCompletePage />} />

        {/* Programs (logged in, own drafts) */}
        <Route path="my/programs" element={<RequireAuth><MyProgramsPage /></RequireAuth>} />
        <Route path="my/programs/new" element={<RequireAuth><ProgramEditorPage key="new" /></RequireAuth>} />
        <Route path="my/programs/:id" element={<RequireAuth><ProgramPreviewPage /></RequireAuth>} />
        <Route path="my/programs/:id/edit" element={<RequireAuth><ProgramEditorPage /></RequireAuth>} />
        <Route path="my/programs/:id/sale" element={<RequireAuth><ProgramSaleConfirmPage /></RequireAuth>} />
        <Route path="my/favorites" element={<RequireAuth><FavoritesPage /></RequireAuth>} />

        {/* Training logs (logged in, own records only; recording needs a recordable purchased program) */}
        <Route path="training" element={<RequireAuth><TrainingLogListPage /></RequireAuth>} />
        <Route path="training/new" element={<RequireAuth><TrainingLogEditorPage key="new" /></RequireAuth>} />
        <Route path="training/:id/edit" element={<RequireAuth><TrainingLogEditorPage /></RequireAuth>} />

        {/* Demo purchases and refund requests (logged in; demo: state only, no real refund) */}
        <Route path="purchases" element={<RequireAuth><PurchaseListPage /></RequireAuth>} />
        <Route path="purchases/:id" element={<RequireAuth><PurchaseDetailPage /></RequireAuth>} />
        <Route path="purchases/:id/refund" element={<RequireAuth><RefundRequestPage /></RequireAuth>} />
        {/* 売上（販売者・デモ） */}
        <Route path="sales" element={<RequireAuth><SalesPage /></RequireAuth>} />
        {/* Seller side: refund requests for programs the user sold */}
        <Route path="sales/refunds" element={<RequireAuth><SalesRefundListPage /></RequireAuth>} />
        <Route path="sales/refunds/:id" element={<RequireAuth><SalesRefundDetailPage /></RequireAuth>} />

        {/* Reports the user made (status only) */}
        <Route path="reports" element={<RequireAuth><MyReportsPage /></RequireAuth>} />

        {/* Inquiries (logged in, own inquiries only) */}
        <Route path="inquiries" element={<RequireAuth><InquiryListPage /></RequireAuth>} />
        <Route path="inquiries/new" element={<RequireAuth><InquiryNewPage /></RequireAuth>} />
        <Route path="inquiries/:id" element={<RequireAuth><InquiryDetailPage /></RequireAuth>} />
        {/* Contact form without login (e.g. suspended users) */}
        <Route path="contact" element={<ContactPage />} />

        {/* Public programs (published only; login not required) */}
        <Route path="programs" element={<ProgramSearchPage />} />
        <Route path="programs/:id" element={<PublicProgramPage />} />
        {/* Checkout DEMO (login required): no real payment; inputs are never sent or stored. On completion only the
            program id and payment method are sent to create a demo order (development only). See src/demo/checkout */}
        <Route path="programs/:id/purchase-demo" element={<RequireAuth><DemoCheckoutPage /></RequireAuth>} />

        {/* 販売者ページ（公開。:publicId は users.public_id） */}
        <Route path="sellers/:publicId" element={<SellerPage />} />

        {/* News (published only; login not required) */}
        <Route path="news" element={<NewsListPage />} />
        <Route path="news/:id" element={<NewsDetailPage />} />

        <Route path="*" element={<p>ページが見つかりません。</p>} />
      </Route>
    </Routes>
  )
}

export default App
