# frozen_string_literal: true

# What the TTG boards share beyond rubbs: the Teletype Games logo now, more
# later. It lives in https://git.teletypegames.org/bbs/ttg-bbs/src/branch/master/boards/common;
# a board of ttg-bbs takes it by path (gem 'ttg-common', path: 'boards/common'), another one from git:
#   gem 'ttg-common', git: 'https://git.teletypegames.org/bbs/ttg-bbs.git', glob: 'boards/common/*.gemspec'
#   require 'ttg/common'
Gem::Specification.new do |s|
  s.name     = 'ttg-common'
  s.version  = '0.21.0'
  s.summary  = 'The shared parts of the Teletype Games BBS boards, on rubbs'
  s.authors  = ['Teletype Games']
  s.license  = 'MIT'
  s.files    = Dir['lib/**/*.{rb,yml}', 'lib/ttg/board/*.yml', 'sig/**/*']
  s.require_paths = ['lib']
  s.required_ruby_version = '>= 3.2'
  s.add_dependency 'rubbs', '>= 4.6.1'
  s.metadata['rubygems_mfa_required'] = 'true'
end
