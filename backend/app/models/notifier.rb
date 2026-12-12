# 通知の作成（N1, N9）: the single place that creates notifications. Each event site calls one method here after
# its own operation has succeeded.
#
# - No notification for a withdrawn user (N9; the withdrawal notices are emails, not notifications).
# - Failure policy: the original operation (purchase, refund decision, reply…) has priority. A failure here is
#   logged ("[notification] …") and swallowed, never raised; the insert runs in a savepoint so it cannot break a
#   surrounding transaction either.
# - Nothing about other people goes into params (N2): no buyer names / emails, no operator notes, no report outcome
#   or reporter, no suspension reason (the seller reads the reason on the preview screen).
class Notifier
  class << self
    # 購入・販売: the buyer and the seller of a demo order.
    def purchase_completed(access)
      notify(access.user, "purchase_completed", { title: access.title, order_number: access.order_number },
             "/purchases/#{access.id}")
      notify(access.seller, "program_purchased", { title: access.title },
             access.program_id ? "/my/programs/#{access.program_id}" : "/my/programs")
    end

    # 販売者への支払い（デモ）の記録
    def payout_recorded(payout)
      period = "#{I18n.l(payout.week_start, format: :long)}〜#{I18n.l(payout.week_end, format: :long)}"
      notify(payout.seller, "payout_recorded", { period: period, amount: payout.amount.to_fs(:delimited) }, "/sales")
    end

    # 返金申請の受付（購入者の申請、または運営による72時間経過後の例外申請の登録）
    def refund_requested(request)
      access = request.demo_program_access
      notify(request.buyer, request.exception? ? "refund_exception_registered" : "refund_requested",
             { title: access.title }, "/purchases/#{access.id}/refund")
      notify(request.seller, "refund_received", { title: access.title, deadline_at: request.seller_deadline_at.iso8601 },
             "/sales/refunds/#{request.id}")
    end

    # 返金の審査結果（承認 = 返金完了（デモ）／却下）
    def refund_decided(request)
      access = request.demo_program_access
      approved = request.refunded?
      notify(request.buyer, approved ? "refund_approved" : "refund_rejected", { title: access.title },
             "/purchases/#{access.id}/refund")
      notify(request.seller, approved ? "sales_refund_approved" : "sales_refund_rejected", { title: access.title },
             "/sales/refunds/#{request.id}")
    end

    # 問い合わせへの返信（ログインして問い合わせた人だけ。ログインなしの問い合わせはメールのみ）
    def inquiry_replied(inquiry)
      notify(inquiry.user, "inquiry_replied", { subject: inquiry.subject, inquiry_id: inquiry.id },
             "/inquiries/#{inquiry.id}")
    end

    def inquiry_expected_reply_date(inquiry)
      notify(inquiry.user, "inquiry_expected_reply_date",
             { subject: inquiry.subject, inquiry_id: inquiry.id, date: inquiry.expected_reply_on.iso8601 },
             "/inquiries/#{inquiry.id}")
    end

    # 4-4: the kind follows the program's new status (admin_hidden / admin_suspended / admin_ended)
    def program_admin_restricted(program)
      notify(program.user, "program_#{program.status}", { title: program.title }, "/my/programs/#{program.id}")
    end

    def program_admin_suspended(program) = program_admin_restricted(program)

    def program_admin_unsuspended(program)
      notify(program.user, "program_admin_unsuspended", { title: program.title }, "/my/programs/#{program.id}")
    end

    def review_removed(review)
      access = review.demo_program_access
      notify(review.user, "review_removed", { program_title: access&.title.to_s },
             access ? "/purchases/#{access.id}" : "/purchases")
    end

    # 通報の対応が終わった（対応済み・対応不要のどちらも同じ文言。対応の中身は書かない: R7）
    def report_closed(report)
      notify(report.reporter, "report_closed", { target: report_target(report) }, "/reports")
    end

    private
      def notify(user, kind, params, link_path)
        return nil if user.nil? || user.withdrawn?

        Notification.transaction(requires_new: true) do
          Notification.create!(user: user, kind: kind, params: params, link_path: link_path)
        end
      rescue StandardError => e
        Rails.logger.error("[notification] could not create #{kind} for user ##{user&.id}: #{e.class}: #{e.message}")
        nil
      end

      # Same words the reporter already sees on 「通報した内容」 (target only; never the outcome).
      def report_target(report)
        s = report.snapshot || {}
        case report.target_kind
        when "program" then "プログラム「#{s['title']}」"
        when "review" then "「#{s['program_title']}」へのレビュー"
        else s["clue"].to_s.presence || "ユーザー"
        end
      end
  end
end
