# frozen_string_literal: true

require 'time'

module Herald
  # A story of the News tab: the newest things of Teletype Games from the
  # SubspaceRelay stream (a release, a post, a picture, a track, a video):
  # its +title+, the +url+ it leads to, its +kind+ (the relay's, 'release',
  # 'post'...), the +time+ it came out (epoch seconds, +nil+ when unknown)
  # and a short plain +summary+.
  Story = Struct.new(:title, :url, :kind, :time, :summary)

  # The short words of the kinds of the relay, for the lists.
  KINDS = {
    'release'  => 'Release',
    'software' => 'New game',
    'post'     => 'Blog',
    'article'  => 'Article',
    'artwork'  => 'Art',
    'track'    => 'Music',
    'video'    => 'Video'
  }.freeze

  # The word of a story's +kind+ in the lists ('News' for one we do not know).
  def self.kind(kind) = KINDS.fetch(kind.to_s, 'News')

  module Sources
    # The News tab's stories, the newest of the SubspaceRelay's +all+ stream
    # of teletypegames.org as JSON Feed 1.1: { stories: [{ title, url, kind,
    # time, summary }] }, the newest first. A story without a title or an
    # address of the web is left out.
    class News < Source
      KEY   = 'news'
      EVERY = 900
      STALE = 7 * 86_400
      URL   = 'https://teletypegames.org/api/relay/feeds/all.json'
      # The most stories kept.
      KEEP = 40
      # The longest summary kept, in characters.
      SUMMARY = 500

      # [url] the JSON Feed of the stream
      def initialize(url: URL)
        super()
        @url = url
      end

      def fetch(_now = Time.now)
        items = Array(get_json(@url)['items'])
        { 'stories' => items.filter_map { |item| story(item) }.first(KEEP) }
      end

      private

      def story(item)
        title = plain(item['title'])
        url   = item['url'].to_s
        return if title.empty? || !url.match?(%r{\Ahttps?://[\x21-\x7E]+\z})

        {
          'title'   => title,
          'url'     => url,
          'kind'    => item.dig('_relay', 'kind').to_s,
          'time'    => time(item['date_published']),
          'summary' => summary(item)
        }
      end

      def summary(item)
        plain(item['summary'] || item['content_text'])[0, SUMMARY]
      end

      def plain(text) = Rubbs::Common::Text.clean(text.to_s.gsub(/\s+/, ' '), keep_newlines: false).strip

      def time(text)
        text && Time.iso8601(text.to_s).to_i
      rescue ArgumentError
        nil
      end
    end
  end
end
