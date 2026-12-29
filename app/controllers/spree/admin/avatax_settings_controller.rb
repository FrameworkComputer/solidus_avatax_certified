# frozen_string_literal: true

module Spree
  module Admin
    class AvataxSettingsController < Spree::Admin::BaseController
      include SolidusAvataxCertified::ValidatesAddress

      before_action :load_avatax_origin, only: %i[show]

      helper_method :masked_license_key

      def show; end

      def download_avatax_log
        return send_file(log_path) if File.exist?(log_path)

        redirect_to admin_avatax_settings_path, flash: { error: t('spree.avatax_log_missing') }
      end

      def erase_data
        File.write(log_path, '')

        head :ok
      end

      def ping_my_service
        mytax = TaxSvc.new
        response = mytax.ping

        if response.success?
          flash[:success] = 'Ping Successful'
        else
          flash[:error] = 'Ping Error'
        end

        respond_to do |format|
          format.html { render layout: !request.xhr? }
          format.js { render layout: false }
        end
      end

      private

      def masked_license_key
        license_key = Spree::Avatax::Config.license_key.to_s
        license_key.length > 8 ? "****#{license_key.last(4)}" : '*' * license_key.length
      end

      def log_path
        Rails.root.join('log/avatax.log').to_s
      end

      def load_avatax_origin
        @avatax_origin = if Spree::Avatax::Config.origin.blank?
                           {}
                         else
                           JSON.parse(Spree::Avatax::Config.origin)
                         end
      end
    end
  end
end
