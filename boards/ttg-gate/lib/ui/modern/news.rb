# frozen_string_literal: true

module UI
  module Modern
    # The News tab: the newest things of Teletype Games from the
    # SubspaceRelay (Herald::Story), a story a row with its day, kind and
    # title, the chosen one's summary under the list. The arrows choose (left
    # and right turn the tabs, PgUp and PgDn the pages), RETURN opens the
    # story's QR code (StoryPage), the letters open the other tabs, Q hangs
    # up.
    class News < Screen
      # The cells of the kind column.
      KIND = 9
      # Seconds the stories are kept before they are asked again.
      KEEP = 30
      # Where the stories come from.
      SOURCE = 'SubspaceRelay · teletypegames.org/news'

      key(:up) { @index = [@index - 1, 0].max }
      key(:down) { @index = (@index + 1).clamp(0, last) }
      key(:page_up) { @index = [@index - per_page, 0].max }
      key(:page_down) { @index = (@index + per_page).clamp(0, last) }
      key(:home) { @index = 0 }
      key(:end) { @index = last }
      key(:enter) { open }
      key(:tab, :right) { pages.switch }
      key(:left) { pages.switch(-1) }
      key('o', 'O') { pages.open_tab(:own) }
      key('d', 'D', 'g', 'G') { pages.open_tab(:discovery) }
      key('t', 'T') { pages.open_tab(:today) }
      key('w', 'W') { pages.open_tab(:wall) }
      key('f', 'F') { pages.open_tab(:feedback) }
      key('h', 'H') { pages.open_tab(:hunt) }
      key('p', 'P') { pages.trophy }
      key('a', 'A') { pages.profile }
      key(:escape, 'q', 'Q') { quit }

      # [source] answers the stories now (Herald::Story each, the newest
      #          first)
      def initialize(source)
        super()
        @source = source
        @index  = 0
      end

      def lines
        list  = stories
        lines = [*masthead(:news), title_line(list)]
        return lines.push('', "#{YELLOW}No news yet. Please call again later.#{RESET}") if list.empty?

        @index = @index.clamp(0, last)
        lines.push(rule, *page_rows(list))
        lines.fill('', lines.size...(rows - 8))
        lines.push(rule, *detail(list[@index]), hints)
      end

      private

      def stories
        now = Time.now.to_i
        if @made_at.nil? || now - @made_at >= KEEP
          @made_at = now
          @stories = @source.call
        end
        @stories
      rescue StandardError => e
        Rubbs.log('news', e)
        @stories || []
      end

      def last = [(@stories || []).size - 1, 0].max

      def per_page = [rows - masthead(:news).size - 10, 3].max

      def open
        story = (@stories || [])[@index]
        push(StoryPage.new(story)) if story
      end

      def title_line(list)
        left  = 'TELETYPE GAMES · NEWS'
        pages = [(list.size + per_page - 1) / per_page, 1].max
        right = "#{list.size} stories#{"  ·  page #{(@index / per_page) + 1}/#{pages}" if pages > 1}"
        "#{YELLOW}#{BOLD}#{left}#{RESET}#{' ' * [width - left.length - right.length, 1].max}#{DIM}#{right}#{RESET}"
      end

      def page_rows(list)
        first = @index / per_page * per_page
        list[first, per_page].each_with_index.map { |story, i| row(story, first + i == @index) }
      end

      # One story: its day, kind and title; the chosen one lit with QR at
      # its end.
      def row(story, lit)
        bg = lit ? SELECTED : ''
        day = story.time ? Time.at(story.time).utc.strftime('%b %d') : '      '
        title = fit(story.title, width - 6 - KIND - 12)
        "#{bg}#{DIM} #{day}  #{look.accent}#{fit(Herald.kind(story.kind), KIND)}#{RESET}#{bg} " \
          "#{lit ? BOLD : TEXT}#{title}#{RESET}#{bg} #{look.accent}#{(lit ? 'QR >' : '').ljust(4)} #{RESET}"
      end

      def detail(story)
        body = Rubbs::Modern::FrameBuffer.wrap_ansi(story.summary.to_s, width).first(3)
        lines = ["#{BOLD}#{fit(story.title, width).rstrip}#{RESET}", *body.map { |l| "#{TEXT}#{l}#{RESET}" }]
        lines.fill('', lines.size...4)
      end

      def hints
        "#{DIM}↑↓ choose  RETURN QR code  TAB tabs  T today  P trophies  A profile  Q hang up#{RESET}"
      end
    end

    # A story of the News tab on its own: the QR code of its address on the
    # left, for a phone; beside it the story's title and summary, under it
    # the whole address on a line. A code that does not fit leaves the words
    # alone. Any of Q, Esc or RETURN goes back to the list.
    class StoryPage < Screen
      # The lines the page takes besides the code: the top line, the rule,
      # the address with a line of air, and the hints.
      CHROME = 5
      # The least columns the words beside the code take.
      WORDS = 30

      key(:escape, :enter, :backspace, 'q', 'Q') { back }

      # [story] the Herald::Story
      def initialize(story)
        super()
        @story = story
      end

      def lines = [top_line, rule, *body.first(rows - 1 - CHROME), '', "#{look.accent}#{@story.url}#{RESET}", hints]

      private

      # The code on the left, the words beside it, line by line.
      def body
        code = qr_lines || []
        left = code.empty? ? 0 : Rubbs::Modern::FrameBuffer.visible_width(code.first) + 2
        words = words(width - left, code.empty?)
        (0...[code.size, words.size].max).map { |i| "#{pad(code[i].to_s, left)}#{words[i]}" }
      end

      def top_line
        left  = "NEWS › #{Herald.kind(@story.kind).upcase}"
        right = @story.time ? Time.at(@story.time).utc.strftime('%Y-%m-%d') : ''
        "#{look.accent}#{BOLD}#{left}#{RESET}#{' ' * [width - left.length - right.length, 1].max}#{DIM}#{right}#{RESET}"
      end

      def words(room, alone)
        wrap = ->(text) { Rubbs::Modern::FrameBuffer.wrap_ansi(text.to_s, room) }
        title = wrap.call(@story.title).first(4).map { |l| "#{BOLD}#{l}#{RESET}" }
        note  = alone ? ["#{YELLOW}Too long for a QR code here; the address is under this.#{RESET}", ''] : []
        ['', *title, '', *note, *wrap.call(@story.summary).first(8).map { |l| "#{TEXT}#{l}#{RESET}" }]
      end

      def pad(text, size) = text + (' ' * [size - Rubbs::Modern::FrameBuffer.visible_width(text), 0].max)

      def qr_lines
        room = { width: [width - WORDS, 0].max, height: rows - 1 - CHROME }
        [Rubbs::Common::Text::QR::QUIET, 1].each do |quiet|
          return Rubbs::Common::Text::QR.ansi(@story.url, **room, quiet: quiet)
        rescue Rubbs::Common::Text::QR::TooLong
          next
        end
        nil
      end

      def hints = "#{DIM}Scan the code with your phone  ·  RETURN or Q back#{RESET}"
    end
  end
end
