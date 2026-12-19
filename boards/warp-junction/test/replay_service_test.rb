# frozen_string_literal: true

require_relative 'test_helper'
require 'tmpdir'

# The wj tool on the board, played by shell scripts.
class ReplayServiceTest < Minitest::Test
  def setup = @dir = Dir.mktmpdir

  def teardown = FileUtils.remove_entry(@dir)

  def tool(script)
    path = File.join(@dir, 'wj')
    File.write(path, "#!/bin/sh\n#{script}\n")
    File.chmod(0o755, path)
    path
  end

  def test_the_tool_answers
    service = ReplayService.new(tool(%(read line; echo '{"ok":true,"score":7}')))
    assert_equal({ 'ok' => true, 'score' => 7 }, service.verify('endless', 1, 100, '-'))
  end

  def test_a_tool_that_hangs_is_stopped_after_the_timeout
    service = ReplayService.new(tool('exec sleep 30'), timeout: 0.2)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal({ 'ok' => false, 'error' => 'tool' }, service.verify('endless', 1, 100, '-'))
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 5
  end
end
