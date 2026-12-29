# frozen_string_literal: true

module SolidusAvataxCertified
  class VoidedPayment
    attr_reader :amount

    delegate :transaction_id, to: :payment

    def initialize(payment:, amount:)
      @payment = payment
      @amount = amount
    end

    def id
      payment.number
    end

    def reason; end

    def reimbursement; end

    private

    attr_reader :payment
  end
end
