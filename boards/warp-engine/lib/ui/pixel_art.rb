# frozen_string_literal: true

module UI
  # A drawing of coloured pixels, a String of colour letters a row (COLORS; a dot is a clear pixel),
  # on either face: a C64 cell a pixel in reversed spaces, or two pixels to a half block of a
  # modern terminal. Both show the pixels square.
  module PixelArt
    # The letters of the drawings: the C64 colours a line of text can have.
    COLORS = {
      'w' => ['white', Rubbs::Petscii::Colors::WH],
      'l' => ['light grey', Rubbs::Petscii::Colors::LG],
      'g' => ['grey', Rubbs::Petscii::Colors::GR],
      'd' => ['dark grey', Rubbs::Petscii::Colors::DG],
      'y' => ['yellow', Rubbs::Petscii::Colors::YE],
      'o' => ['orange', Rubbs::Petscii::Colors::OR],
      'r' => ['red', Rubbs::Petscii::Colors::DR],
      'R' => ['light red', Rubbs::Petscii::Colors::RD],
      'p' => ['purple', Rubbs::Petscii::Colors::PU],
      'c' => ['cyan', Rubbs::Petscii::Colors::CY],
      'b' => ['blue', Rubbs::Petscii::Colors::BL],
      'B' => ['light blue', Rubbs::Petscii::Colors::LB],
      'n' => ['green', Rubbs::Modern::Ansi::GREEN],
      'N' => ['light green', Rubbs::Petscii::Colors::GN]
    }.freeze
    CLEAR = '.'
    RESET = Rubbs::Modern::Ansi::RESET

    # The colour of +letter+ in a line for the C64.
    def self.petscii(letter) = COLORS.fetch(letter).last

    # The xterm 256-colour index of +letter+.
    def self.index(letter)
      @index ||= COLORS.transform_values { |name, _| Rubbs::Common::Art.color(name.tr(' ', '_')).ansi }
      @index.fetch(letter)
    end

    # The foreground of +letter+ on a modern terminal.
    def self.modern(letter) = "\e[0;38;5;#{index(letter)}m"

    # The +rows+ for the C64, a line a row, +indent+ spaces in.
    def self.petscii_lines(rows, indent: 0)
      font = Rubbs::Common::Text::BlockFont
      rows.map do |row|
        runs = row.gsub(/([^.])\1*/) { |run| "#{petscii(run[0])}#{font.reversed(font::SET * run.size)}" }
        "#{' ' * indent}#{runs.tr(CLEAR, ' ')}#{Rubbs::Petscii::Colors::LG}"
      end
    end

    # The +rows+ for a modern terminal, two to a line.
    def self.modern_lines(rows)
      rows.each_slice(2).map do |upper, lower|
        pairs = upper.chars.zip((lower || (CLEAR * upper.size)).chars)
        "#{pairs.map { |pair| half_block(*pair) }.join}#{RESET}"
      end
    end

    def self.half_block(upper, lower)
      return "#{RESET} " if upper == CLEAR && lower == CLEAR
      return "#{modern(lower)}▄" if upper == CLEAR
      return "#{modern(upper)}▀" if lower == CLEAR

      "\e[0;38;5;#{index(upper)};48;5;#{index(lower)}m▀"
    end
    private_class_method :half_block
  end
end
