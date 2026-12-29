# frozen_string_literal: true

module SolidusAvataxCertified
  module Spree
    module PaymentDecorator
      def self.prepended(base)
        base.state_machine.after_transition to: :completed, do: :avalara_finalize
        base.state_machine.after_transition to: :void, do: :cancel_avalara
      end

      def avalara_tax_enabled?
        ::Spree::Avatax::Config.tax_calculation
      end

      def cancel_avalara
        return cancel_avalara_on_canceled_order if order.canceled?
        return if order.payments.completed.any?

        order.avalara_transaction&.cancel_order
      end

      def avalara_finalize
        return unless avalara_tax_enabled?

        ::Spree::Calculator::AvalaraTransaction.new.commit_invoice(order)
      end

      private

      def cancel_avalara_on_canceled_order
        transaction = order.avalara_transaction
        return if transaction.nil? || transaction.voided?
        return transaction.cancel_order if order.refunds.none?

        amount = [credit_allowed, order.total - order.payments.completed.sum(:amount) - transaction.returned_payments_total].min
        return unless amount.positive?

        transaction.return_payment(SolidusAvataxCertified::VoidedPayment.new(payment: self, amount: amount))
      end

      ::Spree::Payment.prepend self
    end
  end
end
