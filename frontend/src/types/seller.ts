import type { PublicProgramCard } from './program'
import type { PublicReview } from './review'

/** 販売者ページ（GET /api/sellers/:public_id）。No user id, sales count or sales amount. */
export type SellerPageResponse = {
  seller: { public_id: string; nickname: string | null; bio: string | null; training_years: number; avatar_url: string | null }
  stats: { programs_count: number; reviews: { count: number; average: number | null } }
  programs: PublicProgramCard[]
}

/** GET /api/sellers/:public_id/reviews */
export type SellerReviewList = {
  reviews: (PublicReview & { program: { id: number; title: string } })[]
  total: number
  page: number
  per_page: number
  total_pages: number
}
