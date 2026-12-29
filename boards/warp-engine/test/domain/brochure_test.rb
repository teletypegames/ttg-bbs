# frozen_string_literal: true

require 'test_helper'
require 'brochure_fixtures'

class BrochureTest < Minitest::Test
  HTTP = Rubbs::Common::Web::HTTP

  def page(name) = BrochurePageModel.from_answer(BrochureFixtures.answer("brochure-#{name}"))

  def service(**) = BrochureFixtures.board(**).services[:brochures]

  def test_cuts_the_blocks_into_sections
    page = page('still-loading')

    assert_equal ['Still Loading', 'Buy cheap', 'Haggle at dawn', 'Show them off'], page.sections.first(4).map(&:title)
    years = page.sections.find { |section| section.title == 'Which year do you start in?' }
    assert_empty years.passages
    assert_equal '1987 The golden age.', years.choices.first.label
    assert_equal %i[text quote text], page.sections[3].passages.map(&:kind)
  end

  def test_leaves_out_a_block_it_does_not_know
    blocks = [{ 'type' => 'art' }, { 'type' => 'text', 'text' => 'T' }]
    answer = { 'software' => 'a', 'title' => 'A', 'url' => 'u', 'blocks' => blocks }

    assert_equal %w[T], BrochurePageModel.from_answer(answer).sections.first.passages.map(&:text)
  end

  def test_offers_the_files_the_board_has_the_players_and_the_page
    offers = service.offers(page('still-loading'))

    assert_equal %i[file play play page], offers.map(&:kind)
    assert_equal 'STILLLOADING.D64', service.title(offers.first).file
    refute_includes service.offers(page('impostor').with(offers: [offers.first.with(target: '/C64/GONE.PRG')])).map(&:kind), :file
  end

  def test_finds_the_brochure_of_a_title
    title = TitleModel.parse(BoardTest.line(file: 'IMPOSTOR.PRG'), BoardTest::DIRECTORY)

    assert_equal 'impostor', service.of(title).software
    assert_nil service.of(TitleModel.parse(BoardTest.line, BoardTest::DIRECTORY))
  end

  def test_a_silent_site_gives_nothing
    _, log = capture_io do
      assert_nil service(silent: true).all
      assert_nil service(silent: true).of(TitleModel.parse(BoardTest.line, BoardTest::DIRECTORY))
    end
    assert_match(/brochures: GET/, log)
  end

  def test_the_repository_reads_once_and_cleans_the_texts
    calls = []
    entry = { software: 'a', title: "A\u001b[2J", url: 'u', files: [{ directory: '/C64', file: 'A.PRG' }] }
    repository = BrochureRepository.new('https://site.example/', ttl: 300)
    list = HTTP.stub(:get, ->(url, **) { (calls << url) && response([entry].to_json) }) { Array.new(2) { repository.all }.last }

    assert_equal ['https://site.example/api/v1/brochures/bbs'], calls
    refute_includes list.first.title, "\e"
    assert_equal ['/C64/A.PRG'], list.first.paths
  end

  def test_the_repository_raises_for_an_answer_that_is_no_brochure
    repository = BrochureRepository.new('https://site.example', ttl: 300)
    ['<html>', '{"error":"not found"}', '[1]', '[{}]'].each do |body|
      HTTP.stub(:get, ->(*, **) { response(body) }) { assert_raises(HTTP::Error, body) { repository.all } }
    end
    HTTP.stub(:get, ->(*, **) { response('{}', status: 404) }) { assert_raises(HTTP::Error) { repository.page('gone') } }
  end

  private

  def response(body, status: 200) = HTTP::Response.new(status: status, body: body.b, headers: {})
end
