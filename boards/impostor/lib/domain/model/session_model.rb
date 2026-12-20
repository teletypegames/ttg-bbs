# frozen_string_literal: true

# One call to the debrief terminal as the board keeps it, and the rules of
# what a caller types into it: no control characters, no surrounding space,
# each field within its limit, a player name only when it is one
# (Impostor.name?), a code only of letters and digits, and an email only when
# it is one (the game's contact list, so it is kept as typed, but never as junk).
class SessionModel < Data.define(:session_id, :timestamp, :player_name, :code, :feedback, :email)
  LIMITS = { player_name: Impostor::CodeGenerator::NAME_LEN, code: 12, feedback: 1000, email: 254 }.freeze
  EMAIL  = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
  CODE   = /\A[[:alnum:]]{1,12}\z/
  SHAPES = {
    player_name: ->(text) { Impostor.name?(text) },
    code:        ->(text) { text.match?(CODE) },
    email:       ->(text) { email?(text) }
  }.freeze
  ANY = ->(_) { true }

  # The fields the board keeps of +raw+ (name => what was typed): cleaned,
  # trimmed and cut to LIMITS; an email that is not a valid address is left
  # out, as is any field the board does not know.
  def self.fields(**raw)
    raw.slice(*LIMITS.keys).filter_map { |name, value| field(name, value) }.to_h
  end

  # Whether the fields of one persist step are a player's: a step that
  # brings a player name must bring a real one, or the whole step is junk.
  def self.player?(**raw) = !raw.key?(:player_name) || fields(**raw.slice(:player_name)).key?(:player_name)

  def self.field(name, value)
    text = Rubbs::Common::Text.utf8(value).strip
    text = Rubbs::Common::Text.clean(text, keep_newlines: false).strip unless name == :email
    kept = text[0, LIMITS[name]] #: String
    [name, kept] if SHAPES.fetch(name, ANY).call(text)
  end
  private_class_method :field

  # Whether +text+ is an address the board keeps: printable characters
  # only (no control or bidirectional character), one @ and a dotted domain.
  def self.email?(text) = text.length <= LIMITS[:email] && !text.match?(Rubbs::Common::Text::CONTROLS) && text.match?(EMAIL)

  # A model from a row of the sessions store (column name => value).
  def self.from_row(row)
    new(
      session_id:  row['session_id'],
      timestamp:   row['timestamp'],
      player_name: row['player_name'],
      code:        row['code'],
      feedback:    row['feedback'],
      email:       row['email']
    )
  end
end
