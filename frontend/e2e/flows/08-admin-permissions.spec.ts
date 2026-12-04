import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS } from '../helpers'

// 8. 権限：権限の少ない運営者では、返金審査・お問い合わせのメニューが出ない（全権限の運営者には出る）
test('menus depend on operator permissions', async ({ page }) => {
  await adminLogin(page, ADMINS.limited)
  const nav = page.getByRole('navigation', { name: '運営メニュー' })
  await expect(nav.getByRole('link', { name: '商品管理' })).toBeVisible()
  await expect(nav.getByRole('link', { name: '返金審査' })).toHaveCount(0)
  await expect(nav.getByRole('link', { name: 'お問い合わせ' })).toHaveCount(0)

  await page.context().clearCookies()
  await adminLogin(page, ADMINS.full)
  await expect(nav.getByRole('link', { name: '返金審査' })).toBeVisible()
  await expect(nav.getByRole('link', { name: 'お問い合わせ' })).toBeVisible()
})
