# frozen_string_literal: true

module Spree
  class AvalaraEntityUseCode < Spree::Base
    has_many :users, class_name: Spree::UserClassHandle.new # rubocop:disable Rails/ReflectionClassName -- resolves Spree.user_class lazily, as Solidus does

    def self.search(term)
      pattern = "%#{sanitize_sql_like(term.downcase)}%"
      where('LOWER(use_code) LIKE :pattern OR LOWER(use_code_description) LIKE :pattern', pattern: pattern)
    end
  end
end
