# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../../lib/web/api'

# Web::Api, the read API teletypegames.org reads: its routes, without a socket.
class ApiTest < Minitest::Test
  include TmpDir

  Request = Struct.new(:request_method, :path, :query)
  Board   = Struct.new(:exhibition)

  def exhibition
    @exhibition ||= Struct.new(:repo) do
      def all = repo.all
      def find(id) = repo.find(id)
    end.new(WorkRepository.new(File.join(@dir, 'works')))
  end

  def get(path, query = {})
    @api ||= Web::Api.new(Board.new(exhibition), port: 0, host: '127.0.0.1')
    status, body = @api.send(:route, Request.new('GET', path, query))
    [status, JSON.parse(JSON.generate(body))]
  end

  def petscii_work
    screen = Array.new(PetsciiModel::SIZE, 0x20)
    colors = Array.new(PetsciiModel::SIZE, 1)
    screen[0] = 0x01
    screen[1] = 0x81
    colors[1] = 2
    PetsciiModel.new(charset: :upper, border: 14, background: 6, screen: screen, colors: colors)
  end

  def test_lists_the_works_newest_first_without_cells
    exhibition.repo.add(title: 'Old', handle: 'ada', canvas: legacy_canvas, at: Time.utc(2026, 11, 1))
    exhibition.repo.add(title: 'New', handle: 'bob', canvas: legacy_canvas, at: Time.utc(2026, 11, 2))
    status, body = get('/works')
    assert_equal 200, status
    assert_equal(%w[New Old], body['works'].map { |w| w['title'] })
    assert_equal %w[author cols created_at face id rows title], body['works'].first.keys.sort
  end

  def test_a_canvas_work_goes_out_as_its_cells
    work = exhibition.repo.add(title: 'Light', handle: 'ada', canvas: legacy_canvas)
    status, body = get("/works/#{work.id}")
    assert_equal 200, status
    assert_equal 'ansi', body['face']
    assert_equal 'A', body['chars'].first[0]
    assert_equal '2', body['fg'].first[0]
    assert_equal 25, body['bg'].size
  end

  def test_a_petscii_work_goes_out_as_characters_with_reverse_as_swapped_colours
    work = exhibition.repo.add(title: 'C64', handle: 'ada', petscii: petscii_work)
    _, body = get("/works/#{work.id}")
    assert_equal ['petscii', 6, 14, 'A'], [body['face'], body['background'], body['border'], body['chars'].first[0]]
    assert_equal %w[16 62], [body['fg'].first[0, 2], body['bg'].first[0, 2]]
  end

  def test_a_petscii_work_also_goes_out_as_its_screen_codes
    work = exhibition.repo.add(title: 'C64', handle: 'ada', petscii: petscii_work)
    _, body = get("/works/#{work.id}")
    assert_equal 'upper', body['charset']
    assert_equal 25, body['screen'].size
    assert_equal '018120', body['screen'].first[0, 6]
    assert_equal 80, body['screen'].first.size
  end

  def test_a_canvas_work_has_no_screen_codes
    work = exhibition.repo.add(title: 'Light', handle: 'ada', canvas: legacy_canvas)
    _, body = get("/works/#{work.id}")
    assert_nil body['screen']
    assert_nil body['charset']
  end

  def test_an_unknown_work_or_path_is_not_found
    assert_equal 404, get('/works/20260101-000000-abcd').first
    assert_equal 404, get('/nope').first
  end

  def test_the_limit_is_kept
    3.times { |i| exhibition.repo.add(title: "W#{i}", handle: 'ada', canvas: legacy_canvas, at: Time.utc(2026, 11, 1, i)) }
    assert_equal 2, get('/works', { 'limit' => '2' }).last['works'].size
  end
end
