# frozen_string_literal: true

require 'json'
require 'open3'

# The game's own rule book on the board: the wj tool of Warp Junction (its
# tools/wj, built into the image at a pinned version) makes the maps and plays
# a replay through again, so a score is only ever what the game really gave.
class ReplayService
  # The longest a replay may take to check, in seconds.
  TIMEOUT = 10
  # The modes the tool plays.
  MODES = %w[endless daily].freeze
  # The most flips a replay may carry (3 bytes each).
  MAX_FLIPS = 2000

  # A service running the tool at +bin+, stopped after +timeout+ seconds.
  def initialize(bin, timeout: TIMEOUT)
    @bin     = bin
    @timeout = timeout
    @cache   = {}
  end

  # The 28 bytes of map +number+ of +mode+ as 56 hex digits, or +nil+ when
  # the tool cannot make it.
  def level(mode, number)
    key = [mode.to_s, number.to_i]
    @cache.shift if @cache.size > 64
    @cache[key] ||= run('level', mode.to_s, number.to_i.to_s)&.strip
  end

  # Plays the replay through: +mode+ and map +number+, the frame it ended on
  # and its flips as hex (+-+ for none). Returns a Hash with +ok+, +score+,
  # +delivered+, +frame+ and, when not ok, +error+.
  def verify(mode, number, end_frame, flips)
    return { 'ok' => false, 'error' => 'mode' } unless MODES.include?(mode.to_s)
    return { 'ok' => false, 'error' => 'flips' } unless flips == '-' || (flips.match?(/\A\h*\z/) && flips.size <= MAX_FLIPS * 6)

    out = run('verify', stdin: "#{mode} #{number.to_i} #{end_frame.to_i} #{flips}\n")
    out ? JSON.parse(out) : { 'ok' => false, 'error' => 'tool' }
  rescue JSON::ParserError
    { 'ok' => false, 'error' => 'tool' }
  end

  # Whether the tool is there to run.
  def available? = File.executable?(@bin)

  private

  # The tool's output, or nil when it failed or was still running after
  # +timeout+ seconds (then it is killed).
  def run(*, stdin: '')
    Open3.popen2(@bin, *) do |input, output, waiter|
      reader = Thread.new { output.read }
      input.write(stdin)
      input.close
      return stop(waiter, reader) unless waiter.join(@timeout)

      waiter.value.success? ? reader.value : nil
    end
  rescue SystemCallError
    nil
  end

  def stop(waiter, reader)
    Process.kill('KILL', waiter.pid)
    reader.kill
    nil
  rescue SystemCallError
    nil
  end
end
