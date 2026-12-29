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
    assert_includes out.gsub(/\s+/, ' '), 'There is a C64 in every other bedroom'
    assert_includes out, 'download stillloading.d64 (c64)'
  end

  # The brochure of the recorded answer +name+ and its pages on the C64.
  def pages_of(name)
    read = BrochurePageModel.from_answer(BrochureFixtures.answer("brochure-#{name}"))
    [read, UI::Petscii::BrochurePages.new(Rubbs::Petscii::Screen.new(Rubbs::Test::Session.new(petscii: true)), read, UI::BrochureLook.of(read))]
  end

  def test_every_c64_page_fits_the_screen
    %w[still-loading impostor].each do |name|
      pages = pages_of(name).last

      [pages.cover, *pages.chapters.map { |lines| [pages.bar('1/9'), *lines] }].each do |lines|
        assert_operator lines.size, :<=, 23
        assert_empty(lines.map { |line| plain(line) }.select { |line| line.size > 39 })
      end
    end
  end

  def test_the_c64_cover_says_the_whole_sentence
    read, pages = pages_of('still-loading')

    assert_includes pages.cover.map { |line| plain(line).strip }.join(' ').squeeze(' '), read.intro.passages.first.text
  end

  def test_the_look_comes_from_the_site
    read, = pages_of('impostor')
    look  = UI::BrochureLook.of(read)

    assert_equal ['IMPOSTOR'], look.logo
    assert_equal 8, look.cover.size
    assert_equal 5, look.strip.size
  end

  def test_a_look_of_another_shape_is_left_out
    answer = { 'software' => 'a', 'title' => 'A', 'url' => 'u' }
    look   = {
      'type'     => 'look',
      'cover'    => [],
      'strip'    => [],
      'logo'     => ['A'],
      'gradient' => 'wwwww',
      'band'     => 'w',
      'accent'   => 'w'
    }
    read = ->(changes) { BrochurePageModel.from_answer(answer.merge('blocks' => [look.merge(changes)])).look }

    refute_nil read.call({})
    [{ 'gradient' => nil }, { 'gradient' => 'ww' }, { 'cover' => 'w' }, { 'strip' => [1] }, { 'logo' => [] }].each do |changes|
      assert_nil read.call(changes), changes.inspect
    end
  end

  def test_a_colour_the_board_does_not_know_gives_the_plain_look
    read, = pages_of('impostor')
    look  = UI::BrochureLook.of(read.with(look: read.look.with(strip: ['?' * 36])))

    assert_empty look.cover
  end

  def test_a_brochure_without_a_drawing_has_a_look
    read = BrochurePageModel.new(software: 'none', title: 'Árvíz “Tower”', version: '', url: '', sections: [], offers: [])
    face = UI::Petscii::BrochurePages.new(Rubbs::Petscii::Screen.new(Rubbs::Test::Session.new(petscii: true)), read, UI::BrochureLook.of(read))

    assert_includes face.cover.join, 'Arviz "Tower"'
  end

  def test_the_c64_tells_when_the_site_is_silent
    out = capture_io { @out = petscii('b', ' ', 'q', silent: true) } && @out

    assert_includes out.gsub(/\s+/, ' '), 'teletypegames.org did not answer'
  end

  def test_a_title_with_a_brochure_has_a_key_for_it
    out = petscii('1', '1', :enter, 'b', 'q', 'q', 'q', 'q', 'q')

    assert_includes out, 'more'
    assert_includes out, 'Norman is exactly where'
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
    assert_includes out, 'Download IMPOSTOR.PRG (C64'
  end
end
