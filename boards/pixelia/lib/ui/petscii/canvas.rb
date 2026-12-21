# frozen_string_literal: true

module UI
  class Petscii < Rubbs::Petscii::Face
    # The shared canvas on a C64, in the canvas' own character set. The
    # cursor keys move; a key paints by the mode F6 steps through: text (the
    # key's own character), glyphs (the letters paint graphics, GlyphKeys)
    # and brush (any key paints the brush, the character chosen from all
    # 256). DEL rubs out the cell on the left; F3 and F4 step the ink, F5
    # turns reverse on and off. RETURN (or RUN/STOP, ←) opens the command
    # line on the status row, two pages of it: the characters, line, box,
    # fill, pick, undo, redo; the ink, reverse, the mode, the screen
    # (background, border, character set), save to the Exhibition, help,
    # quit. A line or a box takes the cursor as its first corner; move, then
    # RETURN draws it and RUN/STOP lets it go. F1 and F7 stay free:
    # UltimateTerm keeps them.
    #
    # What others paint shows up after every key and every POLL seconds,
    # only the cells that changed.
    class Canvas
      POLL = 3
      STATUS_ROOM = 36
      HEX   = '0123456789abcdef'
      MODES = %i[text glyphs brush].freeze
      MODE_WORDS = { text: ' txt', glyphs: ' gfx', brush: ' brs' }.freeze
      PAGES = [
        [['c', 'hars'], [' l', 'ine'], [' b', 'ox'], [' f', 'ill'], [' p', 'ick'], [' u', 'ndo'], [' y', ':redo']],
        [['i', 'nk'], [' v', ':rvs'], [' g', ':mod'], [' x', ':scr'], [' s', 'ave'], [' h', 'elp'], [' q', 'uit']]
      ].freeze
      COMMANDS = {
        'c' => :choose_character,
        'l' => :line,
        'b' => :box,
        'f' => :fill,
        'p' => :pick,
        'u' => :undo,
        'y' => :redo,
        'i' => :pick_ink,
        'v' => :toggle_reverse,
        'g' => :next_mode,
        'x' => :screen,
        's' => :save,
        'h' => :help
      }.freeze

      HELP = [
        " #{WH}One canvas, everyone paints on it.#{LG} 40×25, the C64's own screen and all its 256 characters: a " \
        'modern terminal sees it too.', '',
        " #{YE}crsr#{LG} move  #{YE}home#{LG} top left  #{YE}del#{LG} rubs out",
        " #{YE}f3/f4#{LG} ink  #{YE}f5#{LG} reverse  #{YE}f6#{LG} mode: txt gfx brs",
        " #{YE}return#{LG} commands, two pages:",
        "  #{CY}c#{LG} the 256 characters: the brush",
        "  #{CY}l b#{LG} line, box: move, #{YE}return#{LG} draws",
        "  #{CY}f p#{LG} fill, pick  #{CY}u y#{LG} undo, redo",
        "  #{CY}x#{LG} screen: background, border, set", '',
        " #{WH}txt#{LG} a key paints itself, #{WH}brs#{LG} any key the brush, #{WH}gfx#{LG} the letters paint graphics:",
        *GlyphKeys.legend(6).map { |l| "  #{CY}#{l}#{LG}" }, '',
        " #{GR}A terminal cannot show the C64's background colour: a cell on another one is drawn the nearest way.#{LG}"
      ].freeze

      # The canvas for the caller of +face+ (the UI::Petscii of the call).
      def initialize(face)
        @face       = face
        @canvas     = face.canvas
        @exhibition = face.exhibition
        @who        = face.session.session_id
        @caller     = face.caller_key
        @view       = CanvasView.new(face.session)
        @x          = 0
        @y          = 0
        @ink        = 1
        @rvs        = false
        @mode       = :text
        @brush      = 0xa0
        @anchor     = nil
        @message    = nil
      end

      def run
        @canvas.touch(@who)
        refresh
        loop do
          key = @face.key(timeout: POLL)
          @message = nil unless key == :idle
          return if handle(key) == :quit

          refresh
        end
      ensure
        @canvas.leave(@who)
        @view.release!
      end

      private

      # Does what the key +key+ asks; :quit leaves the canvas.
      def handle(key)
        case key
        when :up, :down, :left, :right, :home then move(key)
        when :backspace then rub_out
        when :f3 then @ink = (@ink + 1) % ColorModel.count
        when :f4 then @ink = (@ink - 1) % ColorModel.count
        when :f5 then toggle_reverse
        when :f6 then next_mode
        when :enter, :escape then @anchor ? corner(key) : command
        when String then paint(key)
        end
      end

      def refresh
        @canvas.touch(@who)
        @view.show(@canvas.snapshot, ink: @ink, brush: @brush, runs: @message || status_runs, x: @x, y: @y)
      end

      def status_runs
        return [[" #{@anchor_tool}: move, return", 7], [' stop: no', 15]] if @anchor

        [[@rvs ? ' rvs' : ' ink', 15], [MODE_WORDS[@mode], @mode == :text ? 15 : 7],
         [" #{@canvas.painters} here", 3], ['  return: menu', 11]]
      end

      def move(key)
        case key
        when :up    then @y -= 1
        when :down  then @y += 1
        when :left  then @x -= 1
        when :right then @x += 1
        when :home  then @x = @y = 0
        end
        @x = @x.clamp(0, PetsciiModel::COLS - 1)
        @y = @y.clamp(0, PetsciiModel::ROWS - 1)
        @view.follow?(@y)
        nil
      end

      def paint(key)
        result = case @mode
                 when :brush then @canvas.paint(@who, @x, @y, @brush, @ink)
                 when :glyphs then @canvas.type(@who, @x, @y, GlyphKeys.glyph(key), @ink, reverse: @rvs)
                 else @canvas.type(@who, @x, @y, key, @ink, reverse: @rvs)
                 end
        result == :ok ? (@x = [@x + 1, PetsciiModel::COLS - 1].min) : answer(result)
      end

      def rub_out
        @x -= 1 if @x.positive?
        answer(@canvas.erase(@who, @x, @y))
      end

      # Shows the words of a CanvasService answer +result+ (+soon+ is what
      # its :too_soon means), +done+ for :ok.
      def answer(result, done = nil, soon: :shape_soon)
        result = soon if result == :too_soon
        text = result == :ok ? done : Wording::CANVAS[result]
        @message = [[" #{text.downcase}"[0, STATUS_ROOM], result == :ok ? 13 : 10]] if text
        nil
      end

      def toggle_reverse
        @rvs = !@rvs
        @brush ^= PetsciiModel::REVERSE
      end

      def next_mode = (@mode = MODES[(MODES.index(@mode) + 1) % MODES.size])

      # The command line on the status row, page by page; RETURN turns the
      # page. :quit leaves the canvas.
      def command
        PAGES.each do |page|
          @view.show(@canvas.snapshot, ink: @ink, brush: @brush, runs: page.flat_map { |k, w| [[k, 7], [w, 15]] }, x: @x, y: @y)
          key = @face.key
          next if key == :enter
          return :quit if %w[q Q].include?(key)

          name = key.is_a?(String) && COMMANDS[key.downcase]
          send(name) if name
          return nil
        end
        nil
      end

      def line = anchor(:line)

      def box = anchor(:box)

      def anchor(tool)
        @anchor = [@x, @y]
        @anchor_tool = tool
      end

      # RETURN draws the line or box from the anchor to the cursor; RUN/STOP
      # lets it go.
      def corner(key)
        from = @anchor
        @anchor = nil
        answer(@canvas.public_send(@anchor_tool, @who, from, [@x, @y], @brush, @ink)) if key == :enter
      end

      def fill = answer(@canvas.fill(@who, @x, @y, @brush, @ink))

      def pick
        @brush, @ink = @canvas.pick(@x, @y)
        @rvs = @brush >= PetsciiModel::REVERSE
        @mode = :brush
      end

      def undo = answer(@canvas.undo(@who), 'undone', soon: :nothing)

      def redo = answer(@canvas.redo(@who), 'redone', soon: :nothing)

      def pick_ink
        index = ask_colour(' ink ')
        @ink = index if index
      end

      # Asks for one of the sixteen colours on the status row: its index, or
      # nil.
      def ask_colour(prompt)
        swatches = HEX.chars.each_with_index.map { |c, i| i.zero? ? [c, 11] : [c, i, true] }
        @view.show(@canvas.snapshot, ink: @ink, brush: @brush, runs: [[prompt, 15], *swatches, [' ?', 15]], x: @x, y: @y)
        key = @face.key
        key.is_a?(String) ? HEX.index(key.downcase) : nil
      end

      # The screen: the background or the border to the ink, or the other
      # character set.
      def screen
        runs = [[' k', 7], [':background ', 15], ['o', 7], [':border ', 15], ['t', 7], [':set', 15]]
        @view.show(@canvas.snapshot, ink: @ink, brush: @brush, runs: runs, x: @x, y: @y)
        what = case @face.key
               when 'k', 'K' then { background: @ink }
               when 'o', 'O' then { border: @ink }
               when 't', 'T' then { charset: @canvas.snapshot.charset == :upper ? :lower : :upper }
               end
        answer(@canvas.set(@who, **what), nil, soon: :setting_soon) if what
      end

      def choose_character
        code = CharacterPicker.new(@face, @canvas.snapshot.charset, @ink.zero? ? 1 : @ink, @brush).run
        @view.forget!
        return unless code

        @brush = code
        @rvs = code >= PetsciiModel::REVERSE
        @mode = :brush
      end

      def help
        @view.release!
        @face.page('THE CANVAS', HELP)
        @view.forget!
      end

      def save
        @view.release!
        @face.title('SAVE TO THE EXHIBITION')
        return account_first unless @face.session.identity.signed_in?

        wait = @exhibition.wait(@caller)
        wait.positive? ? @face.alert(Wording.wait(wait)) : ask_and_save
        @view.forget!
      end

      def account_first
        @face.alert(Wording::ACCOUNT)
        @view.forget!
      end

      def ask_and_save
        @face.puts
        @face.say('The canvas as it is now goes on the exhibition under a title and your name.', color: GR)
        @face.puts
        title = Rubbs::Common::Screens::Field.ask(@face.session, " #{WH}title#{LG}  ", max: ExhibitionService::MAX_TITLE)
        return unless title

        @face.puts
        @face.say(Wording.result(@exhibition.save(@caller, title: title, handle: @face.session.identity.name.to_s)), color: WH)
        @face.pause
      end
    end

    # All 256 characters of a set on one C64 screen, 16 by 16, in the ink:
    # the cursor keys move, RETURN takes the character, RUN/STOP none.
    class CharacterPicker
      C    = Rubbs::Petscii::Canvas
      GRID = 16
      TOP  = 4
      LEFT = 12

      def initialize(face, charset, ink, code)
        @face    = face
        @charset = charset
        @ink     = ink
        @code    = code
      end

      # The screen code chosen, or nil.
      def run
        screen = draw
        @face.session.write_raw(screen.frame + screen.cursor(*place))
        loop do
          case (key = @face.key)
          when :enter then return @code
          when :escape then return nil
          when :up, :down, :left, :right then step(key)
          end
          @face.session.write_raw(screen.cursor(*place))
        end
      end

      private

      def draw
        screen = C.new(charset: @charset)
        screen.text(1, 9, 'the 256 characters', :white)
        screen.text(2, 6, 'crsr: move  return: take it', :grey)
        (GRID * GRID).times do |code|
          screen.put(
            TOP + (code / GRID),
            LEFT + (code % GRID),
            PetsciiModel.petscii(code),
            WorkScreen.ink(@ink),
            rvs: code >= PetsciiModel::REVERSE
          )
        end
        screen.text(TOP + GRID + 1, 7, 'the lower half is reversed', :grey)
        screen
      end

      def place = [TOP + (@code / GRID), LEFT + (@code % GRID)]

      def step(key)
        row, column = @code.divmod(GRID)
        case key
        when :up then row = (row - 1) % GRID
        when :down then row = (row + 1) % GRID
        when :left then column = (column - 1) % GRID
        when :right then column = (column + 1) % GRID
        end
        @code = (row * GRID) + column
      end
    end
  end
end
