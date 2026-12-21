# frozen_string_literal: true

require 'test_helper'

class MirrorServiceTest < Minitest::Test
  include TempDir

  # An rsync that writes two RFCs into the folder it is given; the second
  # run changes one. Like rsync, it leaves a file whose content is the same
  # alone, so its mtime stays even when a run crosses a second.
  class FakeRsync
    attr_reader :runs

    def initialize = @runs = 0

    def call(args)
      dir = args.last
      FileUtils.mkdir_p(dir)
      @runs += 1
      put(dir, 'rfc1149.txt', "IP datagrams on Avian Carriers\nthe pigeon\n")
      put(dir, 'rfc854.txt', @runs == 1 ? "TELNET PROTOCOL\n" : "TELNET PROTOCOL SPECIFICATION\nwindow\n")
      put(dir, 'notes.txt', 'not an RFC')
      true
    end

    private

    def put(dir, name, text)
      file = File.join(dir, name)
      File.write(file, text) unless File.exist?(file) && File.read(file) == text
    end
  end

  # An RFC Editor with the text of IEN 137.
  class FakeEditor
    def text(number)
      number == -137 ? "ON HOLY WARS AND A PLEA FOR PEACE\nlittle-endians\n" : raise(Rubbs::Common::Web::HTTP::Error, '404')
    end
  end

  def setup
    super
    @rsync = FakeRsync.new
    index
    @mirror = MirrorService.new(texts: TextRepository.new(path('rfc')), editor: FakeEditor.new, ttl: 86_400, rsync: @rsync)
  end

  def test_a_sync_indexes_the_texts_and_the_iens
    refute @mirror.ready?
    assert_equal 3, @mirror.refresh
    assert @mirror.ready?
    assert_equal [[1149, 'IP datagrams on Avian Carriers']], @mirror.search(%w[avian], limit: 10)
    assert_equal [[-137, 'little-endians']], @mirror.search(%w[endians], limit: 10)
    assert_equal :fresh, @mirror.refresh
  end

  def test_only_what_changed_is_indexed_again
    @mirror.refresh
    assert_equal 1, @mirror.refresh(force: true)
    assert_equal [854], @mirror.search(%w[window], limit: 10).map(&:first)
    assert_empty @mirror.search(%w[pigeons], limit: 10)
    assert_equal [1149], @mirror.search(%w[pige], limit: 10).map(&:first)
  end
end
