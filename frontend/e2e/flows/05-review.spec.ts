import { expect, test } from '@playwright/test'
import { login, openPublicProgram, openPurchase, PROGRAMS, USERS } from '../helpers'

// 5. レビュー：購入完了から10日たった注文でレビューを投稿 → 公開詳細に星と本文が出る
test('buyer posts a review on an order older than 10 days and it appears on the public page', async ({ page }) => {
  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.chest)
  const section = page.locator('#review')
  await section.locator('label', { hasText: '星4' }).click()
  await section.getByLabel('レビュー本文（必須）').fill('E2E：わかりやすいプログラムでした')
  await section.getByRole('button', { name: '投稿する' }).click()
  await expect(page.getByText('レビューを投稿しました。')).toBeVisible()

  await openPublicProgram(page, PROGRAMS.chest)
  const reviews = page.locator('#reviews')
  await expect(reviews.getByText('E2E：わかりやすいプログラムでした')).toBeVisible()
  await expect(reviews.locator('.review-average')).toHaveText('4.0')
  await expect(reviews.getByText('（1件）')).toBeVisible()
})
