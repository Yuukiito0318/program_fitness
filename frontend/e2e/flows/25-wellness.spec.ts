import { expect, test } from '@playwright/test'
import { login, logout, openPublicProgram, openPurchase, PROGRAMS, USERS } from '../helpers'

// ダイエット・健康系（D1〜D9）：販売者がダイエットのプログラムを作成（ジャンルで区分が変わる・時間・距離・食事のメモ）
// → 最終確認で「効果を断定する表現を使っていません」に同意して販売開始 → 検索のジャンルで絞り込み
// → トレーニング歴の短い購入者（25歳・歴1年）で購入デモ（注意書き・購入条件の案内）→ 閲覧（注意書き・食事のメモ）
// → トレーニングメモに時間・距離・食事のメモを記録。筋トレのプログラムは、同じ購入者では購入条件を満たさない。
const TITLE = 'E2E ダイエット新作'
const NOTICE = '医療行為ではありません。持病や体調に不安がある人は、医師に相談してから始めてください。'

test('a diet program: create, agree and sell, filter by genre, buy with a short history, record time / distance / meals', async ({ page }) => {
  await login(page, USERS.seller)
  await page.goto('/my/programs/new')
  await page.getByLabel('タイトル（必須）').fill(TITLE)
  // The category choices follow the genre
  await expect(page.getByLabel('区分').locator('option', { hasText: 'パワー' })).toHaveCount(1)
  await page.getByLabel('ジャンル').selectOption('diet')
  await expect(page.getByLabel('区分').locator('option', { hasText: 'パワー' })).toHaveCount(0)
  await page.getByLabel('区分').selectOption('cardio')
  await page.getByLabel('期間').fill('4')
  await page.getByLabel('販売価格（円）').fill('1200')
  await page.getByLabel('プログラムの内容').fill('毎日少しずつ歩く習慣をつけるプログラムです。')
  await page.getByLabel('対象者').fill('運動を始めたい人')
  await page.getByLabel('必要な器具').fill('歩きやすい靴')
  await page.getByLabel('種目名').first().fill('ウォーキング')
  await page.getByLabel('時間（分）').first().fill('30')
  await page.getByLabel('距離（km）').first().fill('2.5')
  await page.getByLabel('この日の食事のメモ（任意）').first().fill('夜は野菜を中心に')
  await page.getByRole('button', { name: '下書き保存してプレビュー' }).click()

  await expect(page.getByText('下書きを保存しました。')).toBeVisible()
  await expect(page.getByText(NOTICE)).toBeVisible()
  await expect(page.getByText('30分 ・ 2.5km')).toBeVisible()
  await expect(page.getByText('夜は野菜を中心に')).toBeVisible()
  // 分割法 is not required for diet / health (assumption): nothing is missing
  await page.getByRole('link', { name: '販売開始の最終確認へ' }).click()

  const start = page.getByRole('button', { name: '販売を開始する' })
  await page.getByText('上記の内容と、購入者に表示される内容を確認しました').click()
  await expect(start).toBeDisabled()
  await page.getByText('効果を断定する表現（「必ず痩せる」「病気が治る」など）を使っていません').click()
  await expect(start).toBeEnabled()
  await start.click()
  await expect(page.getByText('販売を開始しました（デモ）。')).toBeVisible()

  // Search by genre
  await page.goto('/programs')
  await page.getByLabel('ジャンル').selectOption('diet')
  await page.getByRole('button', { name: '検索する' }).click()
  await expect(page).toHaveURL(/genre=diet/)
  const card = page.locator('.program-card', { hasText: TITLE })
  await expect(card).toBeVisible()
  await expect(card.locator('.genre-tag')).toHaveText('ダイエット')
  await expect(page.getByRole('link', { name: PROGRAMS.legs })).toHaveCount(0)
  await expect(page.getByRole('link', { name: PROGRAMS.stretch })).toHaveCount(0)

  // A buyer with a 1-year history: 筋トレ cannot be bought, the diet program can
  await logout(page)
  await login(page, USERS.beginner)
  await openPublicProgram(page, PROGRAMS.chest)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await expect(page.getByText('購入条件（18歳以上・トレーニング歴3年以上）を満たしていないため')).toBeVisible()

  await openPublicProgram(page, TITLE)
  await expect(page.getByText(NOTICE)).toBeVisible()
  await expect(page.getByText('購入できるのは18歳以上の方です')).toBeVisible()
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await expect(page.getByText(NOTICE)).toBeVisible()
  await expect(page.getByText('✓ 購入条件（18歳以上）を満たしています。')).toBeVisible()
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await page.getByText('クレジットカード', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await page.getByRole('button', { name: '成功する番号を入力（Visa）' }).click()
  await page.getByRole('button', { name: '1,200円を支払う（デモ）' }).click()
  await expect(page.getByText('デモ注文として購入履歴に保存されました（実際の決済はありません）。').first()).toBeVisible()

  // The purchased view shows the notice and the meal note
  await openPurchase(page, TITLE)
  await expect(page.getByText(NOTICE)).toBeVisible()
  await expect(page.locator('.meal-note')).toContainText('夜は野菜を中心に')

  // Training log with time, distance and a meal note (walking: no set row)
  await page.goto('/training/new')
  await page.getByLabel('プログラム').selectOption({ label: TITLE })
  await page.getByRole('button', { name: /ウォーキング/ }).click()
  await expect(page.getByRole('textbox', { name: '1セット目の重量（kg）', exact: true })).toHaveCount(0)
  await page.getByRole('textbox', { name: 'ウォーキングの時間（分）' }).fill('35')
  await page.getByRole('textbox', { name: 'ウォーキングの距離（km）' }).fill('3.2')
  await page.getByLabel('食事のメモ（任意）').fill('昼：そば')
  await page.getByRole('button', { name: '記録する' }).click()
  await expect(page.getByText('記録しました。')).toBeVisible()
  const log = page.locator('.training-log').first()
  await expect(log).toContainText('35分 ・ 3.2km')
  await expect(log.locator('.meal-note')).toContainText('昼：そば')
})
