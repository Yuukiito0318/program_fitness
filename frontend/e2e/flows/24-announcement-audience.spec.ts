import { expect, test, type Page } from '@playwright/test'
import { adminLogin, ADMINS, confirmDialog, login, USERS } from '../helpers'

// 4-5 お知らせの対象・期間：
//   「購入したことがある人」向けは、注文のある購入者には表示され、注文のない人には表示されない。
//   配信開始を未来にすると「予約中」になり、開始までは誰の通知にも出ない。
const BUYERS_TITLE = 'E2E：購入者向けのお知らせ'
const SCHEDULED_TITLE = 'E2E：予約したお知らせ'

const pad = (n: number) => String(n).padStart(2, '0')
function localInput(d: Date) {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`
}

async function createAnnouncement(page: Page, title: string, setup: () => Promise<void>) {
  await page.goto('/admin/announcements/new')
  await page.getByLabel('タイトル（必須）').fill(title)
  await page.getByLabel('本文（必須）').fill(`${title}の本文です。`)
  await setup()
  await page.getByRole('button', { name: '下書き保存' }).click()
  await expect(page.getByText('下書きを保存しました。')).toBeVisible()
}

async function notificationTitles(page: Page) {
  await page.goto('/notifications')
  await expect(page.getByText('読み込み中…')).toHaveCount(0)
  await expect(page.getByRole('heading', { name: '通知' })).toBeVisible()
}

test('announcements reach only their audience, and scheduled ones wait for their start', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await createAnnouncement(page, BUYERS_TITLE, async () => {
    await page.getByRole('radio', { name: /^購入したことがある人/ }).check()
  })
  await expect(page.locator('.announcement-admin-meta')).toContainText('購入したことがある人')
  await page.getByRole('button', { name: '配信する' }).click()
  await confirmDialog(page, '配信する')
  await expect(page.getByText('配信しました。「購入したことがある人」の通知に表示されます。')).toBeVisible()

  const start = new Date(Date.now() + 2 * 60 * 60 * 1000)
  await createAnnouncement(page, SCHEDULED_TITLE, async () => {
    await page.getByLabel('配信開始日時（任意・予約）').fill(localInput(start))
  })
  await page.getByRole('button', { name: '予約して配信する' }).click()
  await confirmDialog(page, '予約して配信する')
  await expect(page.getByText('配信を予約しました。', { exact: false })).toBeVisible()

  // The list shows 予約中 / 配信中 and the audience
  const scheduledRow = page.locator('tr', { hasText: SCHEDULED_TITLE })
  await expect(scheduledRow).toContainText('予約中')
  await expect(scheduledRow).toContainText('全員')
  const buyersRow = page.locator('tr', { hasText: BUYERS_TITLE })
  await expect(buyersRow).toContainText('配信中')
  await expect(buyersRow).toContainText('購入したことがある人')

  // A buyer with demo orders sees the buyers' one, but not the scheduled one yet
  await page.context().clearCookies()
  await login(page, USERS.buyer)
  await notificationTitles(page)
  await expect(page.locator('.notification-item', { hasText: BUYERS_TITLE })).toBeVisible()
  await expect(page.locator('.notification-item', { hasText: SCHEDULED_TITLE })).toHaveCount(0)

  // A user without orders sees neither
  await page.context().clearCookies()
  await login(page, USERS.young)
  await notificationTitles(page)
  await expect(page.locator('.notification-item', { hasText: BUYERS_TITLE })).toHaveCount(0)
  await expect(page.locator('.notification-item', { hasText: SCHEDULED_TITLE })).toHaveCount(0)
})
