import { expect, test } from '@playwright/test'
import { confirmDialog, adminLogin, ADMINS, login, logout, openPurchase, PROGRAMS, USERS } from '../helpers'

test.describe.configure({ mode: 'serial' })

// 7. 運営の商品管理（4-4）：販売停止（旧「運営停止」）→ 検索から消える → 購入者に「運営により公開が停止されたため閲覧できません」 → 解除
test('operator 販売停止 hides the program and blocks buyers until released', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()
  await page.getByRole('radio', { name: /^販売停止/ }).check()
  await page.getByLabel('理由（必須・販売者に通知されます）').fill('E2E：確認のため停止')
  await page.getByRole('button', { name: '販売停止にする' }).click()
  await confirmDialog(page, '販売停止にする')
  await expect(page.getByText('販売停止にしました。')).toBeVisible()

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
  await confirmDialog(page, '解除する')
  await expect(page.getByText('販売停止を解除しました')).toBeVisible()

  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.back)
  await expect(page.getByText('無断での複製・転載・配布を禁止します。')).toBeVisible()
})

// 4-4 非公開：検索から消えるが、購入済みの人は閲覧できる。公開終了は危険な操作の色で、確認ダイアログを出す（ここでは取り消す）。
test('operator 非公開 keeps buyers viewing; 公開終了 is shown as a danger operation', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()

  await page.getByRole('radio', { name: /^公開終了/ }).check()
  const endButton = page.getByRole('button', { name: '公開終了にする' })
  await expect(endButton).toHaveClass(/danger-solid/)
  await page.getByLabel('理由（必須・販売者に通知されます）').fill('E2E：取り消す操作')
  await endButton.click()
  const dialog = page.getByRole('dialog')
  await expect(dialog).toContainText('二度と販売できません')
  await dialog.getByRole('button', { name: 'キャンセル' }).click()
  await expect(dialog).toHaveCount(0)

  await page.getByRole('radio', { name: /^非公開/ }).check()
  await page.getByLabel('理由（必須・販売者に通知されます）').fill('E2E：表現の確認中')
  await page.getByRole('button', { name: '非公開にする' }).click()
  await confirmDialog(page, '非公開にする')
  await expect(page.getByText('非公開にしました。')).toBeVisible()
  await expect(page.getByText('非公開（運営）').first()).toBeVisible()

  await page.goto('/programs')
  await expect(page.getByRole('link', { name: PROGRAMS.legs })).toBeVisible()
  await expect(page.getByRole('link', { name: PROGRAMS.back })).toHaveCount(0)

  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.back)
  await expect(page.getByText('無断での複製・転載・配布を禁止します。')).toBeVisible()

  await logout(page)
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()
  await page.getByLabel('解除の理由（必須・運営内部）').fill('E2E：確認済み')
  await page.getByRole('button', { name: '解除する' }).click()
  await confirmDialog(page, '解除する')
  await expect(page.getByText('非公開を解除しました')).toBeVisible()
})
