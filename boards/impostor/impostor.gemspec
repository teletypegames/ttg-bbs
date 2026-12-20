# frozen_string_literal: true

# Lets another rubbs BBS mount the debrief terminal as a door:
#   gem 'impostor', git: 'https://git.teletypegames.org/bbs/ttg-bbs.git', glob: 'boards/impostor/*.gemspec'
#   gem 'ttg-common', git: 'https://git.teletypegames.org/bbs/ttg-bbs.git', glob: 'boards/common/*.gemspec'
#   require 'impostor'   # => Impostor::Modern.flow(sessions:), Impostor::Petscii.flow(sessions:)
Gem::Specification.new do |s|
  s.name     = 'impostor'
  s.version  = '0.6.0'
  s.summary  = 'The debrief terminal of Definitely not an Impostor as a rubbs flow'
  s.authors  = ['Teletype Games']
  s.files    = Dir['lib/impostor.rb', 'lib/impostor/**/*.rb', 'screens/**/*.erb', 'sig/impostor.rbs', 'sig/impostor/**/*.rbs']
  s.require_paths = ['lib']
  s.required_ruby_version = '>= 3.1'
  s.add_dependency 'rubbs', '>= 3.0'
  s.add_dependency 'ttg-common', '>= 0.19'
  s.metadata['rubygems_mfa_required'] = 'true'
end
