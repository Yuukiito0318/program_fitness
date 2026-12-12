import { expect, test } from '@playwright/test'
import { confirmDialog, openLoginPage, ADMIN_PASSWORD, adminLogin, ADMINS, invitationToken } from '../helpers'

// 運営者・権限の管理（A1-A7）：招待 → パスワード設定 → 新しい運営者でログイン → 権限どおりのメニュー →
// 権限の変更 → 無効化（ログイン中の画面も使えなくなる）

const NEW_OPERATOR = { name: 'E2E新しい運営者', email: 'new-operator@e2e.test', password: 'e2e-new-operator-pass' }

test('an invited operator sets a password, logs in with the granted menus, then is changed and disabled', async ({ browser }) => {
  // Operator manager
  const managerPage = await browser.newPage()
  await adminLogin(managerPage, ADMINS.full)
  const nav = managerPage.getByRole('navigation', { name: '運営メニュー' })
  await nav.getByRole('link', { name: '運営者管理' }).click()
  await managerPage.getByRole('link', { name: '＋ 運営者を招待' }).click()
  await managerPage.getByLabel('名前（必須）').fill(NEW_OPERATOR.name)
  await managerPage.getByLabel('メールアドレス（必須）').fill(NEW_OPERATOR.email)
  await managerPage.getByLabel(/ニュース管理/).check()
  await managerPage.getByRole('button', { name: '招待メールを送る' }).click()
  await expect(managerPage.getByText('招待しました。本人にパスワード設定のメールを送信します。')).toBeVisible()
  await expect(managerPage.locator('.badge', { hasText: '招待中' })).toBeVisible()
  const detailUrl = managerPage.url()

  // The invitee: cannot log in yet; sets a password from the link (taken from the E2E database, not an email)
  const invitee = await browser.newPage()
  await openLoginPage(invitee, '/admin/login')
  await invitee.getByLabel('メールアドレス').fill(NEW_OPERATOR.email)
  await invitee.getByLabel('パスワード').fill(NEW_OPERATOR.password)
  await invitee.getByRole('button', { name: 'ログイン', exact: true }).click()
  await expect(invitee.getByText('メールアドレスまたはパスワードが正しくありません。')).toBeVisible()

  const token = invitationToken(NEW_OPERATOR.email)
  await invitee.goto(`/admin/set-password?token=${encodeURIComponent(token)}`)
  await expect(invitee.getByText(`${NEW_OPERATOR.name} さん（${NEW_OPERATOR.email}）のパスワードを設定します。`)).toBeVisible()
  await invitee.getByLabel(/^パスワード（12文字以上）/).fill('short')
  await invitee.getByLabel('パスワード（確認）').fill('short')
  await invitee.getByRole('button', { name: 'パスワードを設定する' }).click()
  await expect(invitee.locator('.field-errors')).toBeVisible()
  await invitee.getByLabel(/^パスワード（12文字以上）/).fill(NEW_OPERATOR.password)
  await invitee.getByLabel('パスワード（確認）').fill(NEW_OPERATOR.password)
  await invitee.getByRole('button', { name: 'パスワードを設定する' }).click()
  await expect(invitee.getByText('パスワードを設定しました。運営画面にログインしてください。')).toBeVisible()

  // The link is used up
  await invitee.goto(`/admin/set-password?token=${encodeURIComponent(token)}`)
  await expect(invitee.getByText('このリンクは無効か、有効期限が切れています。', { exact: false })).toBeVisible()

  // Log in: menus follow the permissions (news yes, refunds / operators no)
  await openLoginPage(invitee, '/admin/login')
  await invitee.getByLabel('メールアドレス').fill(NEW_OPERATOR.email)
  await invitee.getByLabel('パスワード').fill(NEW_OPERATOR.password)
  await invitee.getByRole('button', { name: 'ログイン', exact: true }).click()
  const inviteeNav = invitee.getByRole('navigation', { name: '運営メニュー' })
  await expect(invitee.getByRole('heading', { name: 'ダッシュボード' })).toBeVisible()
  await expect(inviteeNav.getByRole('link', { name: 'ニュース管理' })).toBeVisible()
  await expect(inviteeNav.getByRole('link', { name: '返金審査' })).toHaveCount(0)
  await expect(inviteeNav.getByRole('link', { name: '運営者管理' })).toHaveCount(0)
  await expect(inviteeNav.getByRole('link', { name: '操作履歴' })).toHaveCount(0)

  // The manager grants refund viewing; after logging in again the menu appears
  await managerPage.goto(detailUrl)
  await expect(managerPage.locator('.badge', { hasText: '有効' })).toBeVisible()
  await managerPage.getByLabel(/返金申請の閲覧/).check()
  await managerPage.getByRole('button', { name: '保存する' }).click()
  await expect(managerPage.getByText('保存しました。')).toBeVisible()
  await invitee.reload()
  await expect(inviteeNav.getByRole('link', { name: '返金審査' })).toBeVisible()

  // Disable: the reason is required; the invitee's open screen stops working at once
  const disableForm = managerPage.locator('form', { has: managerPage.getByRole('heading', { name: '無効にする' }) })
  await expect(disableForm.getByRole('button', { name: '無効にする' })).toBeDisabled()
  await disableForm.getByLabel('無効にする理由（必須）').fill('E2E：担当の変更')
  await disableForm.getByRole('button', { name: '無効にする' }).click()
  await confirmDialog(managerPage, '無効にする')
  await expect(managerPage.getByText('無効にしました。', { exact: false })).toBeVisible()
  await expect(managerPage.locator('.badge', { hasText: '無効' })).toBeVisible()
  await invitee.reload()
  await expect(invitee).toHaveURL(/\/admin\/login/)

  // The manager cannot disable themselves (A5): the button is replaced by the reason
  await managerPage.goto('/admin/operators')
  await managerPage.locator('tr.admin-row', { hasText: '（自分）' }).getByRole('link').first().click()
  await expect(managerPage.getByText('自分自身を無効にすることはできません。')).toBeVisible()
  await expect(managerPage.getByText('自分自身の運営者管理の権限は外せません。')).toBeVisible()

  // The audit log shows the invitation and the disable, without passwords
  await managerPage.goto('/admin/audit-logs?action_type=disable_admin')
  const row = managerPage.locator('tr.admin-row', { hasText: NEW_OPERATOR.name }).first()
  await expect(row).toContainText('運営者の無効化')
  await row.getByRole('link').click()
  await expect(managerPage.locator('.audit-metadata')).toContainText('E2E：担当の変更')
  await expect(managerPage.locator('body')).not.toContainText(NEW_OPERATOR.password)
  await expect(managerPage.locator('body')).not.toContainText(ADMIN_PASSWORD)
})
