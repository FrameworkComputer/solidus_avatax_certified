# frozen_string_literal: true

module SolidusAvataxCertified
  module ValidatesAddress
    def validate_address
      address = permitted_address_validation_attrs

      address['country'] = ::Spree::Country.find_by(id: address['country']).try(:iso)
      address['region'] = ::Spree::State.find_by(id: address['region']).try(:abbr)

      response = TaxSvc.new.validate_address(address)

      respond_to do |format|
        format.json { render json: validation_result(response) }
      end
    end

    private

    def validation_result(response)
      return response.result unless response.failed?

      { 'responseCode' => 'error', 'errorMessages' => response.summary_messages }
    end

    def permitted_address_validation_attrs
      params.require(:address).permit(:line1, :line2, :city, :postalCode, :country, :region).to_h
    end
  end
end
