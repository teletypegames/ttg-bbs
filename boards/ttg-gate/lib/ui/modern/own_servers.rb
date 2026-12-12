# frozen_string_literal: true

module UI
  module Modern
    # The dialing menu of our own boards on an ANSI terminal, after the list
    # of bbsweb: the logo and the chooser, one row a board with its colour
    # bar, and under the list the chosen board's description. The arrows
    # choose, RETURN or the board's number dials, TAB turns to Global
    # Discovery and on to Today and the profile (left back), T opens Today, P opens the caller's
    # profile (their account; SysOp in it for a sysop), Q or Esc hangs up.
    class OwnServers < Screen
      NAME = 18

      key(:up)   { @index = (@index - 1) % boards.size }
      key(:down) { @index = (@index + 1) % boards.size }
      key(:enter) { dial(boards[@index]) }
      key(:tab, :right, 'g', 'G') { pages.switch }
      key(:left) { pages.switch(-1) }
      key(:escape, 'q', 'Q') { quit }
      key('p', 'P') { pages.trophy }
      key('a', 'A') { pages.profile }
      key('w', 'W') { pages.open_tab(:wall) }
      key('f', 'F') { pages.open_tab(:feedback) }
      key('t', 'T') { pages.open_tab(:today) }
      key('n', 'N') { pages.open_tab(:news) }
      key('h', 'H') { pages.open_tab(:hunt) }
      key(/\A[1-9]\z/) do |k|
        board = boards[k.to_i - 1]
        next unless board

        @index = k.to_i - 1
        dial(board)
      end

      # Seconds the line of the day is kept before it is made again.
      KEEP = 60

      # [boards] our boards (BoardModel), or what answers them: asked again
      #          on every screen, so a board of a role shows once the caller
      #          signs in with it
      # [today]  answers the Today page (a Herald::Edition) for the line of
      #          the day over the list, or +nil+
      def initialize(boards, today: nil)
        super()
        @source = boards.respond_to?(:call) ? boards : -> { boards }
        @today  = today
        @index = 0
      end

      # The boards the caller sees now, the lit place kept within them.
      def boards
        list = @source.call
        @index = @index.clamp(0, [list.size - 1, 0].max)
        list
      end

      def lines
        list  = boards
        lines = [*masthead(:own), today_line]
        lines.concat(list.each_with_index.map { |b, i| row(b, i) })
        room = rows - 1 - lines.size - 5
        lines.push('', rule, *detail(list[@index], room.clamp(0, 4)), '', hints(list.size))
      end

      private

      def dial(board) = hand_over { UI.dial(session, board) }

      # The day in one line (Herald::Edition#summary), and T for the rest.
      def today_line
        summary = day_summary
        return '' unless summary

        "#{DIM}#{fit(summary, width - 10).rstrip}  #{YELLOW}T#{DIM} today#{RESET}"
      end

      def day_summary
        now = Time.now.to_i
        if @summary_at.nil? || now - @summary_at >= KEEP
          @summary_at = now
          @summary    = @today&.call&.summary
        end
        @summary
      rescue StandardError => e
        Rubbs.log('today', e)
        nil
      end

      # One board: its colour bar, number, name, tags and address; the
      # chosen one on a lit background with DIAL at its end.
      def row(board, index)
        color   = Colors.ansi256(board.rgb)
        lit     = index == @index ? SELECTED : ''
        address = "  #{width >= 90 || board.local? ? board.address : board.port}"
        "#{color}▌#{RESET}#{lit} #{DIM}#{format('%2d', index + 1)}  #{color}#{BOLD}#{fit(board.name, NAME)}#{RESET}#{lit}  " \
          "#{DIM}#{fit(board.tags.join(' · '), tags_width(address))}#{address}  " \
          "#{color}#{(lit.empty? ? '' : 'DIAL >').ljust(6)} #{RESET}"
      end

      # The columns left for a row's tags beside its +address+.
      def tags_width(address) = width - (1 + 1 + 2 + 2 + NAME + 2) - address.length - (2 + 6 + 1)

      def detail(board, lines)
        color = Colors.ansi256(board.rgb)
        body  = Rubbs::Modern::FrameBuffer.wrap_ansi(board.summary, width).first(lines)
        ["#{color}#{BOLD}#{board.name}#{RESET}  #{DIM}#{board.address}#{RESET}", *body.map { |l| "#{TEXT}#{l}#{RESET}" }]
      end

      def hints(count)
        "#{DIM}↑↓ choose  RETURN or 1-#{count} dial  TAB Discovery  T today  N news  " \
          "H hunt  W wall  F feedback  P trophies  A profile  Q hang up#{RESET}"
      end
    end
  end
end
