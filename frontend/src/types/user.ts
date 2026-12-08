/** The logged-in user's own account (GET /api/session, /api/profile). */
export type CurrentUser = {
  id: number
  email_address: string
  email_verified: boolean
  nickname: string | null
  bio: string | null
  /** YYYY-MM-DD */
  birth_date: string
  age: number
  /** YYYY-MM */
  training_started_on: string
  training_years: number
  seller_requirements: import('./program').SellerRequirements
  created_at: string
  /** 1-1: the new address waiting for its confirmation link (null when none) */
  unconfirmed_email: string | null
  /** 1-2: the profile image (null = default look) */
  avatar_url: string | null
}

export type UserResponse = { user: CurrentUser }
export type MessageResponse = { message: string }
