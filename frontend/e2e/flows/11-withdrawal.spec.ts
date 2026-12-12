import { readFile } from 'node:fs/promises'
import { expect, test, type Page } from '@playwright/test'
import { confirmDialog, openLoginPage, adminLogin, ADMINS, login, openPurchase, PROGRAMS, USER_PASSWORD, USERS } from '../helpers'

// 退会（W1-W10）：CSV ダウンロード → 本人の退会 → ログインできない／販売者の退会後も購入者は閲覧できる／運営の退会処理

async function withdraw(page: Page) {
  await page.goto('/profile')
  await page.getByRole('link', { name: '退会について確認する' }).click()
  await expect(page.getByRole('heading', { name: '退会すると起きること' })).toBeVisible()
  await page.getByLabel('パスワード（本人確認のため）').fill(USER_PASSWORD)
  await page.getByText('上記の「退会すると起きること」を確認しました').click()
  await page.getByRole('button', { name: '退会する' }).click()
  await confirmDialog(page, '退会する')
  await expect(page.getByRole('heading', { name: '退会が完了しました' })).toBeVisible()
}

async function expectLoginRefused(page: Page, email: string) {
  await openLoginPage(page)
  await page.getByLabel('メールアドレス').fill(email)
  await page.getByLabel('パスワード').fill(USER_PASSWORD)
  await page.getByRole('button', { name: 'ログイン', exact: true }).click()
  await expect(page.getByText('メールアドレスまたはパスワードが正しくありません。')).toBeVisible()
  await expect(page).toHaveURL(/\/login$/)
}

test('a user downloads the training log CSV, withdraws, and can no longer log in', async ({ page }) => {
  await login(page, USERS.leaver)
  await page.goto('/profile')
  const downloadPromise = page.waitForEvent('download')
  await page.getByRole('link', { name: 'トレーニングメモを CSV でダウンロード' }).click()
  const download = await downloadPromise
  expect(download.suggestedFilename()).toMatch(/^training-logs-\d{8}\.csv$/)
  const csv = await readFile(await download.path(), 'utf8')
  expect(csv.charCodeAt(0)).toBe(0xfeff) // BOM (Excel)
  const lines = csv.slice(1).trim().split('\r\n')
  expect(lines[0]).toBe('実施日,プログラム名,種目名,セット数,重量（kg）,回数,コメント,時間（分）,距離（km）,食事のメモ')
  expect(lines[1]).toMatch(/^\d{4}-\d{2}-\d{2},E2E 脚の日,スクワット,2,100 \/ 100,5 \/ 5,E2E 体調よし,,,$/)

  await withdraw(page)
  await expect(page.getByText('ログイン中だったすべての端末でログアウトしました。')).toBeVisible()
  await expect(page.getByText('退会から1年保存した後に削除します。', { exact: false })).toBeVisible()
  await expectLoginRefused(page, USERS.leaver)
})

test('after a seller withdraws, the buyer still views the purchase and the seller is 退会したユーザー', async ({ page }) => {
  await login(page, USERS.quitter)
  await page.goto('/withdrawal')
  await expect(page.getByText(`「${PROGRAMS.quitter}」（1件）`)).toBeVisible()
  await withdraw(page)
  await expect(page.getByText(`販売中だったプログラム（「${PROGRAMS.quitter}」）を販売停止にしました。`)).toBeVisible()

  // The program left search
  await page.goto('/programs')
  await expect(page.getByText('プログラムを探す').first()).toBeVisible()
  await expect(page.getByRole('link', { name: PROGRAMS.quitter })).toHaveCount(0)

  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.quitter)
  await expect(page.getByText('販売者：退会したユーザー')).toBeVisible()
  await expect(page.locator('.watermark').first()).toContainText('E2E購入者')
  await expect(page.getByText('スクワット').first()).toBeVisible()
})

test('an operator withdraws a user with a required reason', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/users?q=E2E退会処理の対象')
  await page.getByRole('link', { name: 'E2E退会処理の対象' }).click()
  const form = page.locator('form', { has: page.getByRole('heading', { name: '退会処理' }) })
  await expect(form.getByRole('button', { name: '退会処理を行う' })).toBeDisabled()
  await form.getByLabel('退会処理の理由（必須）').fill('E2E：規約違反の繰り返し')
  await form.getByRole('button', { name: '退会処理を行う' }).click()
  await confirmDialog(page, '退会処理を行う')
  await expect(page.getByText('退会処理を行いました。本人に通知メールを送信します。')).toBeVisible()
  await expect(page.locator('.withdrawal-record')).toContainText('運営の退会処理')
  await expect(page.locator('.withdrawal-record')).toContainText('E2E：規約違反の繰り返し')

  await page.context().clearCookies()
  await expectLoginRefused(page, USERS.target)
})
