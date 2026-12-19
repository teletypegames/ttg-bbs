# frozen_string_literal: true

require 'test_helper'
require_relative '../../lib/ui/petscii'

class PetsciiTest < Minitest::Test
  Board = Struct.new(:services)

  # A catalog whose archive does not answer.
  class SilentCatalog
    def directories = [BoardTest::DIRECTORY]

    def titles(_directory) = nil
  end

  def test_a_deep_link_into_a_silent_archive_falls_back_to_the_menu
    session = Rubbs::Test::Session.new(petscii: true, keys: [' ', 'q'], forwarded: { 'BBS_GOTO' => 'directory:c64' })
    UI::Petscii.new(session, {}, Board.new({ catalog: SilentCatalog.new })).run

    output = session.output.gsub(/\e\[[\d;]*m/, '')
    assert_includes output, 'The archive did not answer'
    assert_includes output, 'how to download'
  end
end
