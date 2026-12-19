# frozen_string_literal: true

require 'cgi'
require 'time'
require_relative 'http_json'
require_relative '../model/toot_model'

# The public API of one Mastodon server, read without an account: the posts
# of a hashtag and of an account, a page at a time. Only that server is
# asked; an account elsewhere is found through it (user@host).
class MastodonRepository
  INSTANCE = 'https://mastodon.social'
  STUDIO   = 'teletypegames'
  TTL      = 120
  TAG      = /\A[[:alnum:]_]{1,60}\z/
  ACCT     = /\A[\w.]{1,30}(@[\w.-]{1,100})?\z/

  # Raised for a hashtag or an account the server cannot have.
  class BadName < StandardError; end

  def initialize(instance: INSTANCE, studio: STUDIO)
    @instance = instance
    @studio   = studio
    @cache    = HttpJson::Cache.new(ttl: TTL, max_entries: 64)
  end

  # The server's host, for the screen.
  def host = URI(@instance).host

  # The studio's account (user@host).
  def studio = "#{@studio}@#{host}"

  # The newest +limit+ posts of the hashtag +name+ (without the #), older
  # than the post +max_id+ when given. Raises BadName, or
  # Rubbs::Common::Web::HTTP::Error when the server fails.
  def tag(name, limit:, max_id: nil)
    name = name.to_s.delete_prefix('#')
    raise BadName, "##{name}" unless name.match?(TAG)

    toots("/api/v1/timelines/tag/#{URI.encode_uri_component(name)}", limit: limit, max_id: max_id)
  end

  # The newest +limit+ posts of +acct+ (user or user@host), replies and
  # boosts left out, older than +max_id+ when given. Raises BadName for an
  # account the server does not know.
  def account(acct, limit:, max_id: nil)
    acct = acct.to_s.delete_prefix('@')
    raise BadName, "@#{acct}" unless acct.match?(ACCT)

    toots(
      "/api/v1/accounts/#{account_id(acct)}/statuses",
      limit:           limit,
      max_id:          max_id,
      exclude_replies: true,
      exclude_reblogs: true
    )
  end

  # The plain text of a post's HTML: paragraphs and line breaks kept, the
  # hidden parts of a shortened link left out (an ellipsis where it was
  # cut), the entities decoded and the control characters they make
  # left out.
  def self.plain(html)
    text = html.to_s
      .gsub(%r{<span class="invisible">[^<]*</span>}i, '')
      .gsub(%r{<span class="ellipsis">([^<]*)</span>}i, '\\1…')
      .gsub(%r{<br\s*/?>}i, "\n")
      .gsub(%r{</p>\s*<p[^>]*>}i, "\n\n")
      .gsub(/<[^>]*>/, '')
    Rubbs::Common::Text.clean(CGI.unescapeHTML(text)).gsub(/[ \t]+/, ' ').strip
  end

  private

  def account_id(acct)
    @cache.fetch([:acct, acct]) { get('/api/v1/accounts/lookup', acct: acct).fetch('id') }
  rescue Rubbs::Common::Web::HTTP::Error => e
    raise BadName, "@#{acct}" if e.message.include?('HTTP 404')

    raise
  end

  def toots(path, **params)
    params = params.compact
    @cache.fetch([path, params]) { Array(get(path, **params)).map { |status| toot(status) } }
  end

  def get(path, **params) = HttpJson.get("#{@instance}#{path}", params)

  def toot(status)
    account = status.fetch('account')
    TootModel.new(
      id:      status['id'].to_s,
      author:  author(account),
      acct:    acct(account),
      at:      Time.iso8601(status['created_at'].to_s),
      spoiler: Rubbs::Common::Text.line(status['spoiler_text']),
      text:    self.class.plain(status['content']),
      url:     status['url'].to_s,
      **counts(status)
    )
  end

  def counts(status)
    {
      replies: status['replies_count'].to_i,
      boosts:  status['reblogs_count'].to_i,
      likes:   status['favourites_count'].to_i,
      media:   Array(status['media_attachments']).size
    }
  end

  def author(account)
    name = account['display_name'].to_s
    Rubbs::Common::Text.line(name.empty? ? account['username'] : name)
  end

  def acct(account) = account['acct'].to_s.include?('@') ? account['acct'] : "#{account['acct']}@#{host}"
end
