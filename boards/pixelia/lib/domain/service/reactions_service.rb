# frozen_string_literal: true

# The fediverse's reactions to the Exhibition's works: the likes, boosts and
# replies of @pixelia@teletypegames.org's post of each, as the host keeps
# them on the Central (ttg-common TTG::Fediverse), asked at most every +ttl+
# seconds for all the works at once, +SLICE+ paths a request (the most the
# Central answers).
class ReactionsService
  # The most paths one request asks for.
  SLICE = 100

  # Reactions of a work: +likes+, +boosts+, +replies+.
  Reactions = Data.define(:likes, :boosts, :replies) do
    # Whether there are none.
    def none? = (likes + boosts + replies).zero?

    # In a few characters: <tt>♥2 ↻1 ✉3</tt> (+petscii+: <tt>+2 >1 @3</tt>), the zeros left out.
    def short(petscii: false)
      marks = petscii ? ['+', '>', '@'] : ['♥', '↻', '✉']
      [likes, boosts, replies].zip(marks).reject { |count, _| count.zero? }.map { |count, mark| "#{mark}#{count}" }.join(' ')
    end
  end

  # None.
  NONE = Reactions.new(likes: 0, boosts: 0, replies: 0)

  # Reactions read with +counts+ (paths → Hash by path, default the Central's), kept +ttl+ seconds.
  def initialize(counts: ->(paths) { TTG::Fediverse.counts(paths) }, ttl: 60, clock: -> { Time.now.to_i })
    @counts = counts
    @ttl    = ttl
    @clock  = clock
    @cache  = {}
    @at     = nil
  end

  # The Reactions of +work+ among +works+ (asked together).
  def of(work, works = [work])
    refresh(works) if @at.nil? || @clock.call - @at >= @ttl || !@cache.key?(work.id)
    @cache.fetch(work.id, NONE)
  end

  private

  def refresh(works)
    answer = works.map { |w| path(w) }.each_slice(SLICE).reduce({}) { |all, paths| all.merge(@counts.call(paths)) }
    @cache = works.to_h { |w| [w.id, reactions(answer[path(w)])] }
    @at = @clock.call
  end

  def reactions(row)
    return NONE unless row.is_a?(Hash)

    Reactions.new(likes: row['likes'].to_i, boosts: row['boosts'].to_i, replies: row['replies'].to_i)
  end

  def path(work) = "/pixelia/art/#{work.id}"
end
