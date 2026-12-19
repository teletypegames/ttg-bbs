# frozen_string_literal: true

require 'test_helper'
require 'minitest/mock'

# The Fediverse door: the posts of a Mastodon server as plain text, listed and
# read on 80 and on 40 columns.
class FediverseTest < Minitest::Test
  # A Console stand-in: the lines written, the width, the caller's context.
  class Screen
    attr_reader :lines, :ctx, :cols

    def initialize(cols)
      @cols  = cols
      @lines = []
      @ctx   = {}
    end

    def puts(text = '', style: :text) = @lines << [text, style]
    def newline(_count = 1) = @lines << ['', :text]
    def text = @lines.map(&:first).join("\n")
  end

  # A MastodonRepository stand-in answering from a list.
  class Server
    attr_reader :asked

    def initialize(toots) = (@toots = toots; @asked = [])
    def host = 'mastodon.social'
    def studio = 'teletypegames@mastodon.social'

    def tag(name, limit:, max_id: nil)
      raise MastodonRepository::BadName, "##{name}" if name.include?('/')

      page(limit, max_id)
    end

    def account(acct, limit:, max_id: nil)
      @asked << acct
      page(limit, max_id)
    end

    private

    def page(limit, max_id)
      from = max_id ? @toots.index { |t| t.id == max_id } + 1 : 0
      @toots[from, limit] || []
    end
  end

  def toot(id, text: 'Hello', spoiler: '', media: 0)
    TootModel.new(
      id:      id.to_s,
      author:  'Élise',
      acct:    'elise@retro.social',
      at:      Time.now - 7200,
      spoiler: spoiler,
      text:    text,
      url:     "https://retro.social/@elise/#{id}",
      replies: 1,
      boosts:  2,
      likes:   3,
      media:   media
    )
  end

  def test_plain_text_of_a_post
    html = '<p>New <a href="https://x.org/a"><span class="invisible">https://</span><span class="ellipsis">x.org/a</span>' \
           '<span class="invisible">bc</span></a> &amp; more<br>line</p><p>two</p>'

    assert_equal "New x.org/a… & more\nline\n\ntwo", MastodonRepository.plain(html)
  end

  def test_an_entity_makes_no_control_character
    assert_equal 'x[2J bell', MastodonRepository.plain('<p>x&#27;[2J &#x9b;bell&#7;</p>')
  end

  def test_lists_a_hashtag_and_reads_more
    server = Server.new((1..7).map { |i| toot(i, text: "post #{i}") })
    screen = Screen.new(80)

    Fediverse.unknown(screen, '#c64', server)
    assert_includes screen.text, '1. Élise 2h'
    assert_includes screen.text, '@elise@retro.social'
    refute_includes screen.text, 'post 6'

    Fediverse.more(screen)
    assert_includes screen.text, '6. Élise'
    assert_includes screen.text, 'post 7'
  end

  def test_hides_a_content_warning_until_read
    server = Server.new([toot(1, text: 'the twist', spoiler: 'ending')])
    screen = Screen.new(80)

    Fediverse.show(screen) { |limit, max_id| server.account(server.studio, limit: limit, max_id: max_id) }
    assert_includes screen.text, 'CW: ending'
    refute_includes screen.text, 'the twist'

    Fediverse.read(screen, 1)
    assert_includes screen.text, 'the twist'
    assert_includes screen.text, '1 replies, 2 boosts, 3 likes'
  end

  def test_forty_columns_are_ascii_and_fit
    server = Server.new([toot(1, text: "Árvíztűrő tükörfúrógép — “a” 🚀 #{'x' * 60}", media: 2)])
    screen = Screen.new(40)

    Fediverse.unknown(screen, '@elise@retro.social', server)
    assert_equal ['elise@retro.social'], server.asked
    assert(screen.lines.all? { |line, _| line.length < 40 && line.ascii_only? })
    assert_includes screen.text, 'Arvizturo tukorfurogep - "a"'
    Fediverse.read(screen, 1)
    assert_includes screen.text, '[2 pictures]'
  end

  def test_tells_a_bad_name_and_an_unknown_number
    screen = Screen.new(80)
    Fediverse.unknown(screen, '#a/b', Server.new([]))
    assert_includes screen.text, 'No such thing here: #a/b'

    Fediverse.read(screen, 9)
    assert_includes screen.text, 'No such post in the list.'
  end

  def test_a_hashtag_with_accents_is_asked_for_encoded
    asked = nil
    HttpJson.stub(:get, ->(url, _params) { (asked = url) && [] }) do
      assert_empty MastodonRepository.new.tag('#árvíz', limit: 5)
    end
    assert_equal 'https://mastodon.social/api/v1/timelines/tag/%C3%A1rv%C3%ADz', asked
  end

  def test_an_answer_it_cannot_read_is_a_server_that_does_not_answer
    screen = Screen.new(80)
    Fediverse.show(screen) { |_limit, _max_id| raise JSON::ParserError, 'unexpected token' }
    assert_includes screen.text, 'The fediverse does not answer now.'
  end
end
