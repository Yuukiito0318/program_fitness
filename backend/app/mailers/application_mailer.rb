class ApplicationMailer < ActionMailer::Base
  # The mail delivery service is not selected yet. The sender address comes from MAIL_FROM.
  default from: -> { ENV.fetch("MAIL_FROM", "program fitness <no-reply@localhost>") }
  layout "mailer"

  # F2: no email to withdrawn users, except the withdrawal notices themselves. This is the single check for every
  # mailer: it runs when the message is built, right before it is delivered (in the background job), so a
  # withdrawal that happened after the email was queued is respected too. The screens' actions (e.g. saving an
  # inquiry reply) are not affected; only the email is skipped and the skip is logged (no address in the log).
  MAIL_TO_WITHDRAWN_USERS_ALLOWED = %w[AccountMailer#account_withdrawn AccountMailer#account_withdrawn_by_admin].freeze
  after_action :skip_mail_to_withdrawn_users

  private
    def skip_mail_to_withdrawn_users
      return if MAIL_TO_WITHDRAWN_USERS_ALLOWED.include?("#{self.class.name}##{action_name}")

      addresses = Array(message.to).map { |a| a.to_s.strip.downcase }
      return if addresses.empty?

      withdrawn_ids = User.withdrawn.where(email_address: addresses).pluck(:id)
      return if withdrawn_ids.empty?

      message.perform_deliveries = false
      Rails.logger.info("[mail] not sent to a withdrawn user: #{self.class.name}##{action_name} (user ##{withdrawn_ids.join(', #')})")
    end

    # Links in emails open pages of the frontend app (React), not Rails.
    def frontend_url(path, **query)
      base = ENV.fetch("FRONTEND_URL", "http://localhost:5173").chomp("/")
      url = "#{base}#{path}"
      query.empty? ? url : "#{url}?#{query.to_query}"
    end
end
