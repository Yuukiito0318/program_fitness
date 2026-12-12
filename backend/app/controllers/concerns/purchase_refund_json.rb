# JSON for the buyer's demo purchases and their refund requests.
# Never contains payment details (none exist), the seller's opinion, or the operator's internal reasons.
module PurchaseRefundJson
  extend ActiveSupport::Concern

  private
    def purchase_json(access, now = Time.current)
      request = access.refund_request
      {
        id: access.id,
        order_number: access.order_number,
        # For reporting the program from the purchased view (nil if the program was deleted). Not a user id.
        program_id: access.program_id,
        title: access.title,
        # D1 / D7: the genre at purchase time (older snapshots = 筋トレ) and the notice for diet / health
        genre: access.genre,
        genre_label: access.genre_label,
        wellness_notice: access.wellness? ? Program::WELLNESS_NOTICE : nil,
        # The seller at purchase time, by nickname only; "退会したユーザー" after the seller withdrew (W5).
        seller: purchase_seller_json(access.seller),
        price: access.price,
        payment_method: access.payment_method,
        payment_method_label: access.payment_method_label,
        # Demo purchases are always treated as "payment completed (demo)"; konbini awaiting payment is not modeled.
        payment_status_label: "支払い完了（デモ）",
        purchased_at: access.purchased_at.iso8601,
        access_kind: "dev_demo",
        revoked: !access.revoked_at.nil?,
        viewable: access.viewable?,
        refund: {
          deadline_at: access.refund_deadline_at.iso8601,
          window_open: access.refund_window_open?(now),
          can_request: DemoProgramAccess.enabled_environment? && request.nil? && access.revoked_at.nil? &&
                       access.refund_window_open?(now),
          request: request && buyer_refund_json(request, now)
        },
        review: purchase_review_summary(access, now),
        view_blocked_reason: access.viewable? ? nil : view_blocked_reason(access)
      }
    end

    def purchase_seller_json(seller)
      return { nickname: nil, withdrawn: false, public_id: nil } unless seller

      { nickname: seller.display_nickname, withdrawn: seller.withdrawn?, public_id: seller.seller_page_id }
    end

    # Why the buyer cannot view the program. The operator's suspension reason is never shown to buyers (M3).
    def view_blocked_reason(access)
      return "閲覧権限が取り消されています（デモ注文）。" if access.revoked_at
      return "返金が完了したため、このプログラムは閲覧できません。" if access.refund_request&.refunded?
      return "運営により公開が停止されたため閲覧できません。" if access.program_admin_suspended?
      if access.view_blocked_by_refund?
        return "返金申請の審査中のため、このプログラムは閲覧できません。却下された場合は閲覧を再開できます。"
      end

      "このプログラムは閲覧できません。"
    end

    # Short review status for the purchase history (details: GET /api/my/purchases/:id/review).
    def purchase_review_summary(access, now)
      state = Review.posting_state(access, now)
      { posted: access.reviews.active.exists?, can_post: state[:ok], code: state[:code], message: state[:message],
        available_on: state[:available_at].to_date.iso8601 }
    end

    def buyer_refund_json(request, now)
      {
        id: request.id,
        status: request.current_status(now),
        status_label: request.current_status_label(now),
        requested_at: request.requested_at.iso8601,
        reason: request.reason,
        exception: request.exception?,
        decision: request.decision,
        decided_at: request.decided_at&.iso8601,
        refunded_at: request.refunded_at&.iso8601
      }
    end
end
