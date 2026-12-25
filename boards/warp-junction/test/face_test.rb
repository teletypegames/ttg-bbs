# frozen_string_literal: true

require_relative 'test_helper'
require 'ttg/common'
require 'ui/modern'
require 'ui/petscii'

# What the lists tell a guest and a caller with an account.
class FaceTest < Minitest::Test
  def row = LeaderboardService::Row.new(rank: 1, name: 'XYZ', account: false, score: 90, delivered: 7)

  def test_only_a_guest_hears_how_a_name_gets_on_the_list
    assert_includes UI::Wording.detail(row, guest: true), UI::Wording::GUEST
    refute_includes UI::Wording.detail(row), UI::Wording::GUEST
  end
end
