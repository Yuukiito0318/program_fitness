import { expect, test } from '@playwright/test'
import { login, USERS } from '../helpers'

// 下書き保存：案内（「下書きはタイトルだけで保存できます」）のとおり、タイトルだけで保存できる。
// 何も入力していない種目の行は無視され、一部だけ入力した行は今までどおりエラーになる。
test('a draft can be saved with only a title', async ({ page }) => {
  await login(page, USERS.seller)
  await page.goto('/my/programs/new')
  await expect(page.getByText('下書きはタイトルだけで保存できます')).toBeVisible()
  await page.getByLabel('タイトル（必須）').fill('E2E タイトルだけの下書き')
  await page.getByRole('button', { name: '下書き保存してプレビュー' }).click()
  await expect(page.getByText('下書きを保存しました。')).toBeVisible()
  await expect(page.getByRole('heading', { name: 'E2E タイトルだけの下書き' })).toBeVisible()
})

test('a partly filled exercise row is still an error on that row', async ({ page }) => {
  await login(page, USERS.seller)
  await page.goto('/my/programs/new')
  await page.getByLabel('タイトル（必須）').fill('E2E 種目名なしの下書き')
  // Second exercise row: only the number of sets, no name
  await page.getByRole('button', { name: '＋ 種目を追加' }).click()
  await page.getByLabel('セット数').nth(1).fill('3')
  await page.getByRole('button', { name: '下書き保存してプレビュー' }).click()

  await expect(page.getByText('入力内容を確認してください。')).toBeVisible()
  const secondExercise = page.locator('.exercise').nth(1)
  await expect(secondExercise.getByText('種目名を入力してください')).toBeVisible()
  await expect(page.locator('.exercise').first().getByText('種目名を入力してください')).toHaveCount(0)
  await expect(page).toHaveURL(/\/my\/programs\/new$/)
})
