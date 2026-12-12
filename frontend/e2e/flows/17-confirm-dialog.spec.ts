import { expect, test } from '@playwright/test'
import { login, USERS } from '../helpers'

// C2：確認ダイアログ（window.confirm の置き換え）。キャンセル・Esc では何も起きず、実行のボタンで操作が行われる。
// 開くとフォーカスがダイアログに移り、Tab で外へ出ず、背景は押せない。閉じるとフォーカスが元のボタンに戻る。

// 1x1 PNG
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64')

test('the confirmation dialog: cancel and Esc do nothing, the action button carries out the operation', async ({ page }) => {
  await login(page, USERS.reporter)
  await page.locator('.avatar-upload input').setInputFiles({ name: 'me.png', mimeType: 'image/png', buffer: PNG })
  await expect(page.getByText('プロフィール画像を登録しました。')).toBeVisible()
  const avatar = page.locator('img.avatar')
  await expect(avatar).toHaveCount(1)

  const removeButton = page.getByRole('button', { name: '画像を削除' })
  const dialog = page.getByRole('dialog', { name: 'プロフィール画像を削除しますか？' })
  const cancel = dialog.getByRole('button', { name: 'キャンセル' })
  const action = dialog.getByRole('button', { name: '削除する', exact: true })

  // Open: a deleting action, so focus starts on キャンセル; Tab / Shift+Tab stay on the dialog's two buttons
  await removeButton.click()
  await expect(dialog).toBeVisible()
  await expect(action).toHaveClass(/danger-solid/)
  await expect(cancel).toBeFocused()
  await page.keyboard.press('Tab')
  await expect(action).toBeFocused()
  await page.keyboard.press('Tab')
  await expect(cancel).toBeFocused()
  await page.keyboard.press('Shift+Tab')
  await expect(action).toBeFocused()
  // The page behind cannot be pressed: the point at the screen corner belongs to the dialog (its backdrop)
  expect(await page.evaluate(() => document.elementFromPoint(5, 5)?.tagName)).toBe('DIALOG')

  // キャンセル: nothing happens; focus returns to the button that opened the dialog
  await cancel.click()
  await expect(dialog).toHaveCount(0)
  await expect(avatar).toHaveCount(1)
  await expect(removeButton).toBeFocused()

  // Esc: closes as キャンセル
  await removeButton.click()
  await expect(dialog).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(dialog).toHaveCount(0)
  await expect(avatar).toHaveCount(1)
  await expect(removeButton).toBeFocused()

  // 削除する: the operation is carried out
  await removeButton.click()
  await action.click()
  await expect(dialog).toHaveCount(0)
  await expect(page.getByText('プロフィール画像を削除しました。')).toBeVisible()
  await expect(avatar).toHaveCount(0)
})
