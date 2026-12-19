# frozen_string_literal: true

require 'test_helper'
require 'minitest/mock'

# TTG Trivia: the game is played under the caller's name, and a named
# caller's score goes on the wall.
class TriviaTest < Minitest::Test
  # A trivia score repository stand-in: the scores added, an empty wall.
  class Scores
    attr_reader :added

    def initialize = @added = []
    def best(_count) = []
    def add(name, points, correct) = @added << [name, points, correct]
  end

  QUESTION = Trivia::Question.new('Which one is right?', %w[Right Wrong Other Nope], 'Right')

  def play(identity)
    session = Rubbs::Test::Session.new(keys: [' ', 'A', ' '], identity: identity)
    scores  = Scores.new
    Trivia.stub(:questions, [QUESTION]) do
      Trivia::Game.new(session, {}, games: nil, site: nil, scores: scores).run
    end
    [session, scores]
  end

  def test_a_signed_in_caller_plays_and_scores_under_their_name
    session, scores = play(Rubbs::Common::Auth::Identity.new(id: 7, name: 'Élise', source: :login))

    assert_includes session.output, 'caller: Élise'
    assert_equal 1, scores.added.size
    name, points, correct = scores.added.first
    assert_equal ['Élise', 1], [name, correct]
    assert_operator points, :>, 0
  end

  def test_a_guest_without_a_name_stays_off_the_wall
    session, scores = play(nil)

    assert_includes session.output, 'caller: Anonymous'
    assert_empty scores.added
  end
end
