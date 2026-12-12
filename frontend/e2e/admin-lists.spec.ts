import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS, expectNoOverflow, shot } from './helpers'

// 運営画面の一覧：901px 以上は表、900px 以下（375px）は 1 件ずつのカード。
// カードには表と同じ項目を「項目名：値」で表示し、カード全体が詳細へのリンクになる。個人情報の出し分けも表と同じ。

const LISTS = [
  { path: '/admin/users', name: 'users', firstLabel: 'ID' },
  { path: '/admin/programs', name: 'programs', firstLabel: '状態' },
  { path: '/admin/orders', name: 'orders', firstLabel: '注文番号' },
  { path: '/admin/sales', name: 'sales', firstLabel: '注文番号' },
  { path: '/admin/reviews', name: 'reviews', firstLabel: '状態' },
  { path: '/admin/reports', name: 'reports', firstLabel: '対応状況' },
  { path: '/admin/inquiries', name: 'inquiries', firstLabel: '状況' },
  { path: '/admin/refunds', name: 'refunds', firstLabel: '状態' },
  { path: '/admin/news', name: 'news', firstLabel: '状態' },
] as const

test('every admin list is a table on PC and cards at 375px', async ({ page }, testInfo) => {
  const mobile = testInfo.project.name === 'screens-mobile'
  await adminLogin(page, ADMINS.full)

  for (const list of LISTS) {
    await page.goto(list.path)
    const firstRow = page.locator('tr.admin-row').first()
    await expect(firstRow, `${list.path} has rows`).toBeVisible()
    const header = page.locator('.admin-table thead')
    const cell = firstRow.locator('td').first()
    await expect(cell).toHaveAttribute('data-label', list.firstLabel)

    if (mobile) {
      await expect(header, `${list.path}: no table header on cards`).toBeHidden()
      expect(await firstRow.evaluate((el) => getComputedStyle(el).display), `${list.path}: row is a card`).toBe('block')
      // The column name is shown in front of the value
      expect(await cell.evaluate((el) => getComputedStyle(el, '::before').content)).toBe(`"${list.firstLabel}"`)
      // The whole card links to the detail page: clicking the card's right edge opens it
      await firstRow.scrollIntoViewIfNeeded()
      const box = (await firstRow.boundingBox())!
      await page.mouse.click(box.x + box.width - 12, box.y + box.height / 2)
      await expect(page).not.toHaveURL(new RegExp(`${list.path}$`))
      await page.goBack()
      await expect(page.locator('tr.admin-row').first()).toBeVisible()
    } else {
      await expect(header).toBeVisible()
      expect(await firstRow.evaluate((el) => getComputedStyle(el).display)).toBe('table-row')
    }

    await shot(page, testInfo, `admin-1x-list-${list.name}`)
    await expectNoOverflow(page, testInfo, `admin-1x-list-${list.name}`)
  }
})

test('cards hide personal information the same way as the table', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'screens-mobile', 'the card layout is only at 900px and below')
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/orders')
  await expect(page.locator('tr.admin-row').first()).toContainText('@e2e.test')

  await page.context().clearCookies()
  await adminLogin(page, ADMINS.limited)
  await page.goto('/admin/orders')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await expect(page.locator('.admin-table')).not.toContainText('@e2e.test')
  await shot(page, testInfo, 'admin-1x-list-orders-without-personal-info')
})
