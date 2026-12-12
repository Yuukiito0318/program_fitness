import { expect, test } from '@playwright/test'
import { confirmDialog, adminLogin, ADMINS, login, USERS } from '../helpers'

// お知らせの配信取り消し（P7）：配信 → 利用者に見える → 理由を入れて取り消し → 利用者の一覧から消える・取り消し済みとして残る

const TITLE = 'E2E 取り消すお知らせ'

test('a published announcement is retracted with a reason and disappears from users’ lists', async ({ page }) => {
  await adminLogin(page, ADMINS.limited) // N6: any enabled operator
  await page.goto('/admin/announcements/new')
  await page.getByLabel('タイトル（必須）').fill(TITLE)
  await page.getByLabel('本文（必須）').fill('E2E：このお知らせは配信を取り消します。')
  await page.getByRole('button', { name: '下書き保存' }).click()
  await expect(page.getByText('下書きを保存しました。')).toBeVisible()
  await page.getByRole('button', { name: '配信する' }).click()
  await confirmDialog(page, '配信する')
  await expect(page.getByText('配信しました。', { exact: false })).toBeVisible()

  await page.context().clearCookies()
  await login(page, USERS.buyer)
  await page.goto('/notifications')
  await expect(page.locator('.notification-item', { hasText: TITLE })).toBeVisible()

  await page.context().clearCookies()
  await adminLogin(page, ADMINS.limited)
  await page.goto('/admin/announcements')
  await page.getByRole('link', { name: TITLE }).click()
  const form = page.locator('form', { has: page.getByRole('heading', { name: '配信を取り消す' }) })
  await expect(form.getByRole('button', { name: '配信を取り消す' })).toBeDisabled()
  await form.getByLabel('取り消しの理由（必須）').fill('E2E：内容に誤りがあったため')
  await form.getByRole('button', { name: '配信を取り消す' }).click()
  await confirmDialog(page, '配信を取り消す')
  await expect(page.getByText('配信を取り消しました。利用者の通知一覧から消えました。')).toBeVisible()
  await expect(page.locator('tr.admin-row', { hasText: TITLE })).toContainText('取り消し済み')

  await page.getByRole('link', { name: TITLE }).click()
  await expect(page.getByRole('heading', { name: 'お知らせ（配信取り消し済み）' })).toBeVisible()
  await expect(page.getByText('E2E：内容に誤りがあったため')).toBeVisible()
  await expect(page.getByRole('button', { name: '保存する' })).toHaveCount(0)

  await page.context().clearCookies()
  await login(page, USERS.buyer)
  await page.goto('/notifications')
  await expect(page.getByText('読み込み中…')).toHaveCount(0)
  await expect(page.locator('.notification-item', { hasText: TITLE })).toHaveCount(0)
})
