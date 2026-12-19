# frozen_string_literal: true

require 'test_helper'

class WikidataRepositoryTest < Minitest::Test
  # Answers each query by what it asks for, as SPARQL result rows.
  class Client
    def select(query)
      case query
      when /\?sn \?n \?ma/ then episodes
      when /wd:Q11424/
        query.include?('P577') ? film_days : [film]
      when /VALUES/ then [row('S1', label: 'Star Trek: Test', start: '1987-09-28T00:00:00Z', ma: 'memory-alpha:Star_Trek:_Test')]
      when /P577/ then [day('E1', '1988-01-01'), day('E1', '1987-10-05')]
      when /P57 / then [row('E1', vLabel: 'Corey Allen')]
      else []
      end
    end

    def episodes
      (1..3).map do |n|
        row(
          "E#{n}",
          label:  "Episode #{n}",
          series: 'S1',
          ord:    n.to_s,
          sn:     '1',
          n:      n.to_s,
          ma:     n == 1 ? 'memory-alpha:Episode_1' : nil
        )
      end + [row('E1', label: 'Episode 1', series: 'S1', ma: 'memory-alpha:Episode_1_(episode)'),
             row('X1', label: 'Stray', series: 'S2'),
             row('E4', label: 'Crossover', series: 'S3', sn: '2', n: '7'),
             row('E4', label: 'Crossover', series: 'S1', ord: '17', sn: '2', n: '7', own: 'true'),
             row('E5', label: 'Two seasons', series: 'S3', sn: '1', n: '2'),
             row('E5', label: 'Two seasons', series: 'S1', sn: '1', n: '5', own: 'true'),
             row('E6', label: 'Two parts', series: 'S1', sn: '1', n: '7', own: 'true'),
             row('E6', label: 'Two parts', series: 'S1', sn: '1', n: '6', own: 'true')]
    end

    def day(id, date, precision = '11', venue: nil)
      row(id, date: "#{date}T00:00:00Z", precision: precision, venue: venue)
    end

    def film_days
      premiere = day('Q9', '1982-06-03', venue: 'http://www.wikidata.org/entity/Q1122565')
      [day('Q9', '1982-01-01', '9'), premiere, day('Q9', '1982-06-04')]
    end

    def film = row('Q9', label: 'Star Trek II: The Wrath of Khan', ma: 'memory-alpha:Star_Trek_II:_The_Wrath_of_Khan')

    def row(id, **values)
      item = id.start_with?('Q') ? id : "Q#{id.bytes.sum}"
      { 'item' => { 'value' => "http://www.wikidata.org/entity/#{item}" } }.tap do |r|
        r['itemLabel'] = { 'value' => values[:label] } if values[:label]
        r['series'] = { 'value' => "http://www.wikidata.org/entity/Q#{values[:series].bytes.sum}" } if values[:series]
        values.except(:label, :series).each { |k, v| r[k.to_s] = { 'value' => v } if v }
      end
    end
  end

  def records = @records ||= WikidataRepository.new(client: Client.new).records

  def test_the_series_with_enough_episodes_and_the_films
    assert_equal(
      [['Star Trek: Test', 1987, 'Star Trek: Test'], ['The films', 1982, nil]],
      records['series'].map { |s| [s['t'], s['s'], s['ma']] }
    )
    refute(records['episodes'].any? { |e| e['t'] == 'Stray' })
  end

  def test_an_episode_takes_its_numbers_earliest_date_people_and_own_article
    first = records['episodes'].find { |e| e['t'] == 'Episode 1' }
    assert_equal [1, 1, 1, '1987-10-05', ['Corey Allen'], 'Episode 1 (episode)'],
                 first.values_at('sn', 'n', 'o', 'd', 'dir', 'ma')
  end

  def test_a_date_known_only_to_the_year_or_a_premiere_is_no_first_airing
    film = records['episodes'].find { |e| e['se'] == SeriesModel::FILMS }
    assert_equal '1982-06-04', film['d']
  end

  def test_an_episode_of_several_rows_takes_everything_from_the_best_one
    series = records['series'].first['id']
    found  = ['Crossover', 'Two seasons', 'Two parts'].map { |title| records['episodes'].find { |e| e['t'] == title } }
    expected = [['Crossover', series, 17, 2, 7], ['Two seasons', series, nil, 1, 5], ['Two parts', series, nil, 1, 6]]
    assert_equal(expected, found.map { |e| e.values_at('t', 'se', 'o', 'sn', 'n') })
  end

  def test_a_film_belongs_to_the_films
    film = records['episodes'].find { |e| e['se'] == SeriesModel::FILMS }
    assert_equal ['Star Trek II: The Wrath of Khan', '1982-06-04'], film.values_at('t', 'd')
  end

  def test_a_memory_alpha_id_that_is_no_percent_encoding_is_taken_as_it_is
    repository = WikidataRepository.new(client: Client.new)
    titles = ['memory-alpha:100%_Pure', 'memory-alpha:A+B', 'memory-alpha:Q%27s_Day'].map do |value|
      repository.send(:alpha_title, { 'value' => value })
    end
    assert_equal ['100% Pure', 'A+B', "Q's Day"], titles
  end
end
