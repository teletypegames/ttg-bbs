# frozen_string_literal: true

require_relative '../test_helper'

class ReactionsServiceTest < Minitest::Test
  Work = Struct.new(:id)

  def test_counts_are_asked_for_all_works_at_once_and_kept_a_while
    asked = []
    now = 0
    counts = lambda do |paths|
      asked << paths
      { '/pixelia/art/a' => { 'likes' => 2, 'boosts' => 0, 'replies' => 3 } }
    end
    service = ReactionsService.new(counts: counts, ttl: 60, clock: -> { now })
    a = Work.new('a')
    b = Work.new('b')
    assert_equal '♥2 ✉3', service.of(a, [a, b]).short
    assert_equal '+2 @3', service.of(a, [a, b]).short(petscii: true)
    assert service.of(b, [a, b]).none?
    assert_equal 1, asked.size
    now = 61
    service.of(b, [a, b])
    assert_equal [%w[/pixelia/art/a /pixelia/art/b]] * 2, asked
  end
end
