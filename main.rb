require 'bundler'
Bundler.require
require 'uri'
require './geocoding'

Slim::Engine.set_options :pretty => true

class App < Sinatra::Base
  # Each place costs about a second because of the geocoding rate limit.
  MAX_PLACES = 10

  enable :logging
  set :static_cache_control, [:public, :max_age => 86400]

  configure :development do
    Bundler.require :development
    register Sinatra::Reloader
  end

  configure :production do
    require 'newrelic_rpm'
  end

  get '/' do
    slim :index
  end

  get '/rendezvous.json' do
    content_type :json
    find_rendezvous.to_json
  end

  get '/rendezvous.msgpack' do
    content_type 'application/msgpack'
    find_rendezvous.to_msgpack
  end

  post '/rendezvous' do
    names = [params[:text], params[:text2]].map { |name| URI.encode_uri_component(name.to_s) }
    redirect to("/rendezvous?#{names.join(',')}")
  end

  get '/rendezvous' do
    content_type :html
    @m = find_rendezvous
    slim :result
  end

  helpers do
    def find_rendezvous
      # The query string is just "place1,place2", not key=value pairs.
      query = URI.decode_uri_component(request.query_string).scrub
      names = query.split(',').map(&:strip).reject(&:empty?)
      fail_with 400, '場所を入力してください' if names.empty?
      fail_with 400, "場所は#{MAX_PLACES}か所までです" if names.size > MAX_PLACES

      places = names.map do |name|
        coordinates = Geocoder.coordinates(name)
        fail_with 404, "「#{name}」が見つかりませんでした" unless coordinates
        Machiawase::Place.new(*coordinates)
      end
      place = Machiawase::Rendezvous.new(*places).place
      # Place#address swallows errors, so look it up here first; it then hits the cache.
      Geocoder.address([place.lat, place.lon])
      place
    rescue Geocoder::Error, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => e
      logger.error "geocoding failed: #{e.class}: #{e.message}"
      fail_with 502, '住所検索サービスに接続できませんでした。しばらくしてからお試しください'
    end

    def fail_with(code, message)
      if response.media_type == 'text/html'
        @error = message
        halt code, slim(:index)
      else
        content_type :json
        halt code, JSON.generate('error' => message)
      end
    end
  end
end
