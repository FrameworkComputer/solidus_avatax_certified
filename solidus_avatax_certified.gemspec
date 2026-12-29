# frozen_string_literal: true

require_relative 'lib/solidus_avatax_certified/version'

Gem::Specification.new do |s|
  s.name = 'solidus_avatax_certified'
  s.version = SolidusAvataxCertified::VERSION
  s.summary = 'Solidus extension for Avalara tax calculation.'
  s.description = 'Solidus extension for Avalara tax calculation.'
  s.authors = ['Allison Reilly', 'Nebulab', 'Framework Computer']
  s.email = ['acreilly3@gmail.com', 'hello@nebulab.com', 'support@frame.work']
  s.homepage = 'https://github.com/FrameworkComputer/solidus_avatax_certified'

  s.files = Dir.chdir(__dir__) { `git ls-files -z app config db lib CHANGELOG.md LICENSE README.md`.split("\x0") }
  s.require_path = 'lib'
  s.required_ruby_version = '>= 4.0'

  s.add_dependency 'avatax'
  s.add_dependency 'deface', '>= 1.5'
  s.add_dependency 'json', '>= 2.0'
  s.add_dependency 'solidus_core', ['>= 4.8', '< 5']
  s.add_dependency 'solidus_support', '>= 0.15'
  s.add_dependency 'zeitwerk', '>= 2.6.9'

  s.add_development_dependency 'cuprite'
  s.add_development_dependency 'shoulda-matchers'
  s.add_development_dependency 'solidus_dev_support', '>= 2.5'
  s.add_development_dependency 'vcr'
  s.add_development_dependency 'webmock'
  s.metadata['rubygems_mfa_required'] = 'true'
end
