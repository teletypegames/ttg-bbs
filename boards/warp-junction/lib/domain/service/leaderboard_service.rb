# frozen_string_literal: true

# The lists of Warp Junction on the network's Central (TTG::WarpJunction):
# the board asks it for tokens, scores, lists and codes and gets plain
# answers back, a Symbol for a refusal.
class LeaderboardService
  # A row of a list: its place, the player's name (an account's, or the
  # game's initials), whether it is an account's, the score and the ships.
  Row = Data.define(:rank, :name, :account, :score, :delivered)

  # A service on +central+, a Rubbs::Common::Central::Proxy of
  # TTG::WarpJunction::Service; by default the board's, looked up at each
  # question (the board links its Central after the domain is made).
  def initialize(central = nil)
    @given = central
  end

  # A new token for a game on the line +caller_key+, or a Symbol.
  def mint(caller_key) = value(central.call(:mint, nil, caller_key: caller_key), 'token')

  # The account +token+ is linked to: its name, +nil+ when none, or a
  # Symbol (+:unknown_token+, +:unavailable+).
  def hello(token)
    answer = central.call(:hello, nil, token: token)
    answer['result'] == 'ok' ? answer['name'] : answer['result'].to_sym
  end

  # Records a checked score: the game's place on its list, or a Symbol.
  def record(token:, mode:, map:, initials:, score:, delivered:, frame:, caller_key:)
    answer = central.call(
      :record,
      nil,
      token:      token,
      mode:       mode,
      map:        map,
      initials:   initials,
      score:      score,
      delivered:  delivered,
      frame:      frame,
      caller_key: caller_key
    )
    value(answer, 'rank')
  end

  # The list of +mode+ (+endless+ over all maps, +daily+ of day +map+):
  # an Array of Row, empty when the Central does not answer.
  def top(mode, map = nil, limit: 10)
    answer = central.call(:top, nil, mode: mode, map: map, limit: limit)
    Array(answer['rows']).map do |r|
      Row.new(
        rank:      r['rank'],
        name:      r['name'].to_s,
        account:   r['account'] == true,
        score:     r['score'].to_i,
        delivered: r['delivered'].to_i
      )
    end
  end

  # A code to link the game of +token+, or a Symbol.
  def pair(token) = value(central.call(:pair, nil, token: token), 'code')

  # Links the game whose code is +code+ to +actor+'s account (a
  # Rubbs::Common::Central::Actor): +:ok+, +:login_needed+, +:unknown_code+
  # or +:unavailable+.
  def redeem(actor, code) = central.call(:redeem, actor, code: code)['result'].to_sym

  private

  def central = @given || TTG::WarpJunction.board

  def value(answer, key) = answer['result'] == 'ok' ? answer[key] : answer['result'].to_sym
end
