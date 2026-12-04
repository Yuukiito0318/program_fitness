import { expect, test } from '@playwright/test'
import { login, openPublicProgram, PROGRAMS, USERS } from '../helpers'

// 3. 購入デモの拒否：条件を満たさない購入者は「注文は作成されていません」と理由が出る。1,000円未満はコンビニ決済を選べない
test('a buyer who does not meet the purchase requirements gets no order, with the reason', async ({ page }) => {
  await login(page, USERS.young)
  await openPublicProgram(page, PROGRAMS.legs)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await expect(page.getByText('手続きを完了してもデモ注文は作成されません').first()).toBeVisible()
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await page.getByText('クレジットカード', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await page.getByRole('button', { name: '成功する番号を入力（Visa）' }).click()
  await page.getByRole('button', { name: '3,000円を支払う（デモ）' }).click()

  await expect(page.getByText('注文は作成されていません（デモ）。').first()).toBeVisible()
  await expect(page.getByText('購入条件（18歳以上・トレーニング歴3年以上）を満たしていないため').first()).toBeVisible()
  await expect(page.getByRole('link', { name: '購入履歴から返金を申請する' })).toHaveCount(0)
})

test('konbini cannot be selected for a program under 1,000 JPY', async ({ page }) => {
  await login(page, USERS.buyer)
  await openPublicProgram(page, PROGRAMS.arms)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await expect(page.getByText('選択できません')).toBeVisible()
  await expect(page.getByRole('radio').nth(1)).toBeDisabled()
  await expect(page.getByText('このデモでは、コンビニ決済は1,000円以上のプログラムで利用できます。')).toBeVisible()
})
