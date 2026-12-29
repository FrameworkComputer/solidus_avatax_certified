# frozen_string_literal: true

module SolidusAvataxCertified
  module Generators
    class InstallGenerator < Rails::Generators::Base
      class_option :auto_run_migrations, type: :boolean, default: false

      def add_javascripts
        require_javascript 'frontend'
        require_javascript 'backend'
      end

      def add_migrations
        run 'bundle exec rake railties:install:migrations FROM=solidus_avatax_certified'
      end

      def run_migrations
        if auto_migrate? || migration_prompt_approved?
          run 'bundle exec rake db:migrate'
        else
          say "Skipping rake db:migrate, don't forget to run it!"
        end
      end

      def include_seed_data
        append_file 'db/seeds.rb', <<~SEEDS
                  \n
          SolidusAvataxCertified::Engine.load_seed if defined?(SolidusAvataxCertified::Engine)
        SEEDS
      end

      private

      def require_javascript(side)
        manifest = "vendor/assets/javascripts/spree/#{side}/all.js"
        return say_status(:skip, "#{manifest} does not exist", :yellow) unless File.exist?(File.expand_path(manifest, destination_root))

        append_file manifest, "//= require spree/#{side}/solidus_avatax_certified\n"
      end

      def auto_migrate?
        options[:auto_run_migrations] || ENV['AUTO_RUN_MIGRATIONS'].to_s.match?(/true/i) || ENV.key?('CI')
      end

      def migration_prompt_approved?
        !ask('Would you like to run the migrations now? [Y/n]').to_s.match?(/n/i)
      end
    end
  end
end
