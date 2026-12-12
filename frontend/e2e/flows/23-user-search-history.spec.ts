import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS, login, USERS } from '../helpers'

// 4-3 ユーザー管理：年齢確認の状態・トレーニング歴での検索と、ユーザー情報の変更履歴（項目名と日時だけ）

test('a profile change appears in the change history without its content; new search conditions', async ({ page }) => {
  await login(page, USERS.history)
  await page.goto('/profile/edit')
  await page.getByLabel('自己紹介').fill('E2E 変更履歴に残らない文')
  await page.getByRole('button', { name: /保存/ }).click()
  await expect(page).toHaveURL(/\/profile$/)

  await adminLogin(page, ADMINS.full)
  // Training history 1 year: not met (3 years needed), 0–1 years
  await page.goto('/admin/users?age_check=not_met&training_years_max=1')
  const rows = page.locator('tr.admin-row')
  await expect(rows.filter({ hasText: 'E2E変更履歴' })).toHaveCount(1)
  await expect(rows.filter({ hasText: 'E2E販売者' })).toHaveCount(0)
  await expect(page.getByLabel('年齢確認（自己申告の販売者条件）')).toHaveValue('not_met')

  await page.goto('/admin/users?age_check=met&identity=verified')
  await expect(rows.filter({ hasText: 'E2E販売者' }).first()).toBeVisible()
  await expect(rows.filter({ hasText: 'E2E変更履歴' })).toHaveCount(0)

  await page.goto('/admin/users?q=E2E%E5%A4%89%E6%9B%B4%E5%B1%A5%E6%AD%B4') // E2E変更履歴
  await page.getByRole('link', { name: 'E2E変更履歴' }).click()
  const history = page.locator('#change-history')
  await expect(history).toContainText('自己紹介')
  await expect(history).not.toContainText('E2E 変更履歴に残らない文')
})
