# frozen_string_literal: true

require 'test_helper'

# HttpJson::Cache: a failure is remembered for a while, but the failures of
# many keys do not pile up.
class HttpJsonTest < Minitest::Test
  def setup
    @cache = HttpJson::Cache.new(ttl: 120, max_entries: 4)
    @now   = 0.0
    clock  = -> { @now }
    @cache.define_singleton_method(:monotonic) { clock.call }
  end

  def fail_on(key)
    assert_raises(RuntimeError) { @cache.fetch(key) { raise 'HTTP 404' } }
  end

  def test_a_failure_is_raised_again_without_asking
    fail_on(:a)
    asked = false
    assert_raises(RuntimeError) { @cache.fetch(:a) { asked = true } }
    refute asked
  end

  def test_the_failures_of_many_keys_stay_few
    100.times { |number| fail_on([:acct, "bot#{number}"]) }
    assert_equal 4, @cache.failures
  end

  def test_old_failures_go_when_a_new_one_comes
    fail_on(:a)
    @now += HttpJson::Cache::FAILURE_TTL
    fail_on(:b)
    assert_equal 1, @cache.failures
  end

  def test_a_success_forgets_the_failure
    fail_on(:a)
    @now += HttpJson::Cache::FAILURE_TTL
    assert_equal 'ok', @cache.fetch(:a) { +'ok' }
    assert_equal 0, @cache.failures
  end
end
