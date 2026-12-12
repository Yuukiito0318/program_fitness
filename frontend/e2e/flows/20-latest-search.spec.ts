import { expect, test, type Page } from '@playwright/test'
import { adminLogin, ADMINS } from '../helpers'

// 4-0：続けて検索したとき、先の検索の応答があとから届いても、最後の検索の結果が表示される。
// The answer of the first search is held back by 2.5 seconds (Playwright route), so it arrives after the second one.

async function delay(page: Page, pattern: string, match: (url: URL) => boolean) {
  await page.route(pattern, async (route) => {
    if (match(new URL(route.request().url()))) await new Promise((r) => setTimeout(r, 2500))
    await route.continue()
  })
}

test('admin user list: a slow earlier search does not overwrite the last one', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/users')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await delay(page, '**/api/admin/users?*', (url) => url.searchParams.get('q') === 'E2E購入者')

  const search = page.getByLabel('ニックネーム・メールアドレス・#ID')
  await search.fill('E2E購入者')
  await page.getByRole('button', { name: '検索' }).click()
  await search.fill('E2E販売者')
  await page.getByRole('button', { name: '検索' }).click()

  const rows = page.locator('tr.admin-row')
  await expect(rows.first()).toContainText('E2E販売者')
  await page.waitForTimeout(3500) // the slow answer has arrived by now
  await expect(rows.first()).toContainText('E2E販売者')
  await expect(page.locator('main')).not.toContainText('E2E購入者')
  await expect(page.getByText('読み込み中…')).toHaveCount(0)
})

test('public news list: a slow earlier filter does not overwrite the last one', async ({ page }) => {
  await page.goto('/news')
  await expect(page.getByText('E2E のお知らせ')).toBeVisible()
  await delay(page, '**/api/news?*', (url) => url.searchParams.get('category') === 'training')
  const category = page.locator('select[name="category"]')
  await category.selectOption('training') // has E2E のお知らせ (slow answer)
  await category.selectOption('competition') // has no news
  await expect(page.getByText('該当するニュースはありません。')).toBeVisible()
  await page.waitForTimeout(3500) // the slow answer has arrived by now
  await expect(page).toHaveURL(/category=competition/)
  await expect(page.getByText('該当するニュースはありません。')).toBeVisible()
  await expect(page.getByText('E2E のお知らせ')).toHaveCount(0)
})
