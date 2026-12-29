# frozen_string_literal: true

require 'test_helper'
require 'brochure_fixtures'
require_relative '../../lib/ui/modern'
require_relative '../../lib/ui/petscii'

# The brochures on both faces, on a fake line over recorded answers.
class BrochuresTest < Minitest::Test
  include BoardTest

  def plain(text) = text.gsub(/\e\[[\d;?]*[A-Za-z]/, '')

  def petscii(*keys, **)
    session = Rubbs::Test::Session.new(petscii: true, keys: keys)
    UI::Petscii.new(session, {}, BrochureFixtures.board(**)).run
    plain(session.output)
  end

  def modern(*keys, **)
    before = Rubbs.config.board
    Rubbs.config.board = BrochureFixtures.board(**)
    session = Rubbs::Test::Session.new(keys: [*keys, :alt_x])
    UI::Modern::APP.run(session: session, session_id: 'test')
    plain(session.output).gsub(/\s+/, ' ')
  ensure
    Rubbs.config.board = before
  end

  def still_loading = BrochureFixtures.answer('brochures').index { |entry| entry['software'] == 'still-loading' } + 1

  def test_the_c64_reads_a_brochure_and_a_choice
    out = petscii('b', still_loading.to_s, :enter, 'q', '1', :enter, '1', :enter, 'q', 'q', 'q', 'q', 'q')

    assert_includes out, 'STILL LOADING'
    assert_includes out, 'A garage full of old computers'
    assert_includes out, 'Which year do you start in?'
    assert_includes out, 'There is a C64 in every other bedroom'
    assert_includes out, 'download stillloading.d64 (c64)'
  end

  def test_the_c64_lines_leave_the_last_column_free
    face = UI::Petscii.new(Rubbs::Test::Session.new(petscii: true), {}, BrochureFixtures.board)
    %w[still-loading impostor].each do |name|
      lines = face.send(:brochure_lines, BrochurePageModel.from_answer(BrochureFixtures.answer("brochure-#{name}")))

      assert_empty(lines.map { |line| plain(line) }.select { |line| line.size > 39 })
    end
  end

  def test_the_c64_tells_when_the_site_is_silent
    out = capture_io { @out = petscii('b', ' ', 'q', silent: true) } && @out

    assert_includes out.gsub(/\s+/, ' '), 'teletypegames.org did not answer'
  end

  def test_a_title_with_a_brochure_has_a_key_for_it
    out = petscii('1', '1', :enter, 'b', 'q', 'q', 'q', 'q', 'q')

    assert_includes out, 'more'
    assert_includes out, 'Norman is exactly where he'
    assert_match(/^ 1 1k  X xmodem  B more  M net  Q back ?/, out)
  end

  def test_a_disk_goes_by_plain_xmodem_only
    out = petscii('2', '1', :enter, 'q', 'q', 'q')

    refute_includes out, '1k'
    assert_includes out, 'mount the disk'
  end

  def test_the_desktop_opens_a_brochure
    out = modern(:f3, :enter)

    assert_includes out, 'Brochures'
    assert_includes out.delete(' ║'), 'Normanisexactlywherehebelongs'
    assert_includes out, 'Download IMPOSTOR.PRG (C64)'
  end
end
