import { expect, test } from '@playwright/test'
import { confirmDialog, adminLogin, ADMINS, login, openPublicProgram, PROGRAMS, USERS } from '../helpers'

// 6. 通報：別のユーザーがレビューを通報 → 運営の通報管理で「対応中」→「対応済み」（メモ必須）
test('a user reports a review and the operator handles it', async ({ page }) => {
  await login(page, USERS.reporter)
  await openPublicProgram(page, PROGRAMS.legs)
  const review = page.locator('.review-item', { hasText: 'E2E の既存レビュー（通報の確認用）' })
  await review.getByRole('button', { name: /このレビューを通報する/ }).click()
  await review.getByLabel('理由の種類（必須）').selectOption('harassment')
  await review.getByLabel('詳細（必須）').fill('E2E：攻撃的な表現があります')
  await review.getByRole('button', { name: '通報する', exact: true }).click()
  await expect(review.getByText('通報を受け付けました。運営が確認します。')).toBeVisible()

  await page.goto('/reports')
  await expect(page.getByText('受付済み')).toBeVisible()

  await adminLogin(page, ADMINS.full)
  await page.getByRole('link', { name: /未対応の通報/ }).click()
  await page.getByRole('link', { name: /レビュー：/ }).first().click()
  await page.getByText('対応中', { exact: true }).last().click()
  await page.getByRole('button', { name: '変更する' }).click()
  await confirmDialog(page, '変更する')
  await expect(page.getByText('対応状況を「対応中」に変更しました。')).toBeVisible()

  await page.locator('label.radio-line', { hasText: '対応済み' }).click()
  await page.getByRole('button', { name: '変更する' }).click()
  // The memo is checked before the confirmation: no dialog opens, the error is shown
  await expect(page.getByRole('dialog')).toHaveCount(0)
  await expect(page.getByText('対応内容のメモを入力してください')).toBeVisible()
  await page.getByLabel('対応内容のメモ（必須・運営内部）').fill('E2E：レビュー管理で確認した')
  await page.getByRole('button', { name: '変更する' }).click()
  await confirmDialog(page, '変更する')
  await expect(page.getByText('対応状況を「対応済み」に変更しました。')).toBeVisible()
  await expect(page.getByText('対応を終えた通報です。')).toBeVisible()
})
