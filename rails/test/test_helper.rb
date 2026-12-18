ENV['RAILS_ENV'] ||= 'test'
require File.expand_path('../../config/environment', __FILE__)
require 'rails/test_help'

class ActiveSupport::TestCase
  # FactoryBot isn't in the Gemfile, so only use it when it's available
  include FactoryBot::Syntax::Methods if defined?(FactoryBot)
end

class ActionController::TestCase
  include Devise::Test::ControllerHelpers
end
