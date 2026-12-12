import { readFileSync } from 'node:fs'
import { expect, test } from '@playwright/test'
import { adminLogin, ADMINS } from '../helpers'

// 4-1 CSV出力：今の絞り込みの条件のまま出力される／個人情報の列は個人情報の権限もあるときだけ／操作履歴に残る／
// 権限のない運営者にはボタンが出ない

test('an operator with the CSV permission downloads the filtered list; it is in the audit log', async ({ page }) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/users?q=E2E%E8%B2%A9%E5%A3%B2%E8%80%85') // E2E販売者
  await expect(page.locator('tr.admin-row').first()).toContainText('E2E販売者')
  await expect(page.getByText('メールアドレスなどの個人情報の列を含みます。')).toBeVisible()

  const downloading = page.waitForEvent('download')
  await page.getByRole('button', { name: 'CSVで出力' }).click()
  const download = await downloading
  expect(download.suggestedFilename()).toMatch(/^users-\d{8}-\d{6}\.csv$/)
  const text = readFileSync((await download.path())!, 'utf8')
  expect(text.charCodeAt(0)).toBe(0xfeff) // UTF-8 with a BOM (Excel)
  const lines = text.slice(1).trim().split('\r\n')
  expect(lines[0]).toContain('メールアドレス')
  expect(lines.length).toBeGreaterThan(1)
  for (const line of lines.slice(1)) expect(line).toContain('E2E販売者') // only the filtered users
  expect(text).toContain('seller@e2e.test')

  await page.goto('/admin/audit-logs?action_type=export_csv')
  const row = page.locator('tr.admin-row').first()
  await expect(row).toContainText('CSV出力')
  await expect(row).toContainText('E2E運営（全権限）')
})

test('an operator without the CSV permission sees no button', async ({ page }) => {
  await adminLogin(page, ADMINS.limited)
  await page.goto('/admin/orders')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await expect(page.getByRole('button', { name: 'CSVで出力' })).toHaveCount(0)
})
