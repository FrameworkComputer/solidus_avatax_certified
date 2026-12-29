# frozen_string_literal: true

module SolidusAvataxCertified
  module Spree
    module ShippingRateDecorator
      def tax_rate
        ::Spree::TaxRate.find(tax_rate_id) if tax_rate_id
      end

      def display_price
        return display_amount.to_s if ::Spree::Avatax::Config.tax_calculation

        super
      end
      alias_method :display_cost, :display_price

      ::Spree::ShippingRate.prepend self
    end
  end
end
