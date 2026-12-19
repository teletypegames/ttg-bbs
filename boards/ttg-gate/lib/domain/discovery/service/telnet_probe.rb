# frozen_string_literal: true

require 'io/wait'
require 'resolv'
require 'socket'

module Discovery
  # One call to a board (TTG_DISCOVERY.md §5.1): DNS (A, then AAAA), a TCP
  # connection in at most 10 s, the telnet answers of TelnetNegotiator, then
  # reading for at most 8 s or 4 KB of banner (64 KB with the telnet
  # commands). When 4 s pass without a byte of banner, one CR goes out (many
  # boards wait for ENTER); nothing else is ever sent, and it never logs in.
  # What goes out never blocks past the end of the call: a board that does
  # not read ends it. Returns a ProbeResultModel; a name that resolves to
  # no public address (Address.callable?) is a dns_fail, and is not called.
  #
  # With +c64+ the call is a Commodore 64's (TTG_DISCOVERY.md §5.1): the same
  # connection and one CR (0x0D), but no telnet option is accepted, so a board
  # that adapts to its caller shows what a C64 would get; and a longer
  # window, for a real C64 behind tcpser that answers late: up to C64_FIRST
  # seconds for the first byte, reading until C64_TOTAL seconds (or 4 KB).
  class TelnetProbe
    CONNECT_TIMEOUT = 10
    READ_TIMEOUT    = 8
    NUDGE_AFTER     = 4
    MAX_BANNER      = 4096
    MAX_RECEIVED    = 64 * 1024
    DNS_TIMEOUT     = 5
    C64_FIRST       = 20
    C64_TOTAL       = 25

    def initialize(
      connect_timeout: CONNECT_TIMEOUT,
      read_timeout: READ_TIMEOUT,
      nudge_after: NUDGE_AFTER,
      c64_first: C64_FIRST,
      c64_total: C64_TOTAL,
      resolver: method(:resolve),
      callable: Address.method(:callable?),
      clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
    )
      @callable        = callable
      @connect_timeout = connect_timeout
      @read_timeout    = read_timeout
      @c64_first       = c64_first
      @c64_total       = c64_total
      @nudge_after     = nudge_after
      @resolver        = resolver
      @clock           = clock
    end

    def call(host, port, c64: false)
      at = Time.now.to_i
      begun = @clock.call
      ips = @resolver.call(host)
      return ProbeResultModel.new(result: 'dns_fail', at: at, duration_ms: since(begun)) unless @callable.call(ips, port)

      probe(ips.first, port, c64, at: at, begun: begun)
    end

    # The addresses of +host+, IPv4 first; an IP address is its own.
    def resolve(host)
      return [host] if Address.ip?(host)

      Resolv::DNS.open do |dns|
        dns.timeouts = DNS_TIMEOUT
        v4 = dns.getresources(host, Resolv::DNS::Resource::IN::A).map { |r| r.address.to_s }
        v4.empty? ? dns.getresources(host, Resolv::DNS::Resource::IN::AAAA).map { |r| r.address.to_s } : v4
      end
    rescue Resolv::ResolvError, SystemCallError
      []
    end

    private

    def since(start) = ((@clock.call - start) * 1000).round

    # The ProbeResultModel of a call to +ip+ that began at +begun+.
    def probe(ip, port, c64, at:, begun:)
      started = @clock.call
      socket = connect(ip, port)
      return ProbeResultModel.new(result: socket, at: at, ip: ip, duration_ms: since(begun)) if socket.is_a?(String)

      latency = since(started)
      result, banner, options = converse(socket, c64)
      latency = nil if result == 'refused'
      ProbeResultModel.new(
        result:      result,
        at:          at,
        latency_ms:  latency,
        ip:          ip,
        banner:      banner,
        options:     options,
        duration_ms: since(begun)
      )
    ensure
      socket.close if socket.is_a?(Socket) && !socket.closed?
    end

    # A connected Socket, or the result: refused or timeout.
    def connect(ip, port)
      Socket.tcp(ip, port, connect_timeout: @connect_timeout)
    rescue Errno::ECONNREFUSED
      'refused'
    rescue SystemCallError, SocketError, IO::TimeoutError
      'timeout'
    end

    # [result, banner, options] of the conversation on +socket+.
    def converse(socket, c64)
      first, total = c64 ? [@c64_first, @c64_total] : [@read_timeout, @read_timeout]
      Conversation.new(
        socket,
        TelnetNegotiator.new(c64: c64),
        first:       first,
        total:       total,
        nudge_after: @nudge_after,
        clock:       @clock
      ).run
    end

    # The reading of a board's line: until +total+ seconds, or +first+
    # seconds when no byte came, or MAX_BANNER bytes of banner, or
    # MAX_RECEIVED bytes in all; one CR after +nudge_after+ silent seconds.
    # A write waits for the socket until +total+ at most, then ends it.
    class Conversation
      def initialize(socket, telnet, first:, total:, nudge_after:, clock:)
        @socket      = socket
        @telnet      = telnet
        @first       = first
        @total       = total
        @nudge_after = nudge_after
        @clock       = clock
        @start       = clock.call
        @banner      = +''.b
        @received    = 0
        @nudged      = false
        @eof         = false
        @stuck       = false
      end

      # [result (ok, silent or closed), banner, telnet options].
      def run
        while (wait = wait_time)
          read if @socket.wait_readable(wait)
        end
        [result, @banner.byteslice(0, MAX_BANNER), @telnet.options]
      end

      private

      # The seconds to wait for the next bytes, nudging once when it is time;
      # nil when the reading is over.
      def wait_time
        return if over?

        elapsed = @clock.call - @start
        limit = @banner.empty? ? @first : @total
        return if elapsed >= limit || @banner.bytesize >= MAX_BANNER

        nudge if @banner.empty? && !@nudged && elapsed >= @nudge_after
        wait = [limit - elapsed, @nudged || !@banner.empty? ? limit : @nudge_after - elapsed].min
        [wait, 0.05].max
      end

      def over? = @eof || @stuck || @received >= MAX_RECEIVED

      def nudge
        @nudged = true
        send_bytes("\r")
      rescue Errno::ECONNRESET, Errno::EPIPE
        @eof = true
      end

      def read
        bytes = @socket.read_nonblock(4096)
        @received += bytes.bytesize
        data, reply = @telnet.feed(bytes)
        @banner << data
        send_bytes(reply)
      rescue IO::WaitReadable
        nil
      rescue EOFError, Errno::ECONNRESET, Errno::EPIPE
        @eof = true
      rescue Errno::ECONNREFUSED
        @refused = @eof = true
      end

      # Writes +bytes+ without blocking past the end of the call; a board
      # that has not read them by then ends it.
      def send_bytes(bytes)
        until bytes.empty?
          written = @socket.write_nonblock(bytes, exception: false)
          if written == :wait_writable
            return @stuck = true unless @socket.wait_writable(left)
          else
            bytes = bytes.byteslice(written..)
          end
        end
      end

      def left = [@total - (@clock.call - @start), 0].max

      # A refusal shows here when the system reports a connection as made
      # and its refusal at the first read (macOS does, on a local port).
      def result
        return 'refused' if @refused
        return 'ok' unless @banner.empty?

        @eof ? 'closed' : 'silent'
      end
    end
  end
end
