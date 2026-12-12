import { useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { useLatestQuery } from '../../lib/useLatestQuery'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { ACCOUNT_STATUS_BADGE, ACCOUNT_STATUS_LABELS, type AdminUserListResponse } from '../types'
import { formatDate } from '../format'
import { CsvExportButton } from '../components/CsvExportButton'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'

const KEYS = ['q', 'status', 'registered_from', 'registered_to', 'age_check', 'identity', 'training_years_min', 'training_years_max'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters


// ユーザー一覧・検索（運営者専用）
export function AdminUsersPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const queryKey = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const { result, loading } = useLatestQuery<AdminUserListResponse>(`/api/admin/users${queryKey ? `?${queryKey}` : ''}`)

  const apply = (filters: Filters, page = 1) => {
    const next = new URLSearchParams()
    for (const k of KEYS) if (filters[k].trim()) next.set(k, filters[k].trim())
    if (page > 1) next.set('page', String(page))
    setParams(next)
  }

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    apply(form)
  }

  const showEmail = admin?.personal_info_access ?? false
  const data = result?.data

  return (
    <>
      <h1>ユーザー管理</h1>

      <form className="card form admin-filters" onSubmit={handleSubmit} noValidate>
        <Field
          label={showEmail ? 'ニックネーム・メールアドレス・#ID' : 'ニックネーム・#ID'}
          name="q"
          type="search"
          maxLength={100}
          value={form.q}
          onChange={(e) => setForm({ ...form, q: e.target.value })}
        />
        <SelectField
          label="アカウント状態"
          name="status"
          value={form.status}
          onChange={(e) => setForm({ ...form, status: e.target.value })}
          placeholder="すべて"
          options={[
            { value: 'active', label: ACCOUNT_STATUS_LABELS.active },
            { value: 'suspended', label: ACCOUNT_STATUS_LABELS.suspended },
            // 退会済み = during the retention period and after the personal data was erased
            { value: 'withdrawn', label: ACCOUNT_STATUS_LABELS.withdrawn },
          ]}
        />
        <Field
          label="登録日（から）"
          name="registered_from"
          type="date"
          value={form.registered_from}
          onChange={(e) => setForm({ ...form, registered_from: e.target.value })}
        />
        <Field
          label="登録日（まで）"
          name="registered_to"
          type="date"
          value={form.registered_to}
          onChange={(e) => setForm({ ...form, registered_to: e.target.value })}
        />
        {/* 4-3: 年齢確認の状態（販売者条件の自己申告・本人確認（デモ））とトレーニング歴 */}
        <SelectField
          label="年齢確認（自己申告の販売者条件）"
          name="age_check"
          value={form.age_check}
          onChange={(e) => setForm({ ...form, age_check: e.target.value })}
          placeholder="すべて"
          options={[
            { value: 'met', label: '満たす（18歳以上・歴3年以上）' },
            { value: 'not_met', label: '満たさない・未入力' },
          ]}
        />
        <SelectField
          label="本人確認（デモ）"
          name="identity"
          value={form.identity}
          onChange={(e) => setForm({ ...form, identity: e.target.value })}
          placeholder="すべて"
          options={[
            { value: 'verified', label: '確認済み' },
            { value: 'unverified', label: '未確認' },
          ]}
        />
        <Field
          label="トレーニング歴（年以上）"
          name="training_years_min"
          type="number"
          inputMode="numeric"
          min={0}
          max={99}
          value={form.training_years_min}
          onChange={(e) => setForm({ ...form, training_years_min: e.target.value })}
        />
        <Field
          label="トレーニング歴（年以下）"
          name="training_years_max"
          type="number"
          inputMode="numeric"
          min={0}
          max={99}
          value={form.training_years_max}
          onChange={(e) => setForm({ ...form, training_years_max: e.target.value })}
        />
        <div className="admin-filter-actions">
          <button type="submit" className="button">
            検索
          </button>
          <button
            type="button"
            className="button secondary"
            onClick={() => {
              setForm(readFilters(new URLSearchParams()))
              setParams(new URLSearchParams())
            }}
          >
            クリア
          </button>
        </div>
      </form>

      <Alert kind="error">{result?.error}</Alert>
      <CsvExportButton path="/api/admin/users" query={queryKey} name="users" />
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total.toLocaleString()}件` : ''}</span>
        <span className="muted">登録日の新しい順</span>
      </div>

      {data && (
        <AdminTable
          headers={['ID', 'ニックネーム', showEmail && 'メールアドレス', '登録日', 'メール確認', 'トレーニング歴', '販売者条件（自己申告）', '状態']}
          loading={loading}
        >
              {data.users.map((u) => (
                <AdminRow key={u.id}>
                  <td>{u.id}</td>
                  <td>
                    <Link to={`/admin/users/${u.id}`}>
                      {u.nickname ?? (u.status === 'erased' ? '（個人情報削除済み）' : '（未設定）')}
                    </Link>
                  </td>
                  {showEmail && <td className="break">{u.email_address ?? <span className="muted">—</span>}</td>}
                  <td>{formatDate(u.registered_at)}</td>
                  <td>{u.email_verified ? '確認済み' : '未確認'}</td>
                  <td>{u.training_years === null ? <span className="muted">—</span> : `${u.training_years}年`}</td>
                  <td>{u.seller_requirements_met ? '満たす' : '満たさない'}</td>
                  <td>
                    <span className={ACCOUNT_STATUS_BADGE[u.status]}>{ACCOUNT_STATUS_LABELS[u.status]}</span>
                    {u.withdrawn_at && <div className="muted">退会 {formatDate(u.withdrawn_at)}</div>}
                  </td>
                </AdminRow>
              ))}
              {data.users.length === 0 && <AdminEmptyRow>該当するユーザーはいません。</AdminEmptyRow>}
        </AdminTable>
      )}

      {data && data.total_pages > 1 && (
        <nav className="pagination">
          <button type="button" className="button secondary small" disabled={data.page <= 1}
            onClick={() => apply(readFilters(params), data.page - 1)}>
            ← 前へ
          </button>
          <span>{data.page} / {data.total_pages}</span>
          <button type="button" className="button secondary small" disabled={data.page >= data.total_pages}
            onClick={() => apply(readFilters(params), data.page + 1)}>
            次へ →
          </button>
        </nav>
      )}
    </>
  )
}
