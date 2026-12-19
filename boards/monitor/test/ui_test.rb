# frozen_string_literal: true

require_relative 'test_helper'
require 'rubbs/test'

# The pages on a line, with a Grafana that answers from memory.
class UITest < Minitest::Test
  # A MonitorService stand-in: two dashboards, one panel of one series.
  class FakeService
    def dashboards
      [Grafana::Entry.of({ 'uid' => 'h', 'title' => 'VPS: Host', 'tags' => ['vps'] }),
       Grafana::Entry.of({ 'uid' => 'c', 'title' => 'BBS: Calls' })].sort_by(&:group)
    end

    def dashboard(_uid)
      Grafana::Dashboard.of({ 'dashboard' => {
        'uid'    => 'h',
        'title'  => 'VPS: Host',
        'panels' => [{ 'type' => 'stat', 'title' => 'CPU used' }]
      } })
    end

    def variables(_dashboard, variables, _range) = variables

    def visual(*, **)
      value = Grafana::Visual::Value.new(name: 'cpu', number: 0.5, text: '50%', color: [0, 200, 0], fraction: 0.5, spark: [])
      Grafana::Visual::Values.new(values: [value], style: :stat, names: false, notes: [])
    end
  end

  # A service whose panel is a chart Render cannot draw.
  class BrokenService < FakeService
    def visual(*, **)
      look = Grafana::FieldDisplay.new({}, Grafana::Field.new(name: 'cpu', type: :number, values: []))
      points = [[1000, Float::INFINITY]]
      series = Grafana::Visual::Series.new(name: 'cpu', color: [0, 200, 0], points: points, look: look, stats: [])
      Grafana::Visual::Chart.new(series: [series], look: look, min: nil, max: nil, stacked: false, notes: [])
    end
  end

  # A service whose panels load only when let go, counting the loads at
  # work at once.
  class HeldService < FakeService
    attr_reader :most

    def initialize
      super
      @lock = Mutex.new
      @free = ConditionVariable.new
      @busy = 0
      @most = 0
    end

    def dashboard(_uid)
      panels = Array.new(6) { |i| { 'type' => 'stat', 'title' => "P#{i}" } }
      Grafana::Dashboard.of({ 'dashboard' => { 'uid' => 'h', 'title' => 'VPS: Host', 'panels' => panels } })
    end

    def visual(*, **)
      @lock.synchronize do
        @busy += 1
        @most = [@most, @busy].max
        @free.wait(@lock) until @open
        @busy -= 1
      end
      super
    end

    def busy = @lock.synchronize { @busy }

    def hold(open)
      @lock.synchronize do
        @open = open
        @most = @busy
        @free.broadcast
      end
    end
  end

  # A flow runner stand-in: the session and what it was told.
  Runner = Struct.new(:session, :said) do
    def line(text, **) = said << text
  end

  def test_the_dashboards_and_a_dashboard
    session = Rubbs::Test::Session.new(cols: 100, rows: 30)
    pages = Rubbs::Common::Screens::Pages.new(session, charset: :lower)
    pages.start(UI::Home.new(FakeService.new))
    assert_includes session.output, 'Host'
    pages.press(:down)
    pages.press(:enter)
    sleep 0.2 until pages.page.loader.done?
    pages.redraw
    assert_includes session.output, 'CPU used'
    assert_includes session.output, '50%'
  end

  def test_a_panel_that_cannot_be_drawn_says_so
    session = Rubbs::Test::Session.new(cols: 100, rows: 30)
    pages = Rubbs::Common::Screens::Pages.new(session, charset: :lower)
    pages.start(UI::Home.new(BrokenService.new))
    pages.press(:down)
    pages.press(:enter)
    sleep 0.2 until pages.page.loader.done?
    pages.redraw
    assert_includes session.output, 'could not be drawn'
  end

  def tick(page) = page.class.timers.each { |timer| page.instance_exec(&timer.action) }

  def wait_until
    50.times { yield ? break : sleep(0.05) }
  end

  def open_board(service)
    session = Rubbs::Test::Session.new(cols: 100, rows: 30)
    pages = Rubbs::Common::Screens::Pages.new(session, charset: :lower)
    pages.start(UI::Home.new(service))
    pages.press(:enter)
    pages
  end

  def test_keys_pressed_while_a_dashboard_loads_keep_one_load_at_work
    service = HeldService.new
    pages = open_board(service)
    board = pages.page
    wait_until { service.busy == UI::Loader::WORKERS }
    %w[r t T r t r].each do |key|
      pages.press(key)
      tick(board)
    end
    sleep 0.2
    assert_equal UI::Loader::WORKERS, service.most
    service.hold(true)
    wait_until do
      tick(board)
      board.loader.done? && !board.right.include?('loading')
    end
    assert_match(/\A12h · /, board.right)
  end

  def test_keys_pressed_while_a_panel_loads_keep_one_load_at_work
    service = HeldService.new
    pages = open_board(service)
    service.hold(true)
    wait_until { pages.page.loader.done? }
    service.hold(false)
    pages.press(:enter)
    panel = pages.page
    wait_until { service.busy == 1 }
    5.times do
      pages.press('r')
      tick(panel)
    end
    sleep 0.2
    assert_equal 1, service.most
    service.hold(true)
  end

  def test_the_c64_face
    session = Rubbs::Test::Session.new(petscii: true)
    pages = Rubbs::Common::Screens::Pages.new(session, charset: :lower)
    pages.start(UI::Home.new(FakeService.new))
    refute_empty session.writes
  end

  def test_only_the_grafana_role_comes_in
    guest = Rubbs::Test::Session.new(keys: ['x'])
    runner = Runner.new(guest, [])
    assert_equal :halt, UI::Monitor.call(runner, nil)
    assert_match(/grafana role/, runner.said.first)

    member = Rubbs::Common::Auth::Identity.new(id: 1, name: 'Ada', roles: ['member'], source: :token)
    refute UI::Monitor.allowed?(Rubbs::Test::Session.new(identity: member))
    viewer = Rubbs::Common::Auth::Identity.new(id: 2, name: 'Bob', roles: %w[member grafana], source: :token)
    assert UI::Monitor.allowed?(Rubbs::Test::Session.new(identity: viewer))
  end
end
