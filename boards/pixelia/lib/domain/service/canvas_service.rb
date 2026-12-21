# frozen_string_literal: true

# The rules of the shared canvas, a C64 screen (PetsciiModel) everyone
# paints on: how fast one caller may paint single cells (+rate+ cells a
# second, a bucket of as many), the tools that paint many at once (a line,
# a box, a fill: one step each, at most SHAPE_CELLS cells, one in
# +shape_seconds+ a caller), the screen's border, background and character
# set (anyone may set them, once in +setting_seconds+ a caller), the undo
# and redo of a caller's own steps, and who is on the canvas now (seen in
# the last PRESENCE seconds).
class CanvasService
  PRESENCE    = 15
  UNDO_DEPTH  = 64
  FORGET      = 3600
  SHAPE_CELLS = 400

  Painter = Struct.new(:tokens, :refilled, :seen, :undo, :redo, :shaped, :set)

  def initialize(repository, rate: 20, shape_seconds: 2, setting_seconds: 10)
    @repository      = repository
    @rate            = rate.to_f
    @shape_seconds   = shape_seconds
    @setting_seconds = setting_seconds
    @painters        = {}
    @lock            = Mutex.new
  end

  def snapshot = @repository.snapshot

  def cols = PetsciiModel::COLS

  def rows = PetsciiModel::ROWS

  # The screen code that shows the character +char+ (a Unicode character
  # as a key or a glyph gives it) in +charset+, reversed with +reverse+;
  # nil when the set has no such character.
  def self.code(char, charset, reverse: false)
    char = char.to_s
    return nil unless char.length == 1 && Rubbs::Petscii::Canvas.glyph?(char, charset)

    petscii, reversed = Rubbs::Petscii::Canvas.code(char, charset)
    code = PetsciiModel.screen_code(petscii) or return nil
    reversed ^ reverse ? code | PetsciiModel::REVERSE : code
  end

  # Paints the screen +code+ in +color+ at +x+, +y+ for the caller +who+ (a
  # session id): :ok, :too_fast or :outside.
  def paint(who, x, y, code, color)
    return :outside unless PetsciiModel.inside?(x, y)
    return :too_fast unless take_token(who)

    index = PetsciiModel.index(x, y)
    step  = apply([index], [code & 0xff, color.to_i & 0x0f])
    remember(who, step)
    Rubbs.achieve(:paint) if painter(who).undo.size == 1 && !step.empty?
    :ok
  end

  # Paints the character +char+ (see ::code) in the canvas' own set: :ok,
  # :too_fast, :outside or :bad_glyph.
  def type(who, x, y, char, color, reverse: false)
    code = self.class.code(char, snapshot.charset, reverse: reverse) or return :bad_glyph

    paint(who, x, y, code, color)
  end

  # Clears the cell at +x+, +y+: a space.
  def erase(who, x, y) = paint(who, x, y, PetsciiModel::SPACE, snapshot.colors[PetsciiModel.index(x, y)] || 1)

  # A line from +from+ to +to+ ([x, y] each) in the screen +code+ and
  # +color+: :ok, :too_soon or :outside.
  def line(who, from, to, code, color) = shape(who, [from, to], code, color) { ShapeModel.line(from, to) }

  # The outline of a box with the corners +from+ and +to+: as #line.
  def box(who, from, to, code, color) = shape(who, [from, to], code, color) { ShapeModel.box(from, to) }

  # Floods the area at +x+, +y+ (see ShapeModel.fill): as #line, or
  # :too_big when it is more than SHAPE_CELLS cells.
  def fill(who, x, y, code, color)
    return :outside unless PetsciiModel.inside?(x, y)

    cells = ShapeModel.fill(snapshot, [x, y])
    return :too_big if cells.size > SHAPE_CELLS

    shape(who, [[x, y]], code, color) { cells }
  end

  # The screen code and colour at +x+, +y+, [code, color]; nil outside.
  def pick(x, y) = PetsciiModel.inside?(x, y) ? snapshot.at(x, y) : nil

  # Sets the screen's +border+, +background+ or +charset+ for the caller
  # +who+: :ok, or :too_soon within +setting_seconds+ of their last.
  def set(who, border: nil, background: nil, charset: nil)
    return :too_soon unless allow(who, :set, @setting_seconds)

    charset = nil unless PetsciiModel::CHARSETS.include?(charset)
    @repository.set(border: border && (border & 0x0f), background: background && (background & 0x0f), charset: charset)
    :ok
  end

  # Puts back the cells of the caller's last step that nobody painted over
  # since: :ok, or :nothing when there is nothing left to undo.
  def undo(who) = step_back(who, :undo, :redo)

  # Paints again what the last undo put back, where nobody painted since:
  # :ok, or :nothing.
  def redo(who) = step_back(who, :redo, :undo)

  # Marks +who+ as on the canvas now.
  def touch(who) = @lock.synchronize { painter(who).seen = now }

  # Takes +who+ off the canvas.
  def leave(who) = @lock.synchronize { @painters[who]&.seen = nil }

  # How many callers are on the canvas now, +who+ among them if there.
  def painters
    @lock.synchronize do
      time = now
      @painters.delete_if { |_, state| state.seen.nil? && time - state.refilled > FORGET }
      @painters.count { |_, state| state.seen && time - state.seen < PRESENCE }
    end
  end

  private

  def painter(who) = (@painters[who] ||= Painter.new(@rate, now, nil, [], [], nil, nil))

  # Paints the cells the block gives in +code+ and +color+ as one step,
  # once +corners+ are on the canvas and the caller's shape limit lets it:
  # :ok, :outside or :too_soon.
  def shape(who, corners, code, color)
    return :outside unless corners.all? { |x, y| PetsciiModel.inside?(x, y) }
    return :too_soon unless allow(who, :shaped, @shape_seconds)

    remember(who, apply(yield, [code & 0xff, color.to_i & 0x0f]))
    :ok
  end

  # Whether the caller's last +field+ (:shaped or :set) is +seconds+ ago;
  # when it is, now is their last.
  def allow(who, field, seconds)
    @lock.synchronize do
      state = painter(who)
      time = now
      next false if state[field] && time - state[field] < seconds

      state[field] = time
      state.seen = time
      true
    end
  end

  # Paints +cell+ into every one of +indexes+: the step, [[index, before,
  # after], …] of the cells that changed.
  def apply(indexes, cell)
    indexes.filter_map do |index|
      before = @repository.put(index, *cell)
      [index, before, cell] if before && before != cell
    end
  end

  def remember(who, step)
    return if step.empty?

    @lock.synchronize do
      state = painter(who)
      state.undo << step
      state.undo.shift while state.undo.size > UNDO_DEPTH
      state.redo.clear
    end
  end

  # Takes the last step of the caller's +from+ list and turns it around,
  # cell by cell where the cell still shows what the step left, onto the
  # +to+ list; a step nothing is left of is passed over.
  def step_back(who, from, to)
    loop do
      step = @lock.synchronize { painter(who)[from].pop }
      return :nothing unless step

      done = step.filter_map do |index, before, after|
        [index, after, before] if @repository.put(index, *before, expect: after)
      end
      next if done.empty?

      @lock.synchronize { painter(who)[to] << done }
      return :ok
    end
  end

  def take_token(who)
    @lock.synchronize do
      state = painter(who)
      time = now
      state.tokens   = [state.tokens + ((time - state.refilled) * @rate), @rate].min
      state.refilled = time
      state.seen     = time
      return false if state.tokens < 1

      state.tokens -= 1
      true
    end
  end

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end
