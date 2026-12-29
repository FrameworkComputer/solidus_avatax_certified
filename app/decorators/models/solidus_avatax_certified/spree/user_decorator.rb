# frozen_string_literal: true

module SolidusAvataxCertified
  module Spree
    module UserDecorator
      def self.prepended(base)
        base.belongs_to :avalara_entity_use_code, optional: true
      end

      [::Spree.user_class, ::Spree::LegacyUser].compact.uniq.each { |user_class| user_class.prepend self }
    end
  end
end
