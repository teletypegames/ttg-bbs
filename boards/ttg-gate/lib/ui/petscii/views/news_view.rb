# frozen_string_literal: true

module UI
  module Petscii
    module Views
      # The News tab on a C64 (Herald::Story): a story a row, its day and
      # title, PER_PAGE a page; under a rule the lit one's kind, day and
      # summary. CRSR moves, + and - turn the pages, RETURN (or the story's
      # digit) opens its QR code and address (StoryView).
      class NewsView < Rubbs::Petscii::Kit::Picker
        # Stories a page.
        PER_PAGE = 13
        # The keys on the hint bar.
        HINT = [['CRSR', true], [' Move  ', false], ['RETURN', true], [' QR code  ', false]].freeze
        # The colour of each kind's word.
        KIND_COLORS = {
          'release'  => Canvas::LIGHT_GREEN,
          'software' => Canvas::GREEN,
          'post'     => Canvas::YELLOW,
          'article'  => Canvas::YELLOW,
          'artwork'  => Canvas::PURPLE,
          'track'    => Canvas::ORANGE,
          'video'    => Canvas::LIGHT_RED
        }.freeze
        # The cells of the day on a row.
        DAY = 5

        # [stories] the Herald::Story list, the newest first
        # [on_open] called with the story RETURN takes
        def initialize(stories, on_open:)
          super(stories, per_page: PER_PAGE)
          @on_open = on_open
        end

        def section = :news

        def hint = pages_count > 1 ? HINT + [['+/-', true], [' Page', false]] : HINT

        def take(story) = @on_open.call(story)

        # The colour of a story's +kind+.
        def self.color(kind) = KIND_COLORS.fetch(kind.to_s, Canvas::LIGHT_GREY)

        # A story's day, "12-11" (month and day), blank when unknown.
        def self.day(story) = story.time ? Time.at(story.time).utc.strftime('%m-%d') : ' ' * DAY

        def draw(canvas)
          Layout.band(canvas, 'TTG NEWS', [@items.size, page_mark].reject { |s| s.to_s.empty? }.join('  '), Canvas::LIGHT_BLUE)
          return empty(canvas) if @items.empty?

          on_page.each_with_index { |story, slot| row(canvas, Layout.row(2 + slot), story, slot == @index) }
          about(canvas, Layout.row(3 + PER_PAGE))
        end

        private

        def empty(canvas)
          canvas.text(Layout.row(2), 1, 'No news yet.', Canvas::YELLOW)
          canvas.text(Layout.row(3), 1, 'Please call again later.', Canvas::LIGHT_GREY)
        end

        def row(canvas, row, story, lit)
          title = Layout.plain(story.title)[0, Layout::EDGE - DAY - 2]
          if lit
            canvas.text(row, 0, " #{self.class.day(story)} #{title}".ljust(Layout::WIDTH), Canvas::CYAN, rvs: true)
          else
            Layout.runs(canvas, row, 1, [[self.class.day(story), self.class.color(story.kind)], [' ', nil], [title, Canvas::WHITE]])
          end
        end

        def about(canvas, top)
          Layout.rule(canvas, top)
          story = selected
          return unless story

          Layout.runs(canvas, top + 1, 1, [[Herald.kind(story.kind), self.class.color(story.kind)],
                                           ["  #{Time.at(story.time).utc.strftime('%-d %b %Y') if story.time}", Canvas::GREY]])
          Layout.wrap(story.summary.to_s, Layout::EDGE - 1, 3).each_with_index do |line, i|
            canvas.text(top + 2 + i, 1, line, Canvas::LIGHT_GREY)
          end
        end
      end

      # One story on a C64: the QR code of its address on the left, for a
      # phone; on the right its kind, day, title, and the whole address in
      # letters, since a C64 code is small and a phone may not read it. A
      # code that does not fit leaves the address alone, across the screen.
      # ← or RUN/STOP goes back to the list.
      class StoryView < Rubbs::Petscii::Kit::View
        # The keys on the hint bar.
        HINT = [['Scan with your phone  ', false], ['←', true], [' Back', false]].freeze
        # The most cells the code may take on a side.
        CODE = 20
        # The column of the right side.
        RIGHT = CODE + 1
        # PETSCII has no underscore; its look-alike.
        UNDERSCORE = '▁'

        key(:enter) { back }

        # [story] the Herald::Story
        def initialize(story)
          super()
          @story = story
        end

        # The Herald::Story shown.
        attr_reader :story

        def section = :news

        def hint = HINT

        def draw(canvas)
          Layout.band(canvas, Herald.kind(@story.kind).upcase, NewsView.day(@story).strip, NewsView.color(@story.kind))
          size = Layout.qr(canvas, Layout.row(1), 0, @story.url, rows: CODE, cols: CODE)
          size ? beside(canvas, RIGHT) : alone(canvas)
        end

        # The address in the letters of the C64, broken into lines of
        # +width+.
        def address_lines(width)
          @story.url.split('_', -1).map { |part| Layout.plain(part) }.join(UNDERSCORE).scan(/.{1,#{width}}/)
        end

        private

        def beside(canvas, col)
          width = Layout::EDGE - col
          title = Layout.wrap(@story.title, width, 6)
          title.each_with_index { |l, i| canvas.text(Layout.row(1 + i), col, l, Canvas::WHITE) }
          top = 2 + title.size
          canvas.text(Layout.row(top), col, 'Open:', Canvas::GREY)
          address_lines(width).first(Layout::ROWS - top - 1).each_with_index do |l, i|
            canvas.text(Layout.row(top + 1 + i), col, l, Canvas::CYAN)
          end
        end

        def alone(canvas)
          width = Layout::EDGE - 1
          title = Layout.wrap(@story.title, width, 3)
          title.each_with_index { |l, i| canvas.text(Layout.row(2 + i), 1, l, Canvas::WHITE) }
          top = 3 + title.size
          canvas.text(Layout.row(top), 1, 'Too long for a QR code here. Open:', Canvas::YELLOW)
          address_lines(width).first(Layout::ROWS - top - 1).each_with_index do |l, i|
            canvas.text(Layout.row(top + 1 + i), 1, l, Canvas::CYAN)
          end
        end
      end
    end
  end
end
