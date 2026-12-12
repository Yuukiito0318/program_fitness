import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS } from '../helpers'

// 4-2 ダッシュボード：日別・月別の切り替えと、取引・決済の表（デモ注文）

test('the dashboard shows day and month tables for users, transactions and payments', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin')
  const users = page.locator('#dashboard-users')
  await expect(users.locator('tbody tr')).toHaveCount(14) // the last 14 days
  await expect(page.locator('#dashboard-transactions')).toContainText('デモ注文の集計です')
  await expect(page.locator('#dashboard-payments')).toContainText('「未払い」「失敗」は対象外')
  // The seeded orders were bought within the last two weeks: there are sales in the totals
  await expect(page.locator('#dashboard-transactions tfoot')).not.toContainText(/合計\s*0\s/)

  await page.getByLabel('集計の単位').selectOption('month')
  await expect(page).toHaveURL(/unit=month/)
  await expect(users.locator('tbody tr')).toHaveCount(6)
  await expect(users.locator('tbody tr').last().locator('th')).toHaveText(/^\d{4}-\d{2}$/)

  const now = new Date()
  const month = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`
  await page.getByLabel('開始月').fill(month(new Date(now.getFullYear(), now.getMonth() - 1, 1)))
  await page.getByLabel('終了月').fill(month(now))
  await page.getByRole('button', { name: '表示' }).click()
  await expect(users.locator('tbody tr')).toHaveCount(2)
})
