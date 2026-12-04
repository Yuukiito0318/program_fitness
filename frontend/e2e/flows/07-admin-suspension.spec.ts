import { expect, test } from '@playwright/test'
import { acceptDialogs, adminLogin, ADMINS, login, logout, openPurchase, PROGRAMS, USERS } from '../helpers'

// 7. 運営の商品管理：運営停止 → 検索から消える → 購入者に「運営により公開が停止されたため閲覧できません」 → 解除
test('operator suspension hides the program and blocks buyers until released', async ({ page }) => {
  acceptDialogs(page)
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()
  await page.getByLabel('運営停止の理由（必須・販売者に通知されます）').fill('E2E：確認のため停止')
  await page.getByRole('button', { name: '運営停止にする' }).click()
  await expect(page.getByText('運営停止にしました。')).toBeVisible()

  await page.goto('/programs')
  await expect(page.getByRole('link', { name: PROGRAMS.legs })).toBeVisible()
  await expect(page.getByRole('link', { name: PROGRAMS.back })).toHaveCount(0)

  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.back)
  await expect(page.getByText('運営により公開が停止されたため閲覧できません。').first()).toBeVisible()

  await logout(page)
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()
  await page.getByLabel('解除の理由（必須・運営内部）').fill('E2E：問題なし')
  await page.getByRole('button', { name: '解除する' }).click()
  await expect(page.getByText('運営停止を解除しました')).toBeVisible()

  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.back)
  await expect(page.getByText('無断での複製・転載・配布を禁止します。')).toBeVisible()
})
