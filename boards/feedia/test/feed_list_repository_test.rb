# frozen_string_literal: true

require 'test_helper'

class FeedListRepositoryTest < Minitest::Test
  SHIPPED = File.expand_path('../config/feeds.yml', __dir__)

  def test_the_shipped_list_is_valid_yaml_and_every_entry_is_a_feed
    entries = YAML.safe_load_file(SHIPPED)
    assert_equal entries.size, FeedListRepository.new(SHIPPED).all.size
  end

  def test_the_shipped_list_has_unique_names
    names = FeedListRepository.new(SHIPPED).all.map(&:name)
    assert_equal names.uniq, names
  end
end
