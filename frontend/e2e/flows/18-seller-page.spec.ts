import { expect, test } from '@playwright/test'
import { login, openPublicProgram, PROGRAMS, USERS } from '../helpers'

// 18. 段階2：ホームのおすすめ → 公開詳細 → 販売者ページ（実績・商品・レビュー・通報）、検索の目的（区分）と分割法
test('home recommended programs lead to the detail and the seller page', async ({ page }) => {
  await login(page, USERS.reporter)
  await page.goto('/')
  const card = page.locator('#recommended .program-card', { hasText: PROGRAMS.recommended })
  await expect(card).toContainText('4.0（3件）')
  // Fewer than 3 reviews: not recommended
  await expect(page.locator('#recommended')).not.toContainText(PROGRAMS.legs)
  await card.getByRole('link').first().click()
  await expect(page.getByRole('heading', { name: PROGRAMS.recommended })).toBeVisible()

  // From the review section's seller name
  await page.locator('#reviews').getByRole('link', { name: 'E2E販売者' }).click()
  await expect(page).toHaveURL(/\/sellers\/[a-z0-9]{16}$/)
  await expect(page.getByRole('heading', { name: 'E2E販売者' })).toBeVisible()
  await expect(page.getByRole('heading', { name: '販売実績' })).toBeVisible()
  await expect(page.locator('.program-card', { hasText: PROGRAMS.legs })).toBeVisible()
  await expect(page.locator('.review-item', { hasText: 'E2E おすすめのレビュー1' })).toContainText(PROGRAMS.recommended)
  await expect(page.locator('main')).not.toContainText(/購入者数|購入者 ?\d+ ?人|売上/)
  await page.getByRole('button', { name: /この販売者を通報する/ }).click()
  await expect(page.locator('.report-form')).toBeVisible()

  // A product of the seller leads back to its detail, and the detail's seller card to the seller page
  await page.locator('.program-card', { hasText: PROGRAMS.arms }).getByRole('link').first().click()
  await expect(page.getByRole('heading', { name: PROGRAMS.arms })).toBeVisible()
  await page.getByRole('link', { name: '販売者ページを見る' }).click()
  await expect(page.getByRole('heading', { name: 'E2E販売者' })).toBeVisible()

  await page.goto('/sellers/nosuchseller')
  await expect(page.getByText('販売者が見つかりません。')).toBeVisible()
})

test('search by purpose (category) and split method', async ({ page }) => {
  await page.goto('/programs')
  await page.getByLabel('目的（区分）').selectOption('hypertrophy')
  await page.getByLabel('分割法').fill('上下')
  await page.getByRole('button', { name: '検索する' }).click()
  await expect(page).toHaveURL(/split_method=/)
  await expect(page.getByRole('link', { name: PROGRAMS.legs })).toBeVisible()
  await page.getByLabel('分割法').fill('存在しない分割')
  await page.getByRole('button', { name: '検索する' }).click()
  await expect(page.getByText('条件に合う公開中のプログラムはありません。')).toBeVisible()
  await openPublicProgram(page, PROGRAMS.legs)
})
