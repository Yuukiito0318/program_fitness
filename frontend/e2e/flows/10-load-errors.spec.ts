import { expect, test, type Page } from '@playwright/test'
import { login, PROGRAMS, USERS } from '../helpers'

// 販売者のプレビュー・販売開始の最終確認：画面が呼ぶ2つ目の API（販売の状態 /api/my/programs/:id/sale）が失敗しても、
// 「読み込み中…」のまま止まらず、エラーと戻るリンクが表示される。API の応答は Playwright で差し替える（サーバーは変えない）。

async function failSaleApi(page: Page) {
  await page.route('**/api/my/programs/*/sale', (route) =>
    route.request().method() === 'GET'
      ? route.fulfill({ status: 500, contentType: 'application/json', body: JSON.stringify({ error: 'E2E：販売の状態を読み込めませんでした。' }) })
      : route.fallback(),
  )
}

async function openOwnProgramUrl(page: Page) {
  await page.goto('/my/programs')
  await page.getByRole('link', { name: new RegExp(PROGRAMS.legs) }).click()
  await expect(page.locator('.sale-panel')).toBeVisible()
  return new URL(page.url()).pathname
}

test('preview and final check show an error when the sale-state API fails', async ({ page }) => {
  await login(page, USERS.seller)
  const previewPath = await openOwnProgramUrl(page)
  await failSaleApi(page)

  for (const path of [previewPath, `${previewPath}/sale`]) {
    await page.goto(path)
    await expect(page.getByText('E2E：販売の状態を読み込めませんでした。')).toBeVisible()
    await expect(page.getByRole('link', { name: 'マイプログラムへ戻る' })).toBeVisible()
    await expect(page.getByText('読み込み中…')).toHaveCount(0)
  }
})
