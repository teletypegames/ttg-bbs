# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../lib/ui/petscii'

# The News tab: the SubspaceRelay's stories (a fake feed, no request leaves
# the test) through the Herald's cache, the list and a story's QR code on
# both faces; on a C64 the whole address beside the code.
class NewsTest < Minitest::Test
  Canvas = Rubbs::Petscii::Canvas

  URL = 'https://teletypegames.org/catalog/warp-junction'
  FEED = {
    'version' => 'https://jsonfeed.org/version/1.1',
    'items'   => [
      {
        'title'          => 'Warp Junction 1.0.2',
        'url'            => URL,
        'summary'        => "A hyperspace\ntraffic control game.",
        'date_published' => '2026-12-12T00:28:04Z',
        '_relay'         => { 'kind' => 'release' }
      },
      {
        'title'          => 'Hello from the blog',
        'url'            => 'https://teletypegames.org/blog/hello_world',
        'content_text'   => 'Our first post.',
        'date_published' => 'soon',
        '_relay'         => { 'kind' => 'post' }
      },
      { 'title' => '', 'url' => 'https://teletypegames.org/x' },
      { 'title' => 'No address', 'url' => 'javascript:alert(1)' },
      { 'title' => 'A trap', 'url' => "https://example.org/\e[2J\e]0;owned\a" },
      { 'title' => 'A C1 trap', 'url' => "https://example.org/\u009b2J" }
    ]
  }.freeze

  # The source with the feed at hand.
  class Source < Herald::Sources::News
    def get_json(url)
      raise "wrong address: #{url}" unless url == 'https://example.org/all.json'

      FEED
    end
  end

  NOW = Time.utc(2026, 12, 12, 12)

  def service
    Rubbs::Test.database(HERALD_MIGRATIONS, name: :herald)
    store = Herald::Store.new
    service = Herald::Service.new(store: store, sources: [Source.new(url: 'https://example.org/all.json')])
    service.refresh(NOW)
    service
  end

  def stories = service.stories(at: NOW)

  def test_the_source_keeps_the_stories_with_a_title_and_an_address
    payload = Source.new(url: 'https://example.org/all.json').fetch(NOW)['stories']
    assert_equal 2, payload.size
    assert_equal(
      {
        'title'   => 'Warp Junction 1.0.2',
        'url'     => URL,
        'kind'    => 'release',
        'time'    => Time.utc(2026, 12, 12, 0, 28, 4).to_i,
        'summary' => 'A hyperspace traffic control game.'
      },
      payload.first
    )
    assert_nil payload.last['time']
    assert_equal 'Our first post.', payload.last['summary']
  end

  def test_the_stories_come_from_the_cache_and_go_stale
    s = service
    assert_equal ['Warp Junction 1.0.2', 'Hello from the blog'], s.stories(at: NOW).map(&:title)
    assert_empty s.stories(at: NOW + (8 * 86_400))
  end

  def test_the_kinds_have_words
    assert_equal 'Release', Herald.kind('release')
    assert_equal 'News', Herald.kind('podcast')
  end

  def c64(view)
    canvas = Canvas.new(charset: :lower)
    view.draw(canvas)
    canvas
  end

  def test_the_c64_list
    opened = []
    view = UI::Petscii::Views::NewsView.new(stories, on_open: ->(s) { opened << s })
    text = c64(view).to_s.lines.map(&:chomp)
    assert text[3].start_with?(' TTG NEWS')
    assert_equal ' 12-12 Warp Junction 1.0.2', text[5].rstrip
    assert_equal '       Hello from the blog', text[6].rstrip
    assert_equal ' Release  12 Dec 2026', text[20]
    assert_equal ' A hyperspace traffic control game.', text[21]
    view.move(1)
    view.take(view.selected)
    assert_equal ['Hello from the blog'], opened.map(&:title)
  end

  def test_the_c64_list_without_news
    assert_includes c64(UI::Petscii::Views::NewsView.new([], on_open: ->(_) {})).to_s, 'No news yet.'
  end

  def test_the_c64_story_has_the_code_and_the_whole_address
    canvas = c64(UI::Petscii::Views::StoryView.new(stories.first))
    text = canvas.to_s.lines.map(&:chomp)
    assert text[3].start_with?(' RELEASE')
    assert_equal 'Warp Junction', text[4][21..].rstrip
    assert_equal 'Open:', text[7][21..].rstrip
    assert_equal URL, (8..10).map { |r| text[r][21..].rstrip }.join
    assert_equal URL, decode(canvas)
    assert(text.all? { |l| l.length < 40 })
  end

  def test_the_c64_address_shows_an_underscore_by_its_look_alike
    view = UI::Petscii::Views::StoryView.new(stories.last)
    assert_equal 'https://teletypegames.org/blog/hello▁world', view.address_lines(80).join
    assert_equal 'https://teletypegames.org/blog/hello_world', decode(c64(view))
  end

  def test_a_c64_address_too_long_for_a_code_stands_alone
    story = Herald::Story.new('Long', "#{URL}/#{'x' * 200}", 'post', nil, '')
    text = c64(UI::Petscii::Views::StoryView.new(story)).to_s
    assert_includes text, 'Too long for a QR code here. Open:'
    assert_includes text, 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'
  end

  def gate
    @line = Rubbs::Test::Session.new(keys: [], petscii: true)
    list = stories
    UI::Petscii::Gate.new(@line, boards: [], browse: nil, dials: nil, news: -> { list }).tap(&:start)
  end

  def shown = @line.writes.each_with_object([Canvas.new]) { |w, all| all << all.last.dup.feed(w) }.last

  def test_e_opens_the_news_and_return_a_story
    g = gate
    g.press('e')
    assert_equal :news, g.tab
    assert_includes shown.to_s, 'Warp Junction 1.0.2'
    assert_includes shown.to_s, 'RETURN QR code'
    g.press(:enter)
    assert_kind_of UI::Petscii::Views::StoryView, g.view
    assert_includes shown.to_s, 'Open:'
    g.press(:enter)
    assert_kind_of UI::Petscii::Views::NewsView, g.view
  end

  def test_the_modern_tab_and_a_story
    list = stories
    line = Rubbs::Test::Session.new(keys: ['n', :enter, :enter, 'q'])
    bbs = Struct.new(:directory, :browse, :dials, :accounts) { define_method(:news) { list } }
    boards = BoardRepository.new(File.join(Herald::ROOT, 'config/boards.yml'), host: 'localhost', public_host: 'example.org').all
    assert_nil UI::Modern::Gate.new(line, bbs.new(DirectoryService.new(Struct.new(:all).new(boards)), nil, nil, nil)).run
    out = line.output
    assert_includes out, 'TELETYPE GAMES · NEWS'
    assert_includes out, 'Release'
    assert_includes out, 'Warp Junction 1.0.2'
    assert_includes out, 'NEWS › RELEASE'
    refute_includes out, 'DISCOVERY › NEWS'
    refute_includes out, 'Too long for a QR code'
    assert_includes out, URL
    assert_includes out, '▀'
  end

  private

  # The address the QR code on +canvas+ (from the content's second row,
  # the first column) reads, by its quadrant cells.
  def decode(canvas)
    top  = Rubbs::Petscii::Kit::Layout.row(1)
    side = UI::Petscii::Views::StoryView::CODE
    rows = (0...side).map { |r| (0...side).map { |c| light_bits(canvas.cell(top + r, c)) }.take_while(&:itself) }
    grid = rows.reject(&:empty?).flat_map do |bits|
      [bits.flat_map { |b| [b & 8, b & 4] }, bits.flat_map { |b| [b & 2, b & 1] }].map { |r| r.map(&:zero?) }
    end
    qr_text(grid)
  end

  # The light modules of a quadrant +cell+ (8, 4, 2, 1 as in QR::QUADRANTS),
  # or +nil+ for a cell that is not a quadrant.
  def light_bits(cell)
    glyph = Rubbs::Common::Text::QR::QUADRANTS.find { |_, ch| Canvas.code(ch, :lower).first == cell.code }
    return unless glyph

    bits, ch = glyph
    cell.rvs ^ Canvas.code(ch, :lower).last ? Rubbs::Common::Text::QR::FULL ^ bits : bits
  end

  def qr_text(grid)
    skip 'python3 with OpenCV is not here' unless system('python3 -c "import cv2" 2>/dev/null')

    pgm = grid.flat_map { |row| Array.new(8) { row.flat_map { |dark| Array.new(8, dark ? 0 : 255) } } }
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'code.pgm')
      File.binwrite(path, "P5 #{pgm.first.size} #{pgm.size} 255\n#{pgm.flatten.pack('C*')}")
      `python3 -c "import cv2,sys; print(cv2.QRCodeDetector().detectAndDecode(cv2.imread(sys.argv[1], 0))[0])" #{path}`.strip
    end
  end
end
