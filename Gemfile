# frozen_string_literal: true

source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

solidus_branch = ENV.fetch('SOLIDUS_BRANCH', 'main')

gem 'solidus', github: 'solidusio/solidus', branch: solidus_branch
gem 'solidus_auth_devise'

gem 'solidus_frontend', '>= 4.9.1'

# Needed to help Bundler figure out how to resolve dependencies,
# otherwise it takes forever to resolve them.
# See https://github.com/bundler/bundler/issues/6677
gem 'rails', ENV.key?('RAILS_VERSION') ? "~> #{ENV['RAILS_VERSION']}.0" : '>0.a'

case ENV.fetch('DB', nil)
when 'postgresql'
  gem 'pg'
when 'mysql'
  gem 'mysql2'
else
  gem 'sqlite3'
end

gem 'brakeman', '~> 8.1.1', require: false
gem 'bundler-audit', '~> 0.9.3', require: false
gem 'erb_lint', '~> 0.9.0', require: false
gem 'rubocop', '~> 1.91.0', require: false
gem 'rubocop-capybara', '~> 3.1.0', require: false
gem 'rubocop-factory_bot', '~> 2.28.0', require: false
gem 'rubocop-performance', '~> 1.26.1', require: false
gem 'rubocop-rails', '~> 2.38.0', require: false
gem 'rubocop-rake', '~> 0.7.1', require: false
gem 'rubocop-rspec', '~> 3.10.0', require: false
gem 'rubocop-rspec_rails', '~> 2.34.0', require: false

gemspec
