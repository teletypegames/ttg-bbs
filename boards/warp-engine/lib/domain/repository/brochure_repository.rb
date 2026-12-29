# frozen_string_literal: true

require 'json'

# The brochures of teletypegames.org as the site gives them to the boards
# (<tt>/api/v1/brochures/bbs</tt>), kept for +ttl+ seconds. A dead site gives
# the last answer it sent; when there is none it raises
# Rubbs::Common::Web::HTTP::Error, for an answer that is no brochure too.
class BrochureRepository
  PATH = '/api/v1/brochures'
  # A brochure is a few KB of text.
  MAX_BYTES = 256 * 1024
  # Seconds a caller waits for the site.
  DEADLINE = 8
  # The list and a page for each brochure; they are a handful.
  ANSWERS_KEPT = 64

  def initialize(base_url, ttl:)
    @base_url = base_url.delete_suffix('/')
    @answers  = Rubbs::Common::Storage::Cache.new(ttl: ttl, max_entries: ANSWERS_KEPT)
  end

  # Every brochure (BrochureModel), in the site's order.
  def all
    read("#{PATH}/bbs") { |answer| expect(answer, Array).map { |entry| BrochureModel.from_entry(expect(entry, Hash)) }.freeze }
  end

  # The BrochurePageModel of the software named +software+.
  def page(software)
    read("#{PATH}/#{URI.encode_uri_component(software)}/bbs") { |answer| BrochurePageModel.from_answer(expect(answer, Hash)) }
  end

  private

  def read(path)
    @answers.fetch(path) do
      yield clean(JSON.parse(get("#{@base_url}#{path}")))
    rescue JSON::ParserError, KeyError, TypeError => e
      raise Rubbs::Common::Web::HTTP::Error, "GET #{@base_url}#{path}: no brochure in the answer: #{e.class}"
    end
  end

  # +value+ when it is of +type+; raises TypeError.
  def expect(value, type) = value.is_a?(type) ? value : raise(TypeError, "#{value.class}, not #{type}")

  def get(url)
    response = Rubbs::Common::Web::HTTP.get(url, max_bytes: MAX_BYTES, deadline: DEADLINE)
    raise Rubbs::Common::Web::HTTP::Error, "GET #{url}: answered #{response.status}" unless response.ok?

    response.body.dup.force_encoding(Encoding::UTF_8)
  end

  # Every text of +value+ without control characters.
  def clean(value)
    case value
    when String then Rubbs::Common::Text.clean(value)
    when Array  then value.map { |element| clean(element) }
    when Hash   then value.transform_values { |element| clean(element) }
    else value
    end
  end
end
