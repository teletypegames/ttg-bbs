# frozen_string_literal: true

require 'date'

# The days of the daily challenge: day 0 is 2026-01-01 (UTC), and every day
# has its own map from the game's generator (wj level daily N).
module Day
  # The first day of the challenge.
  EPOCH = Date.new(2026, 1, 1)

  # The number of +date+ (default: today in UTC).
  def self.number(date = Time.now.utc.to_date) = (date - EPOCH).to_i

  # The date of day +number+.
  def self.date(number) = EPOCH + number.to_i

  # Whether day +number+ still takes scores: today or yesterday (a game
  # started before midnight).
  def self.open?(number, today: self.number) = [today, today - 1].include?(number.to_i)
end
