# frozen_string_literal: true

# The cells a tool of the canvas touches, as indexes of a 40×25 screen
# (PetsciiModel.index): a line from one cell to another, the outline of a
# box with two opposite corners, and the area a fill floods.
module ShapeModel
  COLS = PetsciiModel::COLS
  ROWS = PetsciiModel::ROWS

  # The cells of a straight line from +from+ to +to+ ([x, y] each), by
  # equal steps along its longer side.
  def self.line(from, to)
    x, y = from
    dx = to[0] - x
    dy = to[1] - y
    steps = [dx.abs, dy.abs, 1].max.to_f
    (0..steps.to_i).map { |step| PetsciiModel.index(x + (dx * step / steps).round, y + (dy * step / steps).round) }.uniq
  end

  # The cells of the outline of the box with corners +from+ and +to+.
  def self.box(from, to)
    left, right = [from[0], to[0]].minmax
    top, bottom = [from[1], to[1]].minmax
    cells = (left..right).flat_map { |x| [PetsciiModel.index(x, top), PetsciiModel.index(x, bottom)] }
    cells += (top..bottom).flat_map { |y| [PetsciiModel.index(left, y), PetsciiModel.index(right, y)] }
    cells.uniq
  end

  # The cells joined to +start+ ([x, y]) through their sides that look like
  # it on +picture+ (a PetsciiModel): the same screen code and colour, and
  # every cell that shows nothing but the background counts as one.
  def self.fill(picture, start)
    first = PetsciiModel.index(*start)
    target = look(picture, first)
    seen = { first => true }
    queue = [first]
    cells = []
    until queue.empty?
      index = queue.pop
      cells << index
      neighbours(index).each do |next_index|
        next if seen[next_index] || look(picture, next_index) != target

        seen[next_index] = true
        queue << next_index
      end
    end
    cells
  end

  def self.look(picture, index)
    code = picture.screen[index]
    color = picture.colors[index]
    picture.visible?(code, color) ? [code, color] : :background
  end
  private_class_method :look

  def self.neighbours(index)
    x = index % COLS
    y = index / COLS
    [[x - 1, y], [x + 1, y], [x, y - 1], [x, y + 1]]
      .select { |nx, ny| PetsciiModel.inside?(nx, ny) }
      .map { |nx, ny| PetsciiModel.index(nx, ny) }
  end
  private_class_method :neighbours
end
