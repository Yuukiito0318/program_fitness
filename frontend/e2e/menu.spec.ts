import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS, login, USERS } from './helpers'

// 9. ハンバーガーメニュー（375px）：「≡」で開閉し、項目を押すと画面が移って閉じる。Esc・外側でも閉じる。
test.skip(({ isMobile }) => !isMobile, 'the hamburger menu appears only at 900px and below')

test('user header menu opens, closes, and navigates', async ({ page }) => {
  await login(page, USERS.buyer)
  await page.goto('/')
  const toggle = page.getByRole('button', { name: 'メニューを開く' })
  const nav = page.locator('#site-menu')
  await expect(nav).toBeHidden()
  await toggle.click()
  await expect(nav).toBeVisible()
  await expect(page.getByRole('button', { name: 'メニューを閉じる' })).toHaveAttribute('aria-expanded', 'true')

  await nav.getByRole('link', { name: '探す' }).click()
  await expect(page).toHaveURL(/\/programs$/)
  await expect(nav).toBeHidden()

  await page.getByRole('button', { name: 'メニューを開く' }).click()
  await page.keyboard.press('Escape')
  await expect(nav).toBeHidden()
  await expect(page.getByRole('button', { name: 'メニューを開く' })).toBeFocused()

  // Outside the header: below the opened menu (which overlays the top of the page)
  await page.getByRole('button', { name: 'メニューを開く' }).click()
  await page.mouse.click(10, 780)
  await expect(nav).toBeHidden()
})

test('admin header menu opens, closes, and navigates', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  const menu = page.locator('#admin-menu')
  await expect(menu).toBeHidden()
  await page.getByRole('button', { name: 'メニューを開く' }).click()
  await expect(menu).toBeVisible()
  await expect(menu.getByText('ログアウト')).toBeVisible()
  await menu.getByRole('link', { name: '通報管理' }).click()
  await expect(page).toHaveURL(/\/admin\/reports$/)
  await expect(menu).toBeHidden()
})
