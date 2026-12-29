# frozen_string_literal: true

module SolidusAvataxCertified
  module Spree
    module CheckoutControllerDecorator
      include SolidusAvataxCertified::ValidatesAddress

      ::Spree::CheckoutController.prepend(self) if SolidusAvataxCertified::Engine.frontend_available?
    end
  end
end
