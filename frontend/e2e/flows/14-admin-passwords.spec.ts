import { expect, test, type Page } from '@playwright/test'
import { confirmDialog, openLoginPage, ADMIN_PASSWORD, adminLogin, ADMINS, invitationToken } from '../helpers'

// 運営者のパスワード（P1-P5）：自分で変更する／管理者が再設定のメールを送る → リンクから設定 → ログイン

async function operatorLogin(page: Page, email: string, password: string) {
  await openLoginPage(page, '/admin/login')
  await page.getByLabel('メールアドレス').fill(email)
  await page.getByLabel('パスワード').fill(password)
  await page.getByRole('button', { name: 'ログイン', exact: true }).click()
}

test('an operator changes their own password and logs in with it', async ({ page }) => {
  const NEW = 'e2e-changed-password-1'
  await operatorLogin(page, 'pw@e2e.test', ADMIN_PASSWORD)
  await expect(page.getByRole('heading', { name: 'ダッシュボード' })).toBeVisible()
  // The login screen has no "forgot password" link (decided)
  await page.getByRole('link', { name: 'パスワードの変更' }).first().click()
  await expect(page.getByRole('heading', { name: 'パスワードの変更' })).toBeVisible()

  await page.getByLabel('今のパスワード').fill('wrong-password-123')
  await page.getByLabel(/^新しいパスワード（12文字以上）/).fill(NEW)
  await page.getByLabel('新しいパスワード（確認）').fill(NEW)
  await page.getByRole('button', { name: 'パスワードを変更する' }).click()
  await expect(page.locator('.field-errors')).toBeVisible()

  await page.getByLabel('今のパスワード').fill(ADMIN_PASSWORD)
  await page.getByRole('button', { name: 'パスワードを変更する' }).click()
  await expect(page.getByText('パスワードを変更しました。ほかの端末のログインは解除されました。')).toBeVisible()
  await page.reload()
  await expect(page.getByRole('heading', { name: 'パスワードの変更' })).toBeVisible() // still logged in here

  await page.context().clearCookies()
  await operatorLogin(page, 'pw@e2e.test', ADMIN_PASSWORD)
  await expect(page.getByText('メールアドレスまたはパスワードが正しくありません。')).toBeVisible()
  await operatorLogin(page, 'pw@e2e.test', NEW)
  await expect(page.getByRole('heading', { name: 'ダッシュボード' })).toBeVisible()
})

test('a manager sends a password-reset email; the link sets a new password once', async ({ page }) => {
  const NEW = 'e2e-reset-password-12'
  await openLoginPage(page, '/admin/login')
  await expect(page.getByText(/パスワードを忘れ/)).toHaveCount(0)

  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/operators')
  await page.getByRole('link', { name: 'E2Eパスワード再設定' }).click()
  await page.getByRole('button', { name: 'パスワード再設定のメールを送る' }).click()
  await confirmDialog(page, 'メールを送る')
  await expect(page.getByText('パスワード再設定のメールを送信しました。', { exact: false })).toBeVisible()

  // The manager cannot send one to themself (P3)
  await page.goto('/admin/operators')
  await page.locator('tr.admin-row', { hasText: '（自分）' }).getByRole('link').first().click()
  await expect(page.getByText('自分自身には送れません。パスワードの変更から変更してください。')).toBeVisible()

  await page.context().clearCookies()
  const token = invitationToken('reset@e2e.test', 'password_reset')
  await page.goto(`/admin/reset-password?token=${encodeURIComponent(token)}`)
  await expect(page.getByRole('heading', { name: '運営画面のパスワード再設定' })).toBeVisible()
  await page.getByLabel(/^パスワード（12文字以上）/).fill(NEW)
  await page.getByLabel('パスワード（確認）').fill(NEW)
  await page.getByRole('button', { name: '新しいパスワードを設定する' }).click()
  await expect(page.getByText('新しいパスワードを設定しました。運営画面にログインしてください。')).toBeVisible()

  await page.goto(`/admin/reset-password?token=${encodeURIComponent(token)}`)
  await expect(page.getByText('このリンクは無効か、有効期限が切れています。', { exact: false })).toBeVisible()
  await operatorLogin(page, 'reset@e2e.test', NEW)
  await expect(page.getByRole('heading', { name: 'ダッシュボード' })).toBeVisible()
})
