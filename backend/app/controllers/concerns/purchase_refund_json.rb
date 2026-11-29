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
        title: access.title,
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
        }
      }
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
