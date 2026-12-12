// Small helper for calling the Rails API.
//
// VITE_API_BASE_URL is empty in development: requests go to "/api/..." on the Vite
// dev server and are proxied to Rails (see vite.config.ts), so the login cookie is
// a same-origin cookie.
const API_BASE_URL = import.meta.env.VITE_API_BASE_URL ?? ''

/** Full URL of an API path, for plain links such as file downloads (the login cookie is sent with them). */
export const apiUrl = (path: string) => `${API_BASE_URL}${path}`

/** Validation errors per field, already formatted as full Japanese messages. */
export type FieldErrors = Record<string, string[]>

export class ApiError extends Error {
  readonly status: number
  readonly fieldErrors: FieldErrors
  /** The JSON error body as returned by the server (e.g. { error, code }). */
  readonly payload: Record<string, unknown>

  constructor(status: number, message: string, fieldErrors: FieldErrors = {}, payload: Record<string, unknown> = {}) {
    super(message)
    this.status = status
    this.fieldErrors = fieldErrors
    this.payload = payload
  }
}

type Method = 'GET' | 'POST' | 'PATCH' | 'DELETE'

async function request<T>(method: Method, path: string, body?: unknown): Promise<T> {
  const headers: Record<string, string> = {
    Accept: 'application/json',
    // Required by the backend for state-changing requests (CSRF protection).
    'X-Requested-With': 'XMLHttpRequest',
  }
  if (body !== undefined) headers['Content-Type'] = 'application/json'

  let response: Response
  try {
    response = await fetch(`${API_BASE_URL}${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
      credentials: 'same-origin',
    })
  } catch {
    throw new ApiError(0, 'サーバーに接続できませんでした。通信環境を確認してください。')
  }

  if (response.status === 204) return undefined as T

  const data: unknown = await response.json().catch(() => null)
  if (!response.ok) {
    const payload = (data ?? {}) as { error?: string; errors?: FieldErrors }
    const message =
      payload.error ??
      (payload.errors ? '入力内容を確認してください。' : `エラーが発生しました（${response.status}）`)
    throw new ApiError(response.status, message, payload.errors ?? {}, (data ?? {}) as Record<string, unknown>)
  }
  return data as T
}

/** multipart/form-data upload (e.g. the profile image). The browser sets the Content-Type with its boundary. */
async function upload<T>(path: string, form: FormData): Promise<T> {
  let response: Response
  try {
    response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'POST',
      headers: { Accept: 'application/json', 'X-Requested-With': 'XMLHttpRequest' },
      body: form,
      credentials: 'same-origin',
    })
  } catch {
    throw new ApiError(0, 'サーバーに接続できませんでした。通信環境を確認してください。')
  }
  const data: unknown = await response.json().catch(() => null)
  if (!response.ok) {
    const payload = (data ?? {}) as { error?: string; errors?: FieldErrors }
    const message = payload.error ?? (payload.errors ? '入力内容を確認してください。' : `エラーが発生しました（${response.status}）`)
    throw new ApiError(response.status, message, payload.errors ?? {}, (data ?? {}) as Record<string, unknown>)
  }
  return data as T
}

/**
 * Downloads a file from a GET API (e.g. the operator CSVs) and saves it with the name the server gave.
 * Errors (403 / 422 ...) are thrown as ApiError with the server's message, like the other calls.
 */
async function download(path: string, fallbackName: string): Promise<void> {
  let response: Response
  try {
    response = await fetch(`${API_BASE_URL}${path}`, {
      headers: { Accept: 'text/csv, application/json', 'X-Requested-With': 'XMLHttpRequest' },
      credentials: 'same-origin',
    })
  } catch {
    throw new ApiError(0, 'サーバーに接続できませんでした。通信環境を確認してください。')
  }
  if (!response.ok) {
    const data = ((await response.json().catch(() => null)) ?? {}) as { error?: string }
    throw new ApiError(response.status, data.error ?? `エラーが発生しました（${response.status}）`, {}, data as Record<string, unknown>)
  }
  const name = response.headers.get('Content-Disposition')?.match(/filename="([^"]+)"/)?.[1] ?? fallbackName
  const url = URL.createObjectURL(await response.blob())
  const link = document.createElement('a')
  link.href = url
  link.download = name
  document.body.appendChild(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(url), 10_000)
}

export const api = {
  download,
  upload,
  get: <T>(path: string) => request<T>('GET', path),
  post: <T>(path: string, body?: unknown) => request<T>('POST', path, body ?? {}),
  patch: <T>(path: string, body?: unknown) => request<T>('PATCH', path, body ?? {}),
  delete: <T>(path: string, body?: unknown) => request<T>('DELETE', path, body),
}

/** @deprecated use api.get */
export const apiGet = api.get
