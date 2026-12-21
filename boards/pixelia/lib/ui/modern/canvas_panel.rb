# frozen_string_literal: true

module UI
  module Modern
    # The drawing of a CanvasWidget: the picture, and the side panel with
    # the ink, the screen's settings, the swatches, the 256 characters and
    # the tools to click (kept in @hits), the place of the cursor and the
    # last word.
    module CanvasPanel
      COLS = PetsciiModel::COLS
      GRID = 16
      TOOLS = %i[draw line box fill pick].freeze
      # The tools column beside the characters: label and what a click does.
      SIDE = [
        ['Draw', :draw], ['Line', :line], ['Box', :box], ['Fill', :fill], ['Pick', :pick], nil,
        ['Rvs', :toggle_reverse], ['Gly', :toggle_glyphs], nil,
        ['Undo', :undo], ['Redo', :redo], ['Save', :save]
      ].freeze

      private

      def draw_canvas(frame, snapshot)
        view_rows.times do |row|
          y = @top + row
          COLS.times do |x|
            char, fg, bg = ArtLines.petscii_cell(snapshot, x, y)
            sgr = ArtLines.canvas_sgr(fg, bg)
            sgr = "#{sgr}\e[7m" if (x == @x && y == @y) || @anchor == [x, y]
            frame.move(bounds.x + x, bounds.y + row)
            frame.write(char, sgr: sgr)
          end
        end
      end

      def draw_panel(frame, snapshot)
        @row = 0
        @px  = bounds.x + COLS + 1
        @pw  = bounds.width - COLS - 1
        screen_line(frame, snapshot)
        2.times { |r| swatches(frame, r * 8) }
        grid(frame, snapshot)
        if @message then text_line(frame, [[@message, :accent]])
        else text_line(frame, [[format('x %<x>02d  y %<y>02d  ', x: @x, y: @y), :text], ["#{@canvas.painters} here", :accent]])
        end
        text_line(frame, [[hint, :text_dim]])
      end

      def hint
        return 'Enter or release: draw' if @anchor
        return GlyphKeys.legend(12).first if @glyphs

        '^L line ^B box ^F fill'
      end

      # The ink, the background, the border and the character set; a click
      # sets the background or the border to the ink and switches the set.
      def screen_line(frame, snapshot)
        return unless room?

        setting_swatch(frame, @px, 'In', @ink) { nil }
        setting_swatch(frame, @px + 6, 'Bg', snapshot.background) { background_to_ink }
        setting_swatch(frame, @px + 12, 'Bd', snapshot.border) { border_to_ink }
        set = snapshot.charset == :upper ? 'Upper' : 'Lower'
        put(frame, @px + 18, set, style(:accent))
        @hits << [@px + 18, bounds.y + @row, set.length, -> { switch_charset }]
        @row += 1
      end

      def setting_swatch(frame, x, label, color, &action)
        put(frame, x, "#{label} ", style(:text))
        put(frame, x + 3, '██', ArtLines.canvas_sgr(color, 0))
        @hits << [x, bounds.y + @row, 5, action]
      end

      def put(frame, x, text, sgr)
        frame.move(x, bounds.y + @row)
        frame.write(text, sgr: sgr)
      end

      def resolve(sgr) = sgr.is_a?(Symbol) ? style(sgr) : sgr

      def room? = @row < bounds.height

      def text_line(frame, runs)
        return unless room?

        x = @px
        runs.each do |text, sgr|
          text = text[0, [@pw - (x - @px), 0].max]
          put(frame, x, text, resolve(sgr))
          x += text.length
        end
        @row += 1
      end

      def swatches(frame, from)
        return unless room?

        8.times do |i|
          index = from + i
          x     = @px + (i * 3)
          label = index == @ink ? '▐▌' : '  '
          put(frame, x, label, "\e[0;38;5;#{index == 1 ? 16 : 231};48;5;#{ColorModel[index].xterm}m")
          @hits << [x, bounds.y + @row, 2, -> { @ink = index }]
        end
        @row += 1
      end

      # The 256 characters in rows of 16, in the ink on the background, the
      # brush inverted; the tools beside them.
      def grid(frame, snapshot)
        ink = grid_ink(snapshot.background)
        GRID.times do |row|
          break unless room?

          GRID.times { |column| character(frame, snapshot, (row * GRID) + column, ink) }
          side(frame, SIDE[row])
          @row += 1
        end
      end

      # The ink, or white (black on white) when it is the background.
      def grid_ink(background)
        return @ink unless @ink == background

        background == 1 ? 0 : 1
      end

      def character(frame, snapshot, code, ink)
        x = @px + (code % GRID)
        char = PetsciiGlyphModel.look(code, snapshot.charset)
        fg, bg = code >= PetsciiModel::REVERSE ? [snapshot.background, ink] : [ink, snapshot.background]
        sgr = ArtLines.canvas_sgr(fg, bg)
        put(frame, x, char, code == @brush ? "#{sgr}\e[7m" : sgr)
        @hits << [x, bounds.y + @row, 1, -> { choose_brush(code) }]
      end

      def side(frame, item)
        return unless item

        label, name = item
        x = @px + GRID + 2
        current = name == @tool || (name == :toggle_reverse && @reverse) || (name == :toggle_glyphs && @glyphs)
        put(frame, x, label, style(current ? :accent : :text))
        action = TOOLS.include?(name) ? -> { choose_tool(name) } : -> { send(name) }
        @hits << [x, bounds.y + @row, label.length, action]
      end
    end
  end
end
