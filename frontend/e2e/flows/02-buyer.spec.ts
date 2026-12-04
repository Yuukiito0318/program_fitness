import { expect, test } from '@playwright/test'
import { login, openPublicProgram, openPurchase, PROGRAMS, USERS } from '../helpers'

// 2. 購入者：検索 → 公開詳細 → 購入デモ（カード決済） → 完了画面の注文番号 → 購入履歴 → 閲覧（透かし・無断転載禁止） → トレーニングメモ
test('buyer purchases with the card demo, views the program and records a training log', async ({ page }) => {
  await login(page, USERS.buyer)
  await openPublicProgram(page, PROGRAMS.legs)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()

  await expect(page.getByText('デモです。実際の請求・決済・返金は発生しません。')).toBeVisible()
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await page.getByText('クレジットカード', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await page.getByRole('button', { name: '成功する番号を入力（Visa）' }).click()
  await page.getByRole('button', { name: '3,000円を支払う（デモ）' }).click()

  await expect(page.getByText('デモ注文として購入履歴に保存されました（実際の決済はありません）。').first()).toBeVisible()
  const orderNumber = page.locator('.alert-success .demo-mono')
  await expect(orderNumber).toHaveText(/^DEMO-\d{8}-[A-Z0-9]{6}$/)

  await openPurchase(page, PROGRAMS.legs)
  await expect(page.locator('.watermark').first()).toContainText('E2E購入者')
  await expect(page.getByText('無断での複製・転載・配布を禁止します。')).toBeVisible()

  await page.goto('/training/new')
  await page.getByLabel('プログラム').selectOption({ label: PROGRAMS.legs })
  await page.getByRole('button', { name: /スクワット/ }).click()
  await page.getByRole('textbox', { name: '1セット目の重量（kg）', exact: true }).fill('100')
  await page.getByRole('textbox', { name: '1セット目の回数', exact: true }).fill('5')
  await page.getByRole('button', { name: '記録する' }).click()
  await expect(page.getByText('記録しました。')).toBeVisible()
  await expect(page.locator('.training-log').first()).toContainText('スクワット')
})
