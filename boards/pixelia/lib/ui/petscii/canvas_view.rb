# frozen_string_literal: true

module UI
  class Petscii < Rubbs::Petscii::Face
    # The 40×25 canvas on a C64 screen, in raw PETSCII and the canvas' own
    # character set (a Rubbs::Petscii::Canvas): 24 of its rows (the top 24 or
    # the bottom 24) and a status line on the last screen row: the ink, the
    # brush and words. A cell on a background other than black is drawn the
    # way a PETSCII work is (WorkScreen.cell): no terminal can set the C64's
    # background colour.
    #
    # It remembers the screen it sent, so after a change it sends only what
    # differs (Rubbs::Petscii::Canvas#update), and the whole screen again
    # when the character set changed. At 1200 or 2400 baud every byte counts.
    class CanvasView
      C          = Rubbs::Petscii::Canvas
      COLS       = PetsciiModel::COLS
      VIEW_ROWS  = 24
      STATUS_ROW = 24

      attr_reader :offset

      def initialize(session)
        @session = session
        @shown   = nil
        @offset  = 0
      end

      # Scrolls so that canvas row +y+ is on the screen; true when it had to.
      def follow?(y)
        value = if y < @offset then y
                elsif y >= @offset + VIEW_ROWS then y - VIEW_ROWS + 1
                else @offset
                end
        return false if value == @offset

        @offset = value
        true
      end

      # Draws +canvas+ (a PetsciiModel) with the status line: the +ink+ (a
      # colour), the +brush+ (a screen code) and +runs+ ([[text, colour,
      # reversed], …], at most 36 characters), then puts the cursor on canvas
      # cell +x+, +y+.
      def show(canvas, ink:, brush:, runs:, x:, y:)
        screen = C.new(charset: canvas.charset)
        VIEW_ROWS.times { |row| draw_row(screen, canvas, row) }
        status(screen, ink, brush, runs)
        out = @shown&.charset == screen.charset ? screen.update(@shown) : screen.frame
        @session.write_raw(out + screen.cursor(y - @offset, x))
        @shown = screen
      end

      # Forgets the screen: the next #show draws it whole.
      def forget! = (@shown = nil)

      # Hands the screen back to the rest of the board: the lower case set,
      # cleared.
      def release!
        @session.write_raw([C::LOWERCASE, C::CLEAR].pack('C*'))
        forget!
      end

      private

      def draw_row(screen, canvas, row)
        COLS.times do |x|
          code, color = canvas.at(x, @offset + row)
          petscii, rvs, ink = WorkScreen.cell(code, color, canvas.background)
          screen.put(row, x, petscii, WorkScreen.ink(ink), rvs: rvs)
        end
      end

      def status(screen, ink, brush, runs)
        screen.put(STATUS_ROW, 1, C::SPACE, WorkScreen.ink(ink), rvs: true)
        brush_ink = WorkScreen.ink(ink.zero? ? 1 : ink)
        screen.put(STATUS_ROW, 2, PetsciiModel.petscii(brush), brush_ink, rvs: brush >= PetsciiModel::REVERSE)
        col = 3
        runs.each do |text, color, rvs|
          screen.text(STATUS_ROW, col, text, WorkScreen.ink(color), rvs: rvs || false)
          col += text.length
        end
      end
    end
  end
end
