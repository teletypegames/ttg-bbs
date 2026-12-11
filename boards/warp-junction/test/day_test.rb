# frozen_string_literal: true

require 'test_helper'

class DayTest < Minitest::Test
  def test_days_count_from_new_year_two_thousand_twenty_six
    assert_equal 0, Day.number(Date.new(2026, 1, 1))
    assert_equal 344, Day.number(Date.new(2026, 12, 11))
    assert_equal Date.new(2026, 12, 11), Day.date(344)
  end

  def test_today_and_yesterday_take_scores
    assert Day.open?(10, today: 10)
    assert Day.open?(9, today: 10)
    refute Day.open?(8, today: 10)
    refute Day.open?(11, today: 10)
  end
end
