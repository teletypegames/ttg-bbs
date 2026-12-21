# frozen_string_literal: true

# A canvas work of the older kind, frozen: the shared canvas as it was saved
# before it became a C64 screen (PetsciiModel). A Unicode character and two
# C64 colours (ColorModel indexes) per cell, at most one of them not black:
# ink on black, or black on ink (reverse). It reads the JSON of such a work,
# and of a data/canvas.json of that time, which #to_petscii turns into the
# canvas of today: the rows as strings, the colours as one hex digit a cell.
class CanvasModel
  COLS = 40
  ROWS = 25
  SIZE = COLS * ROWS
  BLANK = ' '

  attr_reader :chars, :fg, :bg, :version

  def initialize(chars, fg, bg, version: 0)
    @chars   = chars.dup.freeze
    @fg      = fg.dup.freeze
    @bg      = bg.dup.freeze
    @version = version
    freeze
  end

  def self.blank = new(Array.new(SIZE, BLANK), Array.new(SIZE, 0), Array.new(SIZE, 0))

  def self.index(x, y) = (y * COLS) + x

  def self.inside?(x, y) = x.between?(0, COLS - 1) && y.between?(0, ROWS - 1)

  # The cell at +x+, +y+: [char, fg, bg].
  def at(x, y)
    i = self.class.index(x, y)
    [@chars[i], @fg[i], @bg[i]]
  end

  # True when no cell shows anything: blank, or drawn in black on black.
  def empty? = SIZE.times.none? { |i| visible?(i) }

  def visible?(index) = @bg[index].positive? || (@chars[index] != BLANK && @fg[index].positive?)

  # The picture as a C64 screen in the lower / upper case set (the set its
  # characters came from) on black: a cell's character as its screen code,
  # reversed where the C64 draws it reversed (a full block is a reversed
  # space), black on ink as a reversed cell in the ink.
  def to_petscii
    cells = SIZE.times.map { |i| self.class.screen_cell(@chars[i], @fg[i], @bg[i]) }
    PetsciiModel.new(charset: :lower, border: 0, background: 0, screen: cells.map(&:first), colors: cells.map(&:last))
  end

  # The screen code and colour of a cell [char, fg, bg].
  def self.screen_cell(char, fg, bg)
    return [PetsciiModel::SPACE, 1] if bg.zero? && (char == BLANK || fg.zero?)

    petscii, reversed = Rubbs::Petscii::Canvas.code(char, :lower)
    code = PetsciiModel.screen_code(petscii) || PetsciiModel::SPACE
    reversed = !reversed unless bg.zero?
    [reversed ? code | PetsciiModel::REVERSE : code, bg.zero? ? fg : bg]
  end

  def to_h
    {
      'cols'  => COLS,
      'rows'  => ROWS,
      'chars' => ROWS.times.map { |y| @chars[y * COLS, COLS].join },
      'fg'    => ROWS.times.map { |y| @fg[y * COLS, COLS].map { |c| c.to_s(16) }.join },
      'bg'    => ROWS.times.map { |y| @bg[y * COLS, COLS].map { |c| c.to_s(16) }.join }
    }
  end

  # A canvas from its JSON Hash; nil when it is not one.
  def self.from_h(hash, version: 0)
    return nil unless hash.is_a?(Hash)

    chars = rows(hash['chars']) { |row| row.each_char.to_a }
    fg    = rows(hash['fg']) { |row| row.each_char.map { |c| c.to_i(16) } }
    bg    = rows(hash['bg']) { |row| row.each_char.map { |c| c.to_i(16) } }
    return nil unless chars && fg && bg

    new(chars, fg, bg, version: version)
  end

  def self.rows(list)
    return nil unless list.is_a?(Array) && list.size == ROWS

    cells = list.flat_map do |row|
      row = row.to_s
      out = yield(row)
      return nil unless out.size == COLS

      out
    end
    cells.size == SIZE ? cells : nil
  end
end
