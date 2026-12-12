import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS, backdateOrder, confirmDialog, login, logout, openPublicProgram, USERS } from '../helpers'

// 段階3：購入 → 販売者の「売上」に出る → 運営が「支払済み（デモ）」を記録 → 販売者の支払履歴に出る・通知が届く
const PAYOUT_SELLER = 'E2E支払いの販売者'
const PAYOUT_PROGRAM = 'E2E 支払いの日'
const NOTICE = 'デモのため、実際の支払いは行われません'

test('a purchase appears in the seller sales, the operator records the payment, the seller sees it', async ({ page }) => {
  await login(page, USERS.reporter)
  await openPublicProgram(page, PAYOUT_PROGRAM)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await page.getByText('クレジットカード', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await page.getByRole('button', { name: '成功する番号を入力（Visa）' }).click()
  await page.getByRole('button', { name: '1,999円を支払う（デモ）' }).click()
  await expect(page.getByText('デモ注文として購入履歴に保存されました（実際の決済はありません）。').first()).toBeVisible()
  await logout(page)

  // Seller: 1,999円 − 8%（159円。切り捨て）= 1,840円, no buyer information
  await login(page, USERS.payoutSeller)
  await page.goto('/my/programs')
  await page.getByRole('link', { name: '売上', exact: true }).click()
  await expect(page.getByRole('heading', { name: '売上', exact: true })).toBeVisible()
  await expect(page.getByText(NOTICE)).toBeVisible()
  await expect(page.locator('#sales-products')).toContainText('1,840円')
  await expect(page.locator('#sales-upcoming')).toContainText('1,840円')
  await expect(page.locator('#sales-payouts')).toContainText('支払いの記録はまだありません。')
  const order = page.locator('#sales-orders li')
  await expect(order).toHaveCount(1)
  await expect(order).toContainText('未払い')
  await expect(order).toContainText('159円')
  await expect(order).toContainText('未確定') // 決済手数料
  await expect(page.locator('main')).not.toContainText('E2E通報者')
  const orderNumber = (await order.locator('dd.mono').textContent())!.trim()
  // Only their own sales
  await expect(page.locator('#sales-orders')).not.toContainText('E2E 脚の日')

  // Operator: this week's order cannot be recorded yet
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/sales/payouts')
  const target = page.locator('.admin-table').first().locator('tr.admin-row', { hasText: PAYOUT_SELLER })
  await expect(target).toContainText('支払日前')
  await expect(target.getByRole('button')).toHaveCount(0)

  backdateOrder(orderNumber) // E2E database only: bought two weeks earlier
  await page.reload()
  await expect(page.getByText(NOTICE)).toBeVisible()
  await expect(target).toContainText('1,840円')
  // Cancel: nothing is recorded
  await target.getByRole('button', { name: '支払済み（デモ）を記録' }).click()
  await page.getByRole('dialog').getByRole('button', { name: 'キャンセル' }).click()
  await expect(target).toHaveCount(1)
  await target.getByRole('button', { name: '支払済み（デモ）を記録' }).click()
  await confirmDialog(page, '記録する')
  await expect(target).toHaveCount(0) // not payable twice
  await expect(page.locator('.admin-table').nth(1).locator('tr.admin-row', { hasText: PAYOUT_SELLER })).toContainText('1,840円')

  // The order list shows the state, the audit log keeps the record
  await page.goto(`/admin/sales?order_number=${orderNumber}`)
  const row = page.locator('tr.admin-row')
  await expect(row).toHaveCount(1)
  await expect(row).toContainText('支払済み（デモ）')
  await page.goto('/admin/audit-logs')
  await expect(page.locator('main')).toContainText('支払')

  // Seller (still logged in on the user side): payment history and notification
  await page.goto('/notifications')
  await page.getByText('支払いが完了しました（デモ）').first().click()
  await expect(page).toHaveURL(/\/sales$/)
  await expect(page.locator('#sales-payouts')).toContainText('1,840円')
  await expect(page.locator('#sales-payouts')).toContainText('支払済み（デモ）')
  await expect(page.locator('#sales-upcoming')).toContainText('受取予定の売上はありません。')
})

test('an operator without the permission can view but not record', async ({ page }) => {
  await adminLogin(page, ADMINS.limited)
  await page.goto('/admin/sales/payouts')
  await expect(page.getByText('支払いを記録する権限がないため、閲覧だけできます。')).toBeVisible()
  await expect(page.locator('.admin-table').first().locator('tr.admin-row').first()).toBeVisible()
  await expect(page.getByRole('button', { name: '支払済み（デモ）を記録' })).toHaveCount(0)
  await expect(page.locator('main')).not.toContainText('@e2e.test') // personal information is hidden
})
