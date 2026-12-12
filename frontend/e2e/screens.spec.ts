import { expect, test, type Page, type TestInfo } from '@playwright/test'
import {
  adminLogin,
  ADMINS,
  expectNoOverflow,
  invitationToken,
  login,
  openPublicProgram,
  openPurchase,
  PROGRAMS,
  shot,
  USERS,
} from './helpers'

// Screenshots of the main screens at 1280px (screens-desktop) and 375px (screens-mobile).
// Runs after the flows, so the data they create (orders, refund request, review, report) is there.
// A screen that is wider than the viewport, or an element that sticks out of the screen or of its card / form,
// fails the test (see expectNoOverflow in helpers.ts).

async function capture(page: Page, testInfo: TestInfo, name: string) {
  await shot(page, testInfo, name)
  await expectNoOverflow(page, testInfo, name)
}

const isMobile = (testInfo: TestInfo) => testInfo.project.name === 'screens-mobile'

test('user: home, search, public detail, report form', async ({ page }, testInfo) => {
  await page.goto('/')
  await capture(page, testInfo, 'user-01-home-guest')
  await login(page, USERS.reporter)
  await page.goto('/')
  await capture(page, testInfo, 'user-02-home')
  await page.goto('/programs')
  await capture(page, testInfo, 'user-03-search')
  await openPublicProgram(page, PROGRAMS.legs)
  await capture(page, testInfo, 'user-04-public-detail-with-review')
  await page.getByRole('button', { name: /このプログラムを通報する/ }).click()
  await page.getByLabel('理由の種類（必須）').first().selectOption('copyright')
  await capture(page, testInfo, 'user-05-report-form')
})

test('user: purchase demo steps (konbini, no order is created)', async ({ page }, testInfo) => {
  await login(page, USERS.buyer)
  await openPublicProgram(page, PROGRAMS.chest)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await capture(page, testInfo, 'user-10-checkout-1-confirm')
  await page.getByText('上記の返金条件と利用規約（要約）を確認しました').click()
  await page.getByRole('button', { name: '支払い方法を選ぶ' }).click()
  await capture(page, testInfo, 'user-11-checkout-2-method')
  await page.getByText('クレジットカード', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await page.getByRole('button', { name: '成功する番号を入力（Visa）' }).click()
  await capture(page, testInfo, 'user-12-checkout-3-card')
  await page.getByRole('button', { name: '← 支払い方法を変更する' }).click()
  await page.getByText('コンビニ決済', { exact: true }).click()
  await page.getByRole('button', { name: '次へ' }).click()
  await capture(page, testInfo, 'user-13-checkout-3-konbini')
  await page.locator('label.demo-store', { hasText: 'ローソン' }).click()
  await page.getByRole('button', { name: /支払い番号を発行する/ }).click()
  await capture(page, testInfo, 'user-14-checkout-4-awaiting-payment')
  await page.getByRole('tab', { name: /販売者の画面/ }).click()
  await capture(page, testInfo, 'user-15-checkout-seller-view')
})

test('user: purchases, purchased view, training log, refund, review', async ({ page }, testInfo) => {
  await login(page, USERS.buyer)
  await page.goto('/purchases')
  await capture(page, testInfo, 'user-20-purchase-history')
  await openPurchase(page, PROGRAMS.legs)
  await capture(page, testInfo, 'user-21-purchased-view')
  await page.goto('/training/new')
  await page.getByLabel('プログラム').selectOption({ label: PROGRAMS.legs })
  await page.getByRole('button', { name: /スクワット/ }).click()
  await page.getByRole('button', { name: /セットを追加/ }).click()
  await capture(page, testInfo, 'user-22-training-input')
  await page.goto('/training')
  await capture(page, testInfo, 'user-23-training-list')
  await page.getByText('絞り込み', { exact: true }).click()
  await expect(page.locator('#filter-program')).toBeVisible()
  await capture(page, testInfo, 'user-23b-training-filters-open')
  await page.goto('/purchases')
  await page.locator('.purchase-card', { hasText: PROGRAMS.legs }).getByRole('link', { name: /返金/ }).click()
  await expect(page.getByRole('heading', { name: '返金申請' })).toBeVisible()
  await capture(page, testInfo, 'user-24-refund-request')
  await openPurchase(page, PROGRAMS.chest)
  await page.locator('#review').getByRole('button', { name: '編集する' }).click()
  await capture(page, testInfo, 'user-25-review-input')
  await page.goto('/profile')
  await capture(page, testInfo, 'user-26-mypage')
  await page.goto('/reports')
  await capture(page, testInfo, 'user-27-my-reports')
})

test('seller: my programs, preview, final check, sales refunds', async ({ page }, testInfo) => {
  await login(page, USERS.seller)
  await page.goto('/my/programs/new')
  // Only the title (the empty default exercise row is ignored when saving)
  await page.getByLabel('タイトル（必須）').fill(`E2E 下書き（${testInfo.project.name}）`)
  await page.getByRole('button', { name: '下書き保存してプレビュー' }).click()
  await expect(page.getByText('下書きを保存しました。')).toBeVisible()
  await capture(page, testInfo, 'seller-01-preview-draft')
  await page.getByRole('link', { name: '販売開始の最終確認へ' }).click()
  await expect(page.getByRole('heading', { name: '販売開始の最終確認' })).toBeVisible()
  await capture(page, testInfo, 'seller-02-final-check')
  await page.goto('/my/programs')
  await capture(page, testInfo, 'seller-03-my-programs')
  await page.getByRole('link', { name: new RegExp(PROGRAMS.legs) }).click()
  await expect(page.locator('.sale-panel')).toBeVisible()
  await capture(page, testInfo, 'seller-04-preview-on-sale-with-buyers')
  await page.goto('/sales/refunds')
  await capture(page, testInfo, 'seller-05-sales-refunds')
})

test('admin: dashboard, users, orders, refunds, reviews, products, reports', async ({ page }, testInfo) => {
  await adminLogin(page, ADMINS.full)
  await capture(page, testInfo, 'admin-01-dashboard')
  await page.goto('/admin/users?q=E2E購入者')
  await page.getByRole('link', { name: 'E2E購入者' }).click()
  await expect(page.getByText('通報状況')).toBeVisible()
  await capture(page, testInfo, 'admin-02-user-detail')
  await page.goto('/admin/orders')
  await capture(page, testInfo, 'admin-03-orders')
  await page.goto('/admin/refunds')
  await page.getByRole('link', { name: PROGRAMS.shoulders }).click()
  await expect(page.getByRole('heading', { name: '購入者の返金理由' })).toBeVisible()
  await capture(page, testInfo, 'admin-04-refund-detail')
  await page.goto('/admin/reviews')
  await capture(page, testInfo, 'admin-05-reviews')
  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()
  await expect(page.getByRole('heading', { name: '状態の履歴' })).toBeVisible()
  await capture(page, testInfo, 'admin-06-product-detail')
  await page.goto('/admin/reports')
  await page.getByRole('link', { name: /レビュー：/ }).first().click()
  await expect(page.getByRole('heading', { name: '通報時点の対象の内容' })).toBeVisible()
  await capture(page, testInfo, 'admin-07-report-detail')
})

// 退会：本人の退会の画面（送信はしない）、販売者が退会した購入品の画面、運営の退会処理の画面と退会済みの表示
test('withdrawal: user screen, purchase of a withdrawn seller, operator withdrawal', async ({ page }, testInfo) => {
  await login(page, USERS.reporter)
  await page.goto('/withdrawal')
  await expect(page.getByRole('heading', { name: '退会の手続き' })).toBeVisible()
  await capture(page, testInfo, 'user-30-withdrawal')

  await page.context().clearCookies() // log out (the login page sends logged-in users to the profile)
  await login(page, USERS.buyer)
  await openPurchase(page, PROGRAMS.quitter)
  await expect(page.getByText('販売者：退会したユーザー')).toBeVisible()
  await capture(page, testInfo, 'user-31-purchase-withdrawn-seller')

  // F6: a review by a withdrawn author — no "投稿者を通報する" (the review itself can still be reported)
  await openPublicProgram(page, PROGRAMS.arms)
  const goneReview = page.locator('.review-item', { hasText: 'E2E 退会した人のレビュー' })
  await expect(goneReview).toContainText('退会したユーザー')
  await expect(goneReview.getByRole('button', { name: /このレビューを通報する/ })).toBeVisible()
  await expect(goneReview.getByRole('button', { name: /投稿者を通報する/ })).toHaveCount(0)
  await capture(page, testInfo, 'user-32-review-withdrawn-author')

  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/users?q=E2E通報者')
  await page.getByRole('link', { name: 'E2E通報者' }).click()
  await expect(page.getByRole('heading', { name: '退会処理' })).toBeVisible()
  // F7: the four buttons under 販売者条件・プログラム keep each label on one line (no narrow vertical buttons)
  for (const button of await page.locator('.button-row-wrap .button').all()) {
    const box = (await button.boundingBox())!
    expect(box.height, `${await button.textContent()} is on one line`).toBeLessThanOrEqual(48)
  }
  await capture(page, testInfo, 'admin-08-user-withdraw-form')
  await page.goto('/admin/users?q=E2E退会処理の対象')
  await page.getByRole('link', { name: 'E2E退会処理の対象' }).click()
  await expect(page.locator('.withdrawal-record')).toBeVisible()
  await capture(page, testInfo, 'admin-09-user-withdrawn')
  await page.goto('/admin/users?status=withdrawn')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await capture(page, testInfo, 'admin-10-users-withdrawn')
})

// 通知：通知一覧・お知らせの本文（販売者）、運営のお知らせの一覧・作成・編集
test('notifications: list, announcement, operator announcement screens', async ({ page }, testInfo) => {
  await login(page, USERS.seller)
  await page.goto('/notifications')
  await expect(page.locator('.notification-item').first()).toBeVisible()
  await capture(page, testInfo, 'user-40-notifications')
  await page.locator('.notification-item', { hasText: 'E2E メンテナンスのお知らせ' }).locator('.notification-open').click()
  await expect(page.getByRole('heading', { name: 'E2E メンテナンスのお知らせ' })).toBeVisible()
  await capture(page, testInfo, 'user-41-announcement')

  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/announcements')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await capture(page, testInfo, 'admin-11-announcements')
  await page.getByRole('link', { name: 'E2E メンテナンスのお知らせ' }).click()
  await expect(page.getByRole('heading', { name: 'お知らせの編集（配信済み）' })).toBeVisible()
  await capture(page, testInfo, 'admin-12-announcement-edit')
  await page.goto('/admin/announcements/new')
  await expect(page.getByRole('heading', { name: 'お知らせの作成' })).toBeVisible()
  await capture(page, testInfo, 'admin-13-announcement-new')
})

// 運営者・権限の管理と運営操作履歴、招待のリンクから開くパスワード設定
test('operators: list, detail, invite, audit log, password setup', async ({ page }, testInfo) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/operators')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await capture(page, testInfo, 'admin-14-operators')
  await page.getByRole('link', { name: 'E2E新しい運営者' }).click()
  await expect(page.getByRole('heading', { name: '招待・無効化・有効化の履歴' })).toBeVisible()
  await capture(page, testInfo, 'admin-15-operator-detail')
  await page.goto('/admin/operators/new')
  await expect(page.getByRole('heading', { name: '運営者を招待' })).toBeVisible()
  await capture(page, testInfo, 'admin-16-operator-invite')
  await page.goto('/admin/audit-logs')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await capture(page, testInfo, 'admin-17-audit-logs')
  await page.goto('/admin/audit-logs?action_type=invite_admin') // the log grows with every run; filter to find the row
  await page.locator('tr.admin-row', { hasText: '運営者の招待' }).first().getByRole('link').click()
  await expect(page.getByRole('heading', { name: '操作履歴の詳細' })).toBeVisible()
  await capture(page, testInfo, 'admin-18-audit-log-detail')

  await page.context().clearCookies()
  await page.goto(`/admin/set-password?token=${encodeURIComponent(invitationToken('invited@e2e.test'))}`)
  await expect(page.getByRole('button', { name: 'パスワードを設定する' })).toBeVisible()
  await capture(page, testInfo, 'admin-19-password-setup')
})

// パスワードの変更・再設定、取り消し済みのお知らせ
test('admin passwords and a retracted announcement', async ({ page }, testInfo) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/password')
  await expect(page.getByRole('heading', { name: 'パスワードの変更' })).toBeVisible()
  await capture(page, testInfo, 'admin-20-password-change')
  await page.goto('/admin/announcements?status=retracted')
  await page.getByRole('link', { name: 'E2E 取り消すお知らせ' }).click()
  await expect(page.getByRole('heading', { name: 'お知らせ（配信取り消し済み）' })).toBeVisible()
  await capture(page, testInfo, 'admin-22-announcement-retracted')

  await page.context().clearCookies()
  await page.goto(`/admin/reset-password?token=${encodeURIComponent(invitationToken('reset-screen@e2e.test', 'password_reset'))}`)
  await expect(page.getByRole('button', { name: '新しいパスワードを設定する' })).toBeVisible()
  await capture(page, testInfo, 'admin-21-password-reset')
})

// 段階1：メールアドレスの変更、利用規約などのページ
test('stage 1: email change form and legal pages', async ({ page }, testInfo) => {
  for (const [path, name] of [
    ['/terms', 'user-50-terms'],
    ['/privacy', 'user-51-privacy'],
    ['/tokushoho', 'user-52-tokushoho'],
    ['/data-after-withdrawal', 'user-53-data-after-withdrawal'],
  ]) {
    await page.goto(path)
    await expect(page.locator('.legal-page h1')).toBeVisible()
    await capture(page, testInfo, name)
  }
  await login(page, USERS.buyer)
  await page.goto('/profile/email')
  await expect(page.getByRole('heading', { name: 'メールアドレスの変更' })).toBeVisible()
  await capture(page, testInfo, 'user-54-email-change')
})

// 段階2：販売者ページ、ホームのおすすめ、検索の条件
test('stage 2: seller page, recommended programs, search filters', async ({ page }, testInfo) => {
  await page.goto('/')
  await expect(page.locator('#recommended').getByText(PROGRAMS.recommended)).toBeVisible()
  await capture(page, testInfo, 'user-70-home-recommended')
  await page.goto('/programs?category=hypertrophy&split_method=上下')
  await expect(page.getByLabel('分割法')).toHaveValue('上下')
  await capture(page, testInfo, 'user-71-search-filters')
  await openPublicProgram(page, PROGRAMS.recommended)
  await capture(page, testInfo, 'user-72-public-detail-seller-link')
  await page.getByRole('link', { name: '販売者ページを見る' }).click()
  await expect(page.locator('.seller-name')).toHaveText('E2E販売者')
  await expect(page.locator('.review-item').first()).toBeVisible()
  await capture(page, testInfo, 'user-73-seller-page')
})

test('stage 3: sales and payments', async ({ page }, testInfo) => {
  await login(page, USERS.seller)
  await page.goto('/sales')
  await expect(page.locator('#sales-orders li').first()).toBeVisible()
  await expect(page.getByText('デモのため、実際の支払いは行われません')).toBeVisible()
  await capture(page, testInfo, 'user-80-sales')
  await adminLogin(page, ADMINS.full)
  for (const [path, name] of [['/admin/sales', 'admin-80-sales'], ['/admin/sales/payouts', 'admin-81-payouts']] as const) {
    await page.goto(path)
    await expect(page.locator('tr.admin-row').first()).toBeVisible()
    await expect(page.getByText('デモのため、実際の支払いは行われません')).toBeVisible()
    await capture(page, testInfo, name)
  }
  // Every button is at least 44px high
  for (const b of await page.locator('main').getByRole('button').all()) {
    expect((await b.boundingBox())!.height).toBeGreaterThanOrEqual(44)
  }
})

test('stage 4: dashboard, CSV button and user filters, change history, program restriction, announcement period', async ({ page }, testInfo) => {
  await adminLogin(page, ADMINS.full)
  await page.goto('/admin')
  await expect(page.locator('#dashboard-users')).toBeVisible()
  await expect(page.locator('#dashboard-transactions')).toBeVisible()
  await capture(page, testInfo, 'admin-100-dashboard')

  await page.goto('/admin/users?identity=verified')
  await expect(page.getByRole('button', { name: /CSV/ })).toBeVisible()
  await capture(page, testInfo, 'admin-101-users-csv-filters')

  await page.goto(`/admin/users?q=${encodeURIComponent(USERS.history)}`)
  await page.getByRole('link', { name: 'E2E変更履歴' }).first().click()
  await expect(page.locator('#change-history')).toBeVisible()
  await capture(page, testInfo, 'admin-102-user-change-history')

  await page.goto('/admin/programs')
  await page.getByRole('link', { name: PROGRAMS.back }).click()
  await page.getByRole('radio', { name: /^公開終了/ }).check()
  await expect(page.getByRole('button', { name: '公開終了にする' })).toBeVisible()
  await capture(page, testInfo, 'admin-103-program-restriction')

  await page.goto('/admin/announcements')
  await page.getByRole('link', { name: 'E2E：予約したお知らせ' }).click()
  await expect(page.locator('.announcement-admin-meta')).toContainText('予約中')
  await capture(page, testInfo, 'admin-104-announcement-scheduled')
})

test('diet / health programs: search by genre, notice, purchase conditions, editor, final agreement, records, admin', async ({ page }, testInfo) => {
  await page.goto('/programs?genre=diet')
  await expect(page.locator('.program-card .genre-tag').first()).toHaveText('ダイエット')
  await capture(page, testInfo, 'user-100-search-genre')
  await openPublicProgram(page, PROGRAMS.walk)
  await expect(page.locator('.wellness-notice')).toBeVisible()
  await capture(page, testInfo, 'user-101-public-detail-wellness')

  await login(page, USERS.beginner)
  await openPublicProgram(page, PROGRAMS.walk)
  await page.getByRole('link', { name: '購入手続きを体験する（デモ）' }).click()
  await expect(page.getByText('✓ 購入条件（18歳以上）を満たしています。')).toBeVisible()
  await capture(page, testInfo, 'user-102-checkout-wellness')
  await openPurchase(page, 'E2E ダイエット新作')
  await expect(page.locator('.meal-note')).toBeVisible()
  await capture(page, testInfo, 'user-103-purchased-wellness')
  await page.goto('/training')
  await expect(page.locator('.training-log .meal-note').first()).toBeVisible()
  await capture(page, testInfo, 'user-104-training-log-meal')
  await page.goto('/training/new')
  await page.getByLabel('プログラム').selectOption({ label: 'E2E ダイエット新作' })
  await page.getByRole('button', { name: /ウォーキング/ }).click()
  await capture(page, testInfo, 'user-105-training-log-time-distance')

  await login(page, USERS.seller)
  await page.goto('/my/programs/new')
  await page.getByLabel('ジャンル').selectOption('health')
  await capture(page, testInfo, 'seller-100-editor-genre')
  await page.goto('/my/programs')
  await page.getByRole('link', { name: 'E2E ダイエット下書き' }).first().click()
  await page.getByRole('link', { name: '販売開始の最終確認へ' }).click()
  await expect(page.getByText('効果を断定する表現（「必ず痩せる」「病気が治る」など）を使っていません')).toBeVisible()
  await capture(page, testInfo, 'seller-101-sale-confirm-no-claims')

  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/programs?genre=diet')
  await expect(page.locator('tr.admin-row').first()).toBeVisible()
  await capture(page, testInfo, 'admin-110-programs-genre')
})

test('hamburger menus opened (375px only)', async ({ page }, testInfo) => {
  test.skip(!isMobile(testInfo), 'the hamburger menu appears only at 900px and below')
  await login(page, USERS.buyer)
  await page.goto('/')
  await page.getByRole('button', { name: 'メニューを開く' }).click()
  await capture(page, testInfo, 'user-90-menu-open')
  await adminLogin(page, ADMINS.full)
  await page.getByRole('button', { name: 'メニューを開く' }).click()
  await capture(page, testInfo, 'admin-90-menu-open')
})

test('confirmation dialog opened (a danger action and a normal action)', async ({ page }, testInfo) => {
  await login(page, USERS.buyer)
  await page.goto('/purchases')
  await page.locator('.purchase-card', { hasText: PROGRAMS.legs }).getByRole('link', { name: /返金/ }).click()
  await page.getByLabel('返金理由（必須）').fill('E2E：確認ダイアログのスクリーンショット')
  await page.getByRole('button', { name: '返金を申請する' }).click()
  const dialog = page.getByRole('dialog', { name: '返金を申請しますか？' })
  await expect(dialog).toBeVisible()
  await capture(page, testInfo, 'user-60-confirm-dialog-danger')
  await dialog.getByRole('button', { name: 'キャンセル' }).click()
  await expect(dialog).toHaveCount(0)
  await expect(page.getByRole('heading', { name: '返金申請' })).toBeVisible() // nothing was sent

  await adminLogin(page, ADMINS.full)
  await page.goto('/admin/users?q=E2E購入者')
  await page.getByRole('link', { name: 'E2E購入者' }).first().click()
  await page.getByLabel('利用者向けの停止理由（必須）').fill('E2E：確認ダイアログのスクリーンショット')
  await page.getByRole('button', { name: 'アカウントを停止する' }).click()
  const adminDialog = page.getByRole('dialog', { name: 'このユーザーのアカウントを停止しますか？' })
  await expect(adminDialog).toBeVisible()
  await capture(page, testInfo, 'admin-60-confirm-dialog')
  await adminDialog.getByRole('button', { name: 'キャンセル' }).click()
  await expect(adminDialog).toHaveCount(0)
  await expect(page.getByRole('button', { name: 'アカウントを停止する' })).toBeVisible() // not suspended
})

test('admin side menu (1280px only): grouped, current screen highlighted, items follow the permissions', async ({ page }, testInfo) => {
  test.skip(isMobile(testInfo), 'the side menu appears only above 900px')
  await adminLogin(page, ADMINS.full)
  await expect(page.getByRole('button', { name: 'メニューを開く' })).toBeHidden()
  const menu = page.locator('#admin-menu')
  const box = await menu.boundingBox()
  expect(box?.x).toBe(0)
  expect(box?.width).toBeLessThan(300)
  const nav = page.getByRole('navigation', { name: '運営メニュー' })
  for (const group of ['概要', 'ユーザー・商品', '取引・返金', '対応', '配信', '運営者']) {
    await expect(nav.getByRole('group', { name: group })).toBeVisible()
  }
  await expect(nav.getByRole('link', { name: 'ダッシュボード' })).toHaveClass(/active/)
  await nav.getByRole('link', { name: 'ユーザー管理' }).click()
  await expect(nav.getByRole('link', { name: 'ユーザー管理' })).toHaveClass(/active/)
  await expect(nav.getByRole('link', { name: 'ダッシュボード' })).not.toHaveClass(/active/)
  await expect(page.locator('.admin-account').getByText('E2E運営（全権限）')).toBeVisible()
  await capture(page, testInfo, 'admin-91-side-menu')

  // A short screen: only the menu list scrolls, the account area stays visible at the foot
  await page.setViewportSize({ width: 1280, height: 480 })
  const scrolls = await nav.evaluate((el) => el.scrollHeight > el.clientHeight && getComputedStyle(el).overflowY === 'auto')
  expect(scrolls).toBe(true)
  await expect(page.locator('.admin-account').getByRole('button', { name: 'ログアウト' })).toBeInViewport()
  await page.setViewportSize({ width: 1280, height: 800 })

  // An operator without permissions: no 返金審査・お問い合わせ, and no 運営者 group at all (not even its heading)
  await page.context().clearCookies()
  await adminLogin(page, ADMINS.limited)
  await expect(nav.getByRole('link', { name: 'ユーザー管理' })).toBeVisible()
  await expect(nav.getByRole('link', { name: '返金審査' })).toHaveCount(0)
  await expect(nav.getByRole('link', { name: 'お問い合わせ' })).toHaveCount(0)
  await expect(nav.getByRole('link', { name: '運営者管理' })).toHaveCount(0)
  await expect(nav.getByRole('group', { name: '運営者' })).toHaveCount(0)
  await expect(nav.getByText('運営者', { exact: true })).toHaveCount(0)
  await capture(page, testInfo, 'admin-92-side-menu-limited')
})