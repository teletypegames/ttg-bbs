# frozen_string_literal: true

module UI
  class Petscii < Rubbs::Petscii::Face
    # The pages of a brochure on the C64, each a full screen: the cover (the title in block letters,
    # the drawing, a sentence), then the chapters, a coloured heading over the text and the
    # brochure's strip at the bottom when there is room.
    class BrochurePages
      # The rows of a page over the row of the prompt.
      ROWS = 23

      # The pages of +read+ (BrochurePageModel) in its +look+ (BrochureLook) on +screen+
      # (Rubbs::Petscii::Screen).
      def initialize(screen, read, look)
        @screen = screen
        @read   = read
        @look   = look
      end

      # The cover's lines, in the middle of the screen; a full one gives up its gaps, the lowest first.
      def cover
        spoken = @read.intro ? @read.intro.passages.flat_map { |passage| centered(passage.text) } : []
        lines  = logo + drawing(@look.cover) + spoken
        lines.delete_at(lines.rindex('')) while lines.size > ROWS && lines.include?('')
        ([''] * ((ROWS - [lines.size, ROWS].min) / 2)) + lines.first(ROWS)
      end

      # The pages of the chapters that have a text, an Array of lines each.
      def chapters
        @read.chapters.reject { |chapter| chapter.passages.empty? }.flat_map { |chapter| pages(chapter.title, chapter.passages) }
      end

      # The pages of +passages+ under the heading +title+; a passage goes to the next page whole.
      def pages(title, passages)
        blocks = passages.flat_map { |passage| passage_lines(passage).each_slice(ROWS - 2).to_a }
        filled = blocks.each_with_object([heading(title)]) do |block, sheets|
          gap = sheets.last.last == '' ? [] : ['']
          sheets.last.size + gap.size + block.size > ROWS - 1 ? sheets << ['', *block] : sheets.last.push(*gap, *block)
        end
        filled.map { |lines| with_strip(lines) }
      end

      # The bar over a page: the brochure's name, and where the reader is at the right.
      def bar(right) = band(@screen.plain(@read.title).ljust(36 - right.size) + right)

      private

      def logo
        return ['', *heading(@read.title)] unless BrochureLook.block?(@look.logo, Rubbs::Petscii::Face::WIDTH)

        @look.logo.flat_map { |word| [*block(word), ''] }
      end

      def heading(title)
        big, small = BrochureLook.heading(@screen.plain(title), Rubbs::Petscii::Face::WIDTH)
        lines = small ? @screen.wrap(small, 36).map { |line| band(line) } : []
        ['', *(block(big) if big), *('' if big && small), *lines, '']
      end

      def block(word)
        font   = Rubbs::Common::Text::BlockFont
        colors = @look.gradient.map { |letter| PixelArt.petscii(letter) }
        font.petscii(word, colors: colors, indent: (39 - font.width(word)) / 2)
      end

      def drawing(rows) = rows.empty? ? [] : [*PixelArt.petscii_lines(rows, indent: 1), '']

      def band(text) = "#{PixelArt.petscii(@look.band)}#{RV} #{text.ljust(37)[0, 37]} #{RO}#{LG}"

      def centered(text)
        @screen.wrap(@screen.plain(text), 37).map { |line| "#{' ' * ((39 - line.size) / 2)}#{WH}#{line}#{LG}" }
      end

      def passage_lines(passage)
        accent = PixelArt.petscii(@look.accent)
        return quote(passage.text, accent) if passage.kind == :quote

        label = marked(passage.label, accent)
        text  = @screen.wrap(@screen.plain(passage.text), label.empty? ? 37 : 35)
        [*label, *(text.map { |line| "#{' ' * (label.empty? ? 1 : 3)}#{LG}#{line}" } unless passage.text.empty?)]
      end

      # A +label+ behind a block of colour.
      def marked(label, accent)
        return [] if label.empty?

        first, *rest = @screen.wrap(@screen.plain(label), 35)
        [" #{PixelArt.petscii(@look.band)}#{RV} #{RO}#{accent} #{first}#{LG}", *rest.map { |line| "   #{accent}#{line}#{LG}" }]
      end

      # A +text+ in a frame.
      def quote(text, accent)
        lines = @screen.wrap(@screen.plain(text), 33)
        [" #{accent}┌#{'─' * 35}┐#{LG}", *lines.map { |line|
          " #{accent}│ #{WH}#{line.ljust(33)}#{accent} │#{LG}"
        }, " #{accent}└#{'─' * 35}┘#{LG}"]
      end

      def with_strip(lines)
        room = ROWS - 1 - lines.size - @look.strip.size
        return lines if @look.strip.empty? || room < 1

        lines + ([''] * room) + PixelArt.petscii_lines(@look.strip, indent: 1)
      end
    end
  end
end
