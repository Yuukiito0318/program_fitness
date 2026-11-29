ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/session_test_helper"

module ActiveSupport
  class TestCase
    # Tests run one at a time (no `parallelize`). Threaded parallel tests deadlocked on PostgreSQL while fixtures
    # were being loaded, and travel_to (used for the 72-hour / 120-hour deadline tests) stubs the clock for the
    # whole process, so it is not safe across threads. Process-based parallelism needs fork (not on Windows).
    # The whole suite takes about 15 seconds serially.

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end
