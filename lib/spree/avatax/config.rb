# frozen_string_literal: true

module Spree
  module Avatax
    def self.init
      remove_const :Config if const_defined?(:Config, false)
      const_set :Config, Spree::AvataxConfiguration.new
    end
  end
end
