import { expect, test, type Page } from '@playwright/test'
import { confirmDialog, adminLogin, ADMINS, login, openPublicProgram, PROGRAMS, USERS } from '../helpers'

// 通知（N1-N9）：購入 → 販売者の「通知」に未読の件数 → 開くと既読／運営がお知らせを配信 → 利用者の通知に出る → 削除

export const ANNOUNCEMENT_TITLE = 'E2E メンテナンスのお知らせ'

async function readAll(page: Page) {
  await page.goto('/notifications')
  await expect(page.getByRole('heading', { name: '通知' })).toBeVisible()
  await expect(page.getByText('読み込み中…')).toHaveCount(0)
  const button = page.getByRole('button', { name: 'すべて既読にする' })
  if (await button.count()) {
    await button.click()
    await expect(page.getByText('すべて既読にしました。')).toBeVisible()
  }
}

test('a purchase reaches the seller as an unread notification, which is read when opened', async ({ page }) => {
  // Start from zero unread for the seller (earlier flows already notified them)
  await login(page, USERS.seller)
  await readAll(page)
  await expect(page.getByRole('link', { name: '通知', exact: true })).toBeVisible()
  await page.context().clearCookies()

  // Someone buys the seller's program (card demo)
  await login(page, USERS.reporter)
  await openPublicProgram(page, PROGRAMS.chest)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await page.getByText('クレジットカード', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await page.getByRole('button', { name: '成功する番号を入力（Visa）' }).click()
  await page.getByRole('button', { name: '3,000円を支払う（デモ）' }).click()
  await expect(page.getByText('デモ注文として購入履歴に保存されました（実際の決済はありません）。').first()).toBeVisible()
  // The buyer is notified too
  await page.goto('/notifications')
  await expect(page.locator('.notification-item.is-unread', { hasText: '購入が完了しました（デモ注文）' })).toBeVisible()
  await page.context().clearCookies()

  // The seller sees the unread count in the header
  await login(page, USERS.seller)
  await expect(page.getByRole('link', { name: '通知（未読 1件）' })).toBeVisible()
  await page.goto('/notifications')
  const item = page.locator('.notification-item', { hasText: 'プログラムが購入されました' }).first()
  await expect(item).toHaveClass(/is-unread/)
  await expect(item).toContainText(`「${PROGRAMS.chest}」が購入されました（デモ注文）。`)
  await expect(item).not.toContainText('E2E通報者') // no buyer information (N2)
  await item.locator('.notification-open').click()
  await expect(page).toHaveURL(/\/my\/programs\/\d+$/)
  await expect(page.getByRole('link', { name: '通知', exact: true })).toBeVisible() // badge gone

  await page.goto('/notifications')
  await expect(page.locator('.notification-item', { hasText: 'プログラムが購入されました' }).first()).not.toHaveClass(/is-unread/)
})

test('an operator publishes an announcement; users see it, and one user deletes it from their own list', async ({ page }) => {
  await adminLogin(page, ADMINS.limited) // N6: any enabled operator
  await page.getByRole('link', { name: 'お知らせ配信' }).first().click()
  await page.getByRole('link', { name: '＋ 新規作成' }).click()
  await page.getByLabel('タイトル（必須）').fill(ANNOUNCEMENT_TITLE)
  await page.getByLabel('本文（必須）').fill('E2E：12月10日 2:00〜4:00 にメンテナンスを行います。\nこの間はサービスを利用できません。')
  await page.getByRole('button', { name: '下書き保存' }).click()
  await expect(page.getByText('下書きを保存しました。')).toBeVisible()

  // Drafts are not shown to users
  await page.context().clearCookies()
  await login(page, USERS.buyer)
  await page.goto('/notifications')
  await expect(page.getByText('読み込み中…')).toHaveCount(0)
  await expect(page.getByText(ANNOUNCEMENT_TITLE)).toHaveCount(0)

  await page.context().clearCookies()
  await adminLogin(page, ADMINS.limited)
  await page.goto('/admin/announcements')
  await page.getByRole('link', { name: ANNOUNCEMENT_TITLE }).click()
  await page.getByRole('button', { name: '配信する' }).click()
  await confirmDialog(page, '配信する')
  await expect(page.getByText('配信しました。利用者全員の通知に表示されます。')).toBeVisible()

  await page.context().clearCookies()
  await login(page, USERS.buyer)
  await page.goto('/notifications')
  const item = page.locator('.notification-item', { hasText: ANNOUNCEMENT_TITLE })
  await expect(item).toHaveClass(/is-unread/)
  await item.locator('.notification-open').click()
  await expect(page.getByRole('heading', { name: ANNOUNCEMENT_TITLE })).toBeVisible()
  await expect(page.getByText('この間はサービスを利用できません。')).toBeVisible()
  await page.getByRole('link', { name: '← 通知' }).click()
  await expect(item).not.toHaveClass(/is-unread/)
  await item.getByRole('button', { name: /を削除/ }).click()
  await confirmDialog(page, '削除する')
  await expect(page.getByText('お知らせを一覧から削除しました。')).toBeVisible()
  await expect(page.locator('.notification-item', { hasText: ANNOUNCEMENT_TITLE })).toHaveCount(0)

  // Other users still see it
  await page.context().clearCookies()
  await login(page, USERS.seller)
  await page.goto('/notifications')
  await expect(page.locator('.notification-item', { hasText: ANNOUNCEMENT_TITLE })).toBeVisible()
})
