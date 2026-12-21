# frozen_string_literal: true

require_relative '../glyph_keys'
require_relative 'canvas_panel'

module UI
  module Modern
    # The shared canvas in a window: the 40×25 C64 screen on the left
    # (scrolled when the window is lower than 25 rows), a side panel on the
    # right with the ink, the screen's background, border and character set,
    # the sixteen colours, all 256 characters and the tools to click, the
    # cursor's place and who else is painting.
    #
    # Keys: the arrows move; a typed character paints itself (in glyph mode
    # the letters paint graphics, see GlyphKeys); Enter uses the tool at the
    # cursor (Draw paints the brush and moves on, Line and Box take the
    # first Enter as a corner and the second draws, Fill floods, Pick takes
    # the cell's character and colour); Backspace and Delete rub out; F7 and
    # F8 step the ink, F9 or Ctrl-R reverse, Insert or Ctrl-G glyph mode;
    # Ctrl-D, Ctrl-L, Ctrl-B, Ctrl-F and Ctrl-P choose Draw, Line, Box, Fill
    # and Pick; Ctrl-K and Ctrl-E set the background and the border to the
    # ink, Ctrl-T switches the character set; Ctrl-S saves to the Exhibition,
    # Ctrl-Z undoes and Ctrl-Y redoes. Mouse: the left button uses the tool
    # (Draw paints while dragged, Line and Box go from the press to the
    # release), the right button picks, a click in the panel picks an ink,
    # a character, a tool or a setting.
    class CanvasWidget < Rubbs::Modern::Widgets::Widget
      include CanvasPanel

      ROWS  = PetsciiModel::ROWS
      PANEL = 24
      WIDTH = COLS + 1 + PANEL
      MOVES = %i[up down left right home end page_up page_down].freeze
      TOOL_KEYS = { ctrl_d: :draw, ctrl_l: :line, ctrl_b: :box, ctrl_f: :fill, ctrl_p: :pick }.freeze
      # The method each command key calls.
      COMMANDS = {
        backspace: :rub_out_left,
        delete:    :rub_out_here,
        enter:     :use_here,
        f7:        :ink_down,
        f8:        :ink_up,
        f9:        :toggle_reverse,
        ctrl_r:    :toggle_reverse,
        insert:    :toggle_glyphs,
        ctrl_g:    :toggle_glyphs,
        ctrl_k:    :background_to_ink,
        ctrl_e:    :border_to_ink,
        ctrl_t:    :switch_charset,
        ctrl_s:    :save,
        ctrl_z:    :undo,
        ctrl_u:    :undo,
        ctrl_y:    :redo
      }.freeze

      attr_reader :ink, :reverse, :brush, :tool

      # +canvas+ the CanvasService, +who+ the session id; +on_save+ is called
      # (with no arguments) for Ctrl-S and the panel's Save.
      def initialize(canvas:, who:, on_save:, **kw)
        super(**kw)
        @canvas  = canvas
        @who     = who
        @on_save = on_save
        @x       = 0
        @y       = 0
        @top     = 0
        @ink     = 1
        @reverse = false
        @glyphs  = false
        @brush   = 0xa0
        @tool    = :draw
        @anchor  = nil
        @message = nil
        @hits    = []
      end

      def focusable? = true

      def view_rows = [bounds.height, ROWS].min

      def flash(text) = (@message = text)

      def render(frame)
        @canvas.touch(@who)
        snapshot = @canvas.snapshot
        follow
        @hits = []
        frame.fill(x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height, sgr: style(:text))
        draw_canvas(frame, snapshot)
        frame.vline(x: bounds.x + COLS, y: bounds.y, length: bounds.height, sgr: style(:window_border))
        draw_panel(frame, snapshot)
      end

      def handle_event(event)
        return mouse(event.mouse) if event.mouse?
        return nil unless event.key?

        @message = nil
        key(event.key)
      end

      private

      # ── keys and mouse ────────────────────────────────────────────────

      # Does what the key +key+ asks: :handled, or nil when it is not one of
      # the canvas.
      def key(key)
        if MOVES.include?(key) then move(key)
        elsif key.is_a?(String) then type(@glyphs ? GlyphKeys.glyph(key) : key)
        elsif TOOL_KEYS.key?(key) then choose_tool(TOOL_KEYS[key])
        else return command(key)
        end
        :handled
      end

      def command(key)
        return cancel if key == :escape

        name = COMMANDS[key] or return nil
        send(name)
        :handled
      end

      def rub_out_left = rub_out(-1)

      def rub_out_here = rub_out(0)

      def use_here = use(@x, @y)

      def ink_down = (@ink = (@ink - 1) % ColorModel.count)

      def ink_up = (@ink = (@ink + 1) % ColorModel.count)

      def toggle_glyphs = (@glyphs = !@glyphs)

      def background_to_ink = setting(background: @ink)

      def border_to_ink = setting(border: @ink)

      def save = @on_save.call

      def undo = answer(@canvas.undo(@who), 'Undone.')

      def redo = answer(@canvas.redo(@who), 'Redone.')

      def cancel
        return nil unless @anchor

        @anchor = nil
        :handled
      end

      def choose_tool(tool)
        @tool   = tool
        @anchor = nil
      end

      def choose_brush(code)
        @brush   = code
        @reverse = code >= PetsciiModel::REVERSE
      end

      def toggle_reverse
        @reverse = !@reverse
        @brush ^= PetsciiModel::REVERSE
      end

      def switch_charset = setting(charset: @canvas.snapshot.charset == :upper ? :lower : :upper)

      def setting(**what) = answer(@canvas.set(@who, **what), nil, soon: :setting_soon)

      # Shows the words of a CanvasService answer +result+: +done+ for :ok.
      def answer(result, done, soon: :shape_soon)
        result = soon if result == :too_soon
        flash(result == :ok ? done : Wording::CANVAS[result])
      end

      # Uses the tool at +x+, +y+.
      def use(x, y)
        case @tool
        when :draw then paint(x, y)
        when :line, :box then corner(x, y)
        when :fill then answer(@canvas.fill(@who, x, y, @brush, @ink), nil)
        when :pick then pick(x, y)
        end
      end

      def corner(x, y)
        return @anchor = [x, y] unless @anchor

        from = @anchor
        @anchor = nil
        answer(@canvas.public_send(@tool, @who, from, [x, y], @brush, @ink), nil)
      end

      def pick(x, y)
        code, color = @canvas.pick(x, y)
        return unless code

        choose_brush(code)
        @ink = color
      end

      def move(key)
        case key
        when :up        then @y -= 1
        when :down      then @y += 1
        when :left      then @x -= 1
        when :right     then @x += 1
        when :home      then @x = 0
        when :end       then @x = COLS - 1
        when :page_up   then @y = 0
        when :page_down then @y = ROWS - 1
        end
        @x = @x.clamp(0, COLS - 1)
        @y = @y.clamp(0, ROWS - 1)
      end

      def type(char)
        advance(@canvas.type(@who, @x, @y, char, @ink, reverse: @reverse))
      end

      def paint(x, y, advance: true)
        result = @canvas.paint(@who, x, y, @brush, @ink)
        advance ? advance(result) : answer(result, nil)
      end

      def advance(result)
        return answer(result, nil) unless result == :ok

        @x = [@x + 1, COLS - 1].min
      end

      def rub_out(step)
        @x = [@x + step, 0].max
        answer(@canvas.erase(@who, @x, @y), nil)
      end

      def mouse(event)
        if event.kind == :wheel then @top = (@top + (event.button == :up ? -3 : 3)).clamp(0, ROWS - view_rows)
        elsif (cell = canvas_cell(event.x, event.y)) then point(event, cell)
        elsif event.kind == :press && event.button == :left then click_panel(event)
        end
        :handled
      end

      # The pointer on the canvas: the cursor goes there; the left button
      # uses the tool, the right one picks.
      def point(event, cell)
        @x, @y = cell
        return pick(*cell) if event.kind == :press && event.button == :right
        return release(*cell) if event.kind == :release
        return unless event.button == :left

        event.kind == :press ? press(*cell) : drag(*cell)
      end

      def drag(x, y) = (paint(x, y, advance: false) if @tool == :draw)

      def release(x, y) = (corner(x, y) if @anchor && %i[line box].include?(@tool))

      def press(x, y)
        return @anchor = [x, y] if %i[line box].include?(@tool)

        @tool == :draw ? paint(x, y, advance: false) : use(x, y)
      end

      def click_panel(event)
        hit = @hits.find { |x, y, width, _| event.y == y && event.x >= x && event.x < x + width }
        hit&.last&.call
      end

      def canvas_cell(mouse_x, mouse_y)
        x = mouse_x - bounds.x
        y = mouse_y - bounds.y + @top
        x.between?(0, COLS - 1) && (mouse_y - bounds.y).between?(0, view_rows - 1) ? [x, y] : nil
      end

      def follow
        @top = @y if @y < @top
        @top = @y - view_rows + 1 if @y >= @top + view_rows
        @top = @top.clamp(0, ROWS - view_rows)
      end
    end

    # The window of the canvas: as large as the desktop lets it be, at most
    # the whole canvas and its panel.
    class CanvasWindow < Rubbs::Modern::Window
      attr_reader :widget

      def initialize(app, canvas:, who:, on_save:)
        super(title: 'The Canvas', on_close: ->(_w) { canvas.leave(who) })
        @widget = CanvasWidget.new(canvas: canvas, who: who, on_save: on_save)
        add(@widget)
        place(*rect(app))
        reset_focus
        focus_manager.focus(@widget)
      end

      def resizable? = true

      def normal_rect = rect(@app)

      def place(x, y, width, height)
        layout(x, y, width, height)
        @widget.layout(x + 1, y + 1, width - 2, height - 2)
      end

      private

      def rect(app)
        dx, dy, dw, dh = app.desktop_rect
        w = [CanvasWidget::WIDTH + 2, dw].min
        h = [PetsciiModel::ROWS + 2, dh].min
        [dx + ((dw - w) / 2), dy + ((dh - h) / 2), w, h]
      end
    end
  end
end
