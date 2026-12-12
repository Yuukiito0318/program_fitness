import { expect, test } from '@playwright/test'
import { confirmDialog, openLoginPage, emailChangeToken, USER_PASSWORD } from '../helpers'

// 段階1：プロフィール画像の登録・削除（1-2）、メールアドレスの変更（1-1）、利用規約などのページ（1-3）

// 1x1 PNG
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64')

test('profile image and email change', async ({ page }) => {
  await openLoginPage(page)
  await page.getByLabel('メールアドレス').fill('mailchange@e2e.test')
  await page.getByLabel('パスワード').fill(USER_PASSWORD)
  await page.getByRole('button', { name: 'ログイン', exact: true }).click()
  await expect(page).toHaveURL(/\/profile$/)

  // 1-2: a text file is refused; a PNG is shown
  await page.locator('.avatar-upload input').setInputFiles({ name: 'note.png', mimeType: 'image/png', buffer: Buffer.from('not an image') })
  await expect(page.getByText('JPEG・PNG・WebP の画像を選んでください')).toBeVisible()
  await page.locator('.avatar-upload input').setInputFiles({ name: 'me.png', mimeType: 'image/png', buffer: PNG })
  await expect(page.getByText('プロフィール画像を登録しました。')).toBeVisible()
  await expect(page.locator('img.avatar')).toHaveAttribute('src', /^\/api\/avatars\/[a-z0-9]{16}\?v=/)
  await page.getByRole('button', { name: '画像を削除' }).click()
  await confirmDialog(page, '削除する')
  await expect(page.getByText('プロフィール画像を削除しました。')).toBeVisible()
  await expect(page.locator('img.avatar')).toHaveCount(0)

  // 1-1: request with the password → confirm from the link → the address changes
  await page.getByRole('link', { name: 'メールアドレスを変更' }).click()
  await page.getByLabel('新しいメールアドレス').fill('changed@e2e.test')
  await page.getByLabel('今のパスワード').fill('wrong-password')
  await page.getByRole('button', { name: '確認のメールを送る' }).click()
  await expect(page.locator('.field-errors')).toBeVisible()
  await page.getByLabel('今のパスワード').fill(USER_PASSWORD)
  await page.getByRole('button', { name: '確認のメールを送る' }).click()
  await expect(page.getByText('新しいメールアドレスに確認のメールを送りました。', { exact: false })).toBeVisible()
  await expect(page.getByText('changed@e2e.test')).toBeVisible()
  await expect(page.getByText('mailchange@e2e.test')).toBeVisible() // still the old address until confirmed

  await page.goto(`/confirm-email-change?token=${encodeURIComponent(emailChangeToken('mailchange@e2e.test'))}`)
  await expect(page.getByText('メールアドレスを変更しました。')).toBeVisible()
  await page.goto('/profile')
  await expect(page.locator('.details').getByText('changed@e2e.test')).toBeVisible()
})

test('terms, privacy, tokushoho and data-after-withdrawal pages are linked from the footer', async ({ page }) => {
  await page.goto('/')
  for (const [name, heading] of [
    ['利用規約', '利用規約'],
    ['プライバシーポリシー', 'プライバシーポリシー'],
    ['特定商取引法に基づく表示', '特定商取引法に基づく表示'],
    ['退会後のデータの扱い', '退会後のデータの扱い'],
  ]) {
    await page.locator('.site-footer').getByRole('link', { name }).click()
    await expect(page.getByRole('heading', { name: heading, level: 1 })).toBeVisible()
  }
  await page.goto('/terms')
  await expect(page.getByText('デモ用の仮の文章です。本番では専門家の確認を受けた文章に差し替えます。')).toBeVisible()
})
