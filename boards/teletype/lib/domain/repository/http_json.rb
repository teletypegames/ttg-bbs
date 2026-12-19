# frozen_string_literal: true

require 'json'
require 'uri'

# The JSON APIs of teletypegames.org and the Gitea server: one GET through
# Rubbs::Common::Web::HTTP with short timeouts, every string of the answer cleaned of
# control characters before a screen can show it.
module HttpJson
  module_function

  # The parsed answer of +url+ with the query +params+. Raises
  # Rubbs::Common::Web::HTTP::Error on a failed request or a non-2xx answer.
  def get(url, params = {})
    uri = URI(url)
    uri.query = URI.encode_www_form(params) unless params.empty?
    response = Rubbs::Common::Web::HTTP.get(uri.to_s, open_timeout: 5, read_timeout: 12, deadline: 20)
    raise Rubbs::Common::Web::HTTP::Error, "HTTP #{response.status} from #{uri.host}" unless response.ok?

    clean(JSON.parse(Rubbs::Common::Text.utf8(response.body)))
  end

  # +tree+ (parsed JSON) with every String through Rubbs::Common::Text.clean.
  def clean(tree)
    case tree
    when String then Rubbs::Common::Text.clean(tree)
    when Array  then tree.map { |value| clean(value) }
    when Hash   then tree.transform_values { |value| clean(value) }
    else tree
    end
  end

  # A Rubbs::Common::Storage::Cache of remote answers that also remembers a failure for
  # FAILURE_TTL seconds: meanwhile the last good answer stands (or the
  # failure is raised again), so a dead API is not asked on every redraw.
  # At most +max_entries+ failures are kept, the oldest dropped first; a
  # success forgets the failure of its key.
  class Cache
    FAILURE_TTL = 60

    def initialize(ttl:, max_entries: 16)
      @values      = Rubbs::Common::Storage::Cache.new(ttl: ttl, max_entries: max_entries)
      @max_entries = max_entries
      @failures    = {}
      @mu          = Mutex.new
    end

    def fetch(key, &) = @values.fetch(key) { attempt(key, &) }

    # How many failures are remembered now.
    def failures = @mu.synchronize { @failures.size }

    private

    def attempt(key)
      failed = recent_failure(key)
      raise failed if failed

      yield.tap { @mu.synchronize { @failures.delete(key) } }
    rescue StandardError => e
      remember(key, e) unless e.equal?(failed)
      raise
    end

    def remember(key, error)
      @mu.synchronize do
        now = monotonic
        @failures.reject! { |_key, (at, _error)| now - at >= FAILURE_TTL }
        @failures.delete(key)
        @failures.shift while @failures.size >= @max_entries
        @failures[key] = [now, error]
      end
    end

    def recent_failure(key)
      at, error = @mu.synchronize { @failures[key] }
      error if at && monotonic - at < FAILURE_TTL
    end

    def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
