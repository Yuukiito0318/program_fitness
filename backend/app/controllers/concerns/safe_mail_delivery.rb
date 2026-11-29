# Queue an email without letting a mail problem break the request.
# Records are saved BEFORE this is called, so a failure here never loses data; it is only logged.
# (Failures while actually sending happen later in the background job and are handled by the mailer.)
module SafeMailDelivery
  private
    def deliver_mail_safely(description)
      yield.deliver_later
      true
    rescue StandardError => e
      Rails.logger.error("[mail] could not queue #{description}: #{e.class}: #{e.message}")
      false
    end
end
