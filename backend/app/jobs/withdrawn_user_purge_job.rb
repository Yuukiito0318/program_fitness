# W8: runs WithdrawnUserPurge on a schedule (config/recurring.yml) with Solid Queue (bin/jobs).
# Only this job uses Solid Queue; other jobs (emails) keep the default adapter, so the development server, the tests
# and the E2E checks work exactly as before without bin/jobs.
class WithdrawnUserPurgeJob < ApplicationJob
  self.queue_adapter = :solid_queue
  queue_as :default

  def perform
    WithdrawnUserPurge.run
  end
end
