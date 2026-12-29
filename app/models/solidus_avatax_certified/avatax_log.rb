# frozen_string_literal: true

require 'logger'

module SolidusAvataxCertified
  class AvataxLog
    def initialize(file_name, log_info = nil, schedule = 'weekly')
      if ::Spree::Avatax::Config.log_to_stdout
        @logger = Logger.new($stdout)
      else
        @logger = ::Spree::Avatax::Config.logger.presence || Logger.new(Rails.root.join('log/avatax.log').to_s, schedule)
        progname(file_name.split('/').last.chomp('.rb'))
        info(log_info) unless log_info.nil?
      end
    end

    attr_reader :logger

    def enabled?
      ::Spree::Avatax::Config.log || ::Spree::Avatax::Config.log_to_stdout
    end

    def progname(progname = nil)
      return unless enabled?

      progname.nil? ? logger.progname : logger.progname = progname
    end

    def info(message, obj = nil)
      return unless enabled?

      logger.info "[AVATAX] #{message} #{obj}"
    end

    def info_and_debug(log_info, response)
      return unless enabled?

      logger.info "[AVATAX] #{log_info}"
      if response.is_a?(Hash)
        logger.debug "[AVATAX] #{JSON.generate(response)}"
      else
        logger.debug "[AVATAX] #{response}"
      end
    end

    def debug(obj, message = '')
      return unless enabled?

      logger.debug "[AVATAX] #{message} #{obj.inspect}"
    end

    def error(obj, message = '')
      return unless enabled?

      logger.error "[AVATAX] #{message} #{obj}"
    end
  end
end
