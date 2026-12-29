# frozen_string_literal: true

require 'test_helper'

class TitleModelTest < Minitest::Test
  def test_reads_the_description_of_a_version_2_line
    title = TitleModel.parse("GAME.PRG|1.0|4|0000000a|Game|Me|About it.|tool|GAME.PVW\n", BoardTest::DIRECTORY)

    assert_equal 'About it.', title.description
  end

  def test_reads_the_named_tags_of_a_version_3_line
    line = "ARIADNE.PRG|1.1.0|10561|3c0f5d2a|Thread of Ariadne|Teletype Games|Co-op labyrinth for two.||ARIADNE.PVW|ORIG AI/H\n"
    title = TitleModel.parse(line, BoardTest::DIRECTORY)

    assert_equal %w[ORIG AI/H], title.tags
    assert_equal 'ORIG AI/H', title.tag_line
    assert_equal 'Co-op labyrinth for two.', title.description
  end

  def test_has_no_tags_on_an_empty_field_or_an_older_line
    assert_empty TitleModel.parse("GAME.PRG|1.0|4|0000000a|Game|Me|About it.|tool|GAME.PVW|\n", BoardTest::DIRECTORY).tags
    assert_empty TitleModel.parse("GAME.PRG|1.0|4|0000000a|Game|Me|About it.|tool|GAME.PVW\n", BoardTest::DIRECTORY).tags
    assert_equal '', TitleModel.parse(BoardTest.line, BoardTest::DIRECTORY).tag_line
  end

  def test_drops_tags_that_are_no_abbreviation
    title = TitleModel.parse("GAME.PRG|1.0|4|0000000a|Game|Me|About.|||HAND TOOLONG ORIG HAND ÁÉ\n", BoardTest::DIRECTORY)

    assert_equal %w[HAND ORIG], title.tags
  end

  def test_parses_an_index_line
    title = TitleModel.parse(BoardTest.line, BoardTest::DIRECTORY)

    assert_equal 'GAME.PRG', title.file
    assert_equal 4, title.size
    assert_equal 'c64/GAME.PRG', title.key
    assert_equal 'GAME', title.disk_name
    assert_equal 'A game.', title.about
  end

  def test_skips_comments_and_broken_lines
    assert_nil TitleModel.parse("#SHELF 1\n", BoardTest::DIRECTORY)
    assert_nil TitleModel.parse("GAME.PRG|1.0|big|00000000|Game|Me|About\n", BoardTest::DIRECTORY)
    assert_nil TitleModel.parse("GAME.PRG|1.0|4\n", BoardTest::DIRECTORY)
  end

  def test_encodes_the_file_name_in_its_path
    title = TitleModel.parse(BoardTest.line(file: 'MY GAME?/../X.PRG'), BoardTest::DIRECTORY)

    assert_equal '/C64/MY%20GAME%3F%2F..%2FX.PRG', title.path
  end

  def test_a_disk_image_is_never_padded
    disk = TitleModel.parse(BoardTest.line(file: 'GAME.D64'), BoardTest::DIRECTORY)
    program = TitleModel.parse(BoardTest.line, BoardTest::DIRECTORY)

    assert_equal %i[zmodem xmodem], disk.protocols
    assert_includes program.protocols, :xmodem_1k
    assert_equal 'GAME.D64', disk.disk_name
    assert_equal '/C64/GAME.D64', disk.address
  end
end
