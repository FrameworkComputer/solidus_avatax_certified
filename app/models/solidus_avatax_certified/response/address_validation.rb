# frozen_string_literal: true

module SolidusAvataxCertified
  module Response
    class AddressValidation < SolidusAvataxCertified::Response::Base
      def description
        'Address Validation'
      end

      def validated_address
        @validated_address ||= if success?
                                 result['validatedAddresses'][0]
                               else
                                 {}
                               end
      end

      def messages
        @messages ||= result['messages'] if result.is_a?(Hash)
      end

      def success?
        !failed?
      end

      def error?
        !result.is_a?(Hash) || result['error'].present?
      end

      def failed?
        error? || (messages_present? && messages.any? { |m| m['severity'] == 'Error' })
      end

      def messages_present?
        messages.present?
      end

      def detailed_messages
        if error?
          error_details.pluck('description')
        elsif failed?
          messages.pluck('details')
        else
          []
        end
      end

      def summary_messages
        if error?
          error_details.pluck('message')
        elsif failed?
          messages.pluck('summary')
        else
          []
        end
      end

      private

      def error_details
        details = result.dig('error', 'details') if result.is_a?(Hash)
        details.presence || [unavailable_detail]
      end

      def unavailable_detail
        message = I18n.t('spree.address_validation_unavailable')
        { 'message' => message, 'description' => message }
      end
    end
  end
end
