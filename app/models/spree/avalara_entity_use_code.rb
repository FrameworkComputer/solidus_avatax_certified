# frozen_string_literal: true

module Spree
  class AvalaraEntityUseCode < Spree::Base
    has_many :users, class_name: Spree::UserClassHandle.new # rubocop:disable Rails/ReflectionClassName -- resolves Spree.user_class lazily, as Solidus does
  end
end
