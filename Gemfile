source "https://rubygems.org"
ruby "~> 3.3"

gem "sinatra", "~> 4.2", :require => "sinatra/base"
gem "puma"
gem "rackup"
gem "slim"
gem "machiawase", "~> 0.10.0"
gem "newrelic_rpm", :require => false

group :development do
  gem "sinatra-contrib", :require => "sinatra/reloader"
  gem "foreman"
end

group :test do
  gem "minitest"
  gem "rack-test", :require => "rack/test"
end
