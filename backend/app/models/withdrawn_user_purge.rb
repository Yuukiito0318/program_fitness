# W8: after the retention period (User.withdrawn_retention_period, W7) a withdrawn user's personal data is erased
# so the account can no longer be tied to a person, and the training logs are deleted.
#
# The single place that does it. Called by:
#   - `rails withdrawn_users:purge`  (manual, lib/tasks/withdrawn_users.rake)
#   - WithdrawnUserPurgeJob           (recurring, config/recurring.yml, run by Solid Queue: bin/jobs)
#
# Erased: email address (replaced by an address that cannot receive mail, so the real address can be registered
# again: W9), nickname, bio, birth date, training start month, password (random), email verification and identity
# verification (demo) times, login sessions.
# Deleted: training logs (and their exercises), favorites (F4), notifications and announcement read / hidden
# records (N9), the user information change history (4-3).
# Report snapshots (F1): the profile copied at report time is replaced, in every report the user made or was the
# subject of — nickname / bio of a reported user, seller_nickname of a reported program, author_nickname of a
# reported review become 「退会したユーザー（個人情報削除済み）」 / nil. The report itself (reason, detail, review body
# and rating, program title, clue, history) is kept.
# Kept (records): the user row (id), demo orders, refund requests and their history, reviews, reports, inquiries,
# account suspensions, program status events, the programs themselves, operator audit logs.
#
# Safe to run any number of times: users whose data is already erased are skipped.
class WithdrawnUserPurge
  ERASED_EMAIL_DOMAIN = "withdrawn.invalid".freeze # .invalid never receives mail (RFC 2606)

  def self.due(now = Time.current)
    User.withdrawn.where(personal_data_erased_at: nil).where(withdrawn_at: ..(now - User.withdrawn_retention_period))
  end

  # Returns the number of users whose data was erased.
  def self.run(now: Time.current, logger: Rails.logger)
    count = 0
    due(now).find_each do |user|
      erase!(user, now)
      count += 1
    end
    logger&.info("[withdrawn_users:purge] erased personal data of #{count} withdrawn user(s)")
    count
  end

  def self.erase!(user, now = Time.current)
    User.transaction do
      user.lock!
      next if user.personal_data_erased? || !user.withdrawn?

      user.training_logs.destroy_all
      user.favorites.delete_all
      user.avatar.purge if user.avatar.attached? # 1-2: the profile image is personal data too
      # N9: the user's notifications and their read / hidden records of announcements
      user.notifications.delete_all
      user.announcement_receipts.delete_all
      user.change_events.delete_all # 4-3: the change history goes with the personal data
      user.sessions.delete_all
      scrub_report_snapshots!(user)
      user.update_columns(
        email_address: "erased-user-#{user.id}@#{ERASED_EMAIL_DOMAIN}",
        password_digest: BCrypt::Password.create(SecureRandom.base58(32)),
        nickname: nil, bio: nil, birth_date: nil, training_started_on: nil, unconfirmed_email: nil, email_change_sent_at: nil,
        email_verified_at: nil, identity_verified_demo_at: nil,
        personal_data_erased_at: now, updated_at: now
      )
    end
  end

  # Snapshot keys that hold the reported user's profile, by target kind (see Report.*_snapshot / build_user_report).
  # The reporter's own profile is never copied into a snapshot, so reports the user made need no change here
  # (their name on operator screens comes from the user row, which is erased above).
  PROFILE_KEYS = {
    "user" => { "nickname" => User::ERASED_DISPLAY_NAME, "bio" => nil },
    "program" => { "seller_nickname" => User::ERASED_DISPLAY_NAME },
    "review" => { "author_nickname" => User::ERASED_DISPLAY_NAME }
  }.freeze

  def self.scrub_report_snapshots!(user)
    Report.where(reported_user_id: user.id).find_each do |report|
      replacements = PROFILE_KEYS.fetch(report.target_kind, {})
      snapshot = (report.snapshot || {}).dup
      replacements.each { |key, value| snapshot[key] = value if snapshot.key?(key) }
      report.update_columns(snapshot: snapshot) if snapshot != report.snapshot
    end
  end
  private_class_method :scrub_report_snapshots!
end
