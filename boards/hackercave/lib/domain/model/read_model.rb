# frozen_string_literal: true

require 'time'

# One time an RFC was opened on the board (a row of the reads table of
# data/hackercave.sqlite3); the class counts them.
class ReadModel < Rubbs::Common::Storage::Model
  table :reads

  # Counts a read of RFC +number+ at +at+; nil when the database fails.
  def self.add(number, at: Time.now.utc) = guard(nil) { insert(rfc: Integer(number), at: at.utc.iso8601) }

  # How many times RFC +number+ was opened; 0 when the database fails.
  def self.count_of(number) = guard(0) { where(rfc: Integer(number)).count }

  # The +n+ most read RFCs as [number, reads], most read first; empty when
  # the database fails.
  def self.top(n)
    guard([]) { group_and_count(:rfc).order(Sequel.desc(:count), :rfc).limit(n).map { |r| [r[:rfc], r[:count]] } }
  end

  # The value of the block, or +fallback+ when the database fails (logged).
  def self.guard(fallback)
    yield
  rescue Sequel::DatabaseError => e
    Rubbs.log('reads', "#{e.class}: #{e.message}")
    fallback
  end

  private_class_method :guard
end
