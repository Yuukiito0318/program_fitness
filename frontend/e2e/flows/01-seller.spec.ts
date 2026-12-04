import { expect, test } from '@playwright/test'
import { acceptDialogs, login, USERS } from '../helpers'

// 1. 販売者：ログイン → プログラムの作成 → プレビュー → 最終確認（同意） → 販売開始 → 検索に出る
test('seller creates a program and starts the sale after the final check', async ({ page }) => {
  acceptDialogs(page)
  await login(page, USERS.seller)

  await page.goto('/my/programs/new')
  await page.getByLabel('タイトル（必須）').fill('E2E 新作プログラム')
  await page.getByLabel('区分').selectOption('power')
  await page.getByLabel('期間').fill('4')
  await page.getByLabel('分割法').fill('全身')
  await page.getByLabel('販売価格（円）').fill('2000')
  await page.getByLabel('プログラムの内容').fill('E2E で作成したプログラムです。')
  await page.getByLabel('対象者').fill('中級者')
  await page.getByLabel('必要な器具').fill('ダンベル')
  await page.getByLabel('種目名').first().fill('ベンチプレス')
  await page.getByLabel('セット数').first().fill('3')
  await page.getByLabel('回数').first().fill('10')
  await page.getByRole('button', { name: '下書き保存してプレビュー' }).click()

  await expect(page.getByText('下書きを保存しました。')).toBeVisible()
  await expect(page.getByText('プレビュー（下書き）')).toBeVisible()
  await page.getByRole('link', { name: '販売開始の最終確認へ' }).click()

  await expect(page.getByRole('heading', { name: '販売開始の最終確認' })).toBeVisible()
  await expect(page.getByText('デモのため、実際の販売・決済は行われません。').first()).toBeVisible()
  const start = page.getByRole('button', { name: '販売を開始する' })
  await expect(start).toBeDisabled()
  await page.getByText('上記の内容と、購入者に表示される内容を確認しました').click()
  await start.click()

  await expect(page.getByText('販売を開始しました（デモ）。')).toBeVisible()
  await page.goto('/programs')
  await expect(page.getByRole('link', { name: 'E2E 新作プログラム' })).toBeVisible()
})
