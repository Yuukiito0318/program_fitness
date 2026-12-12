import { execFileSync } from 'node:child_process'
import { resolve } from 'node:path'
import { expect, type Page, type TestInfo } from '@playwright/test'

/**
 * The invitation link token of an invited operator, read from the dedicated E2E database (e2e/invitation-token.ps1).
 * Test-environment emails are never sent, so the checks take the link this way instead of from an email.
 */
/** A user's email-change confirmation token, read from the dedicated E2E database (e2e/email-change-token.ps1). */
export function emailChangeToken(email: string): string {
  const script = resolve(process.cwd(), 'e2e', 'email-change-token.ps1')
  const out = execFileSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, '-Email', email], {
    encoding: 'utf8',
    timeout: 120_000,
  })
  const token = out.match(/^TOKEN=(\S+)$/m)?.[1]
  if (!token) throw new Error(`no email-change token for ${email}`)
  return token
}

/** Moves an order's purchase date 14 days back in the dedicated E2E database (e2e/backdate-order.ps1). */
export function backdateOrder(orderNumber: string) {
  const script = resolve(process.cwd(), 'e2e', 'backdate-order.ps1')
  const out = execFileSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, '-Order', orderNumber], {
    encoding: 'utf8',
    timeout: 120_000,
  })
  if (!out.includes(`BACKDATED=${orderNumber}`)) throw new Error(`could not backdate ${orderNumber}`)
}

export function invitationToken(email: string, purpose: 'invitation' | 'password_reset' = 'invitation'): string {
  const script = resolve(process.cwd(), 'e2e', 'invitation-token.ps1') // npm run e2e runs in frontend/
  const out = execFileSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, '-Email', email, '-Purpose', purpose], {
    encoding: 'utf8',
    timeout: 120_000,
  })
  const token = out.match(/^TOKEN=(\S+)$/m)?.[1]
  if (!token) throw new Error(`no invitation token for ${email}`)
  return token
}

// Accounts created by `rails e2e:seed` in the dedicated E2E database (dummy passwords for E2E only).
export const USER_PASSWORD = 'e2e-password-1234'
export const ADMIN_PASSWORD = 'e2e-admin-password'

export const USERS = {
  seller: 'seller@e2e.test',
  buyer: 'buyer@e2e.test',
  young: 'young@e2e.test',
  reporter: 'reporter@e2e.test',
  author: 'author@e2e.test',
  // 退会 (withdrawal flows)
  leaver: 'leaver@e2e.test',
  quitter: 'quitter@e2e.test',
  target: 'target@e2e.test',
  // 段階3 (sales / payments)
  payoutSeller: 'payout-seller@e2e.test',
  // 4-3 (user change history)
  history: 'history@e2e.test',
  // ダイエット・健康系: 25歳・トレーニング歴1年（ダイエット・健康は買える、筋トレは買えない）
  beginner: 'beginner@e2e.test',
} as const

export const ADMINS = {
  full: 'admin@e2e.test',
  limited: 'staff@e2e.test',
} as const

export const PROGRAMS = {
  legs: 'E2E 脚の日',
  arms: 'E2E 腕の日',
  chest: 'E2E 胸の日',
  shoulders: 'E2E 肩の日',
  back: 'E2E 背中の日',
  quitter: 'E2E 退会販売者の日',
  /** 3 reviews: shown in the recommended programs on the home page */
  recommended: 'E2E おすすめの日',
  /** ダイエット・健康系（seed） */
  walk: 'E2E 歩く日',
  stretch: 'E2E ストレッチの日',
} as const

/**
 * The shared confirmation dialog (src/components/ConfirmDialog.tsx) that opens before operations such as 退会・削除:
 * checks that it is open, presses its action button (by its label) and waits until it has closed.
 * There are no native confirm() dialogs any more; Playwright dismisses any that would still appear, so the
 * operation would then not happen and the test would fail.
 */
export async function confirmDialog(page: Page, label: string) {
  const dialog = page.getByRole('dialog')
  await expect(dialog).toBeVisible()
  await dialog.getByRole('button', { name: label, exact: true }).click()
  await expect(dialog).toHaveCount(0)
}

/**
 * Opens a login page and waits until its requests settle. In development (React StrictMode) the 'who is logged in?'
 * check runs twice; filling the form before the second answer arrives lets that late 'not logged in' answer
 * overwrite the new login (dev-only timing; the production build checks once, before the form is shown).
 */
export async function openLoginPage(page: Page, path: '/login' | '/admin/login' = '/login') {
  await page.goto(path)
  await page.waitForLoadState('networkidle')
}

export async function login(page: Page, email: string) {
  await openLoginPage(page)
  await page.getByLabel('メールアドレス').fill(email)
  await page.getByLabel('パスワード').fill(USER_PASSWORD)
  await page.getByRole('button', { name: 'ログイン', exact: true }).click()
  await expect(page).toHaveURL(/\/profile$/)
}

export async function logout(page: Page) {
  await page.context().clearCookies()
}

export async function adminLogin(page: Page, email: string) {
  await openLoginPage(page, '/admin/login')
  await page.getByLabel('メールアドレス').fill(email)
  await page.getByLabel('パスワード').fill(ADMIN_PASSWORD)
  await page.getByRole('button', { name: 'ログイン', exact: true }).click()
  await expect(page.getByRole('heading', { name: 'ダッシュボード' })).toBeVisible()
}

/** Opens a public program detail page from the search results. */
export async function openPublicProgram(page: Page, title: string) {
  await page.goto('/programs')
  await page.getByRole('link', { name: title }).first().click()
  await expect(page.getByRole('heading', { name: title })).toBeVisible()
}

/** Opens a purchase (demo order) from the purchase history. */
export async function openPurchase(page: Page, title: string) {
  await page.goto('/purchases')
  await page.getByRole('link', { name: title, exact: true }).click()
  await expect(page.getByRole('heading', { name: title })).toBeVisible()
}

/**
 * Full-page screenshot saved as e2e-results/screenshots/<project>/<name>.png
 * (project = screens-desktop 1280px / screens-mobile 375px / flows 1280px).
 */
export async function shot(page: Page, testInfo: TestInfo, name: string) {
  await page.waitForLoadState('networkidle')
  // SPA screens show 「読み込み中…」 until their API calls finish: wait for it to disappear.
  await expect(page.getByText(/読み込み中…/)).toHaveCount(0)
  await page.screenshot({ path: `e2e-results/screenshots/${testInfo.project.name}/${name}.png`, fullPage: true })
}

/** Both layout checks below; called for every screenshot of the screens projects. */
export async function expectNoOverflow(page: Page, testInfo: TestInfo, name: string) {
  await expectNoHorizontalOverflow(page, testInfo, name)
  await expectNoElementOverflow(page, testInfo, name)
}

/**
 * Element-level overflow (soft failure), for problems where the page itself is not wider than the screen:
 *  (a) a visible element whose right edge is past the right edge of the screen
 *  (b) a control (input / select / textarea / button / link / .button) whose right edge is past the right edge of
 *      its frame: the nearest enclosing card or form (.card, form)
 * Not counted:
 *  - elements inside a box that scrolls or clips sideways on purpose (overflow-x: auto / scroll / hidden / clip),
 *    e.g. a table that scrolls inside its box, or the watermark inside the purchased-program card
 *  - elements that are not visible: display: none / visibility: hidden / opacity 0, 1px or smaller
 *    (screen-reader-only text, hidden radios), or cut away with clip / clip-path
 */
export async function expectNoElementOverflow(page: Page, testInfo: TestInfo, name: string) {
  const viewportWidth = page.viewportSize()?.width ?? 0
  const problems = await page.evaluate((vw) => {
    const describe = (el: Element) => {
      const cls = typeof el.className === 'string' && el.className.trim() ? `.${el.className.trim().split(/\s+/).join('.')}` : ''
      const text = (el.textContent ?? (el as HTMLInputElement).value ?? '').replace(/\s+/g, ' ').trim().slice(0, 20)
      const label = el.getAttribute('aria-label') ?? el.getAttribute('name') ?? ''
      return `<${el.tagName.toLowerCase()}${cls}>${text ? `「${text}」` : label ? `（${label}）` : ''}`
    }
    const hiddenOrClipped = (el: Element) => {
      // display: none (also the content of a closed <details>), visibility: hidden, opacity 0 on the element or an ancestor
      if (!el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) return true
      for (let node: Element | null = el; node && node !== document.body; node = node.parentElement) {
        const cs = getComputedStyle(node)
        if (cs.clip !== 'auto' && cs.clip !== '' && cs.position === 'absolute') return true
        if (cs.clipPath !== 'none') return true
        // an ancestor (not the element itself) that scrolls or clips sideways
        if (node !== el && ['auto', 'scroll', 'hidden', 'clip'].includes(cs.overflowX)) return true
      }
      return false
    }
    const controls = 'input, select, textarea, button, a, .button'
    const found: string[] = []
    for (const el of Array.from(document.body.querySelectorAll('*'))) {
      const r = el.getBoundingClientRect()
      if (r.width <= 1 || r.height <= 1) continue
      const screenOver = r.right - vw
      const frame = el.matches(controls) ? el.parentElement?.closest('.card, form') : null
      const frameOver = frame ? r.right - frame.getBoundingClientRect().right : 0
      if (screenOver <= 1 && frameOver <= 1) continue
      if (hiddenOrClipped(el)) continue
      if (screenOver > 1) found.push(`${describe(el)} の右端 ${Math.round(r.right)}px が画面の右端（${vw}px）を ${Math.round(screenOver)}px 超えています`)
      else found.push(`${describe(el)} の右端 ${Math.round(r.right)}px が枠 ${describe(frame!).replace(/「.*$/, '')} の右端を ${Math.round(frameOver)}px 超えています`)
    }
    return found
  }, viewportWidth)
  // The message lists the first 8 elements (the full list is in the assertion diff)
  expect
    .soft(problems, `要素のはみ出し：${name}（${testInfo.project.name}・幅${viewportWidth}px）\n${problems.slice(0, 8).join('\n')}`)
    .toEqual([])
}

/**
 * Fails the test (soft: the remaining screenshots are still taken) when the whole page is wider than the screen.
 * Only the page width counts, so parts that scroll sideways on purpose inside their own box are fine.
 * Compared with the viewport setting, not window.innerWidth: on mobile emulation innerWidth grows with the layout.
 */
export async function expectNoHorizontalOverflow(page: Page, testInfo: TestInfo, name: string) {
  const viewportWidth = page.viewportSize()?.width ?? 0
  const pageWidth = await page.evaluate(() => document.documentElement.scrollWidth)
  expect
    .soft(
      pageWidth,
      `横へのはみ出し：${name}（${testInfo.project.name}・幅${viewportWidth}px）でページ全体の幅が ${pageWidth}px になり、${pageWidth - viewportWidth}px はみ出しています`,
    )
    .toBeLessThanOrEqual(viewportWidth + 1)
}
