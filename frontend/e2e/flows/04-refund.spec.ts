import { expect, test } from '@playwright/test'
import { confirmDialog, adminLogin, ADMINS, login, logout, openPurchase, PROGRAMS, USERS } from '../helpers'

// 4. 返金：購入者が申請 → 閲覧できなくなる → 販売者が意見を送る → 運営が却下 → 閲覧が戻る
test('refund request blocks viewing; rejection by the operator restores it', async ({ page }) => {
  await login(page, USERS.buyer)
  await page.goto('/purchases')
  const card = page.locator('.purchase-card', { hasText: PROGRAMS.shoulders })
  await card.getByRole('link', { name: '返金を申請する' }).click()
  await expect(page.getByText('デモです。状態だけが変わり、実際の返金は行われません。')).toBeVisible()
  await page.getByLabel('返金理由（必須）').fill('E2E：内容が説明と違いました')
  await page.getByRole('button', { name: '返金を申請する' }).click()
  await confirmDialog(page, '申請する')
  await expect(page.getByText('返金申請を受け付けました。')).toBeVisible()

  await openPurchase(page, PROGRAMS.shoulders)
  await expect(page.getByText('返金申請の審査中のため、このプログラムは閲覧できません。')).toBeVisible()

  // The operator decides after the seller's response (or after the seller's 120-hour deadline).
  await logout(page)
  await login(page, USERS.seller)
  await page.goto('/sales/refunds')
  await page.locator('.purchase-card', { hasText: PROGRAMS.shoulders }).getByRole('link', { name: '内容を確認して意見を送る' }).click()
  await page.getByLabel('販売者の意見・対応内容（必須）').fill('E2E：説明を追記しました')
  await page.getByRole('button', { name: '運営へ送信する' }).click()
  await confirmDialog(page, '送信する')
  await expect(page.getByText('運営へ意見・対応申請を送信しました。')).toBeVisible()

  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/refunds')
  await page.getByRole('link', { name: PROGRAMS.shoulders }).click()
  await page.getByText('却下する（購入者の閲覧権限を回復）').click()
  await page.getByLabel('判断理由（必須・運営内部）').fill('E2E：返金理由に当たらない')
  await page.getByRole('button', { name: '判断を確定する' }).click()
  await confirmDialog(page, '確定する')
  await expect(page.getByText('却下しました。購入者の閲覧権限を回復しました。')).toBeVisible()

  await logout(page)
  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.shoulders)
  await expect(page.getByText('無断での複製・転載・配布を禁止します。')).toBeVisible()
})
