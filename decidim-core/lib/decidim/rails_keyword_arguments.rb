# frozen_string_literal: true

# Rails 6.1 passes arguments through methods that take *args without
# ruby2_keywords. Ruby 3.0 and 3.1 kept the keyword flag anyway (Ruby bug
# #18625), and Ruby 3.2 fixed that, so keyword arguments stopped reaching
# scopes, such as Decidim::Notification.daily(time:), and mailer actions, such
# as Decidim::NewsletterMailer#newsletter(preview:), which raise ArgumentError.
# This marks those methods with ruby2_keywords, as Rails 7 does, so that Ruby
# 3.2 and later pass arguments as Ruby 3.0 does.
if RUBY_VERSION >= "3.2"
  ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.send(:ruby2_keywords, :_exec_scope) }

  ActiveSupport.on_load(:action_mailer) do
    [ActionMailer::Base, ActionMailer::Rescuable, ActionView::Rendering, AbstractController::Base].each do |mod|
      mod.send(:ruby2_keywords, :process)
    end
    [AbstractController::Callbacks, AbstractController::Base].each { |mod| mod.send(:ruby2_keywords, :process_action) }
  end
end
