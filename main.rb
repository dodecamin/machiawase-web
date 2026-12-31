require 'bundler'
Bundler.require
require 'uri'

Slim::Engine.set_options :pretty => true

class App < Sinatra::Base
  # Each place costs about a second because of the geocoding rate limit.
  MAX_PLACES = 10

  FoundPlace = Struct.new(:name, :address, :lat, :lon)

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
    find_rendezvous.place.to_json
  end

  get '/rendezvous.msgpack' do
    content_type 'application/msgpack'
    find_rendezvous.place.to_msgpack
  end

  post '/rendezvous' do
    names = [params[:text], params[:text2]].map { |name| URI.encode_uri_component(name.to_s) }
    redirect to("/rendezvous?#{names.join(',')}")
  end

  get '/rendezvous' do
    content_type :html
    rendezvous = find_rendezvous
    @m = rendezvous.place
    @places = rendezvous.places
    slim :result
  end

  helpers do
    def find_rendezvous
      # The query string is just "place1,place2", not key=value pairs.
      query = URI.decode_uri_component(request.query_string).scrub
      names = query.split(',').map(&:strip).reject(&:empty?)
      fail_with 400, '場所を入力してください' if names.empty?
      fail_with 400, "場所は#{MAX_PLACES}か所までです" if names.size > MAX_PLACES

      rendezvous = Machiawase::Rendezvous.new(*names.map { |name| find_place(name) })
      rendezvous.address # Look it up now so that a failure is handled here.
      rendezvous
    rescue Machiawase::PlaceNotFound => e
      fail_with 404, "「#{e.place_name}」が見つかりませんでした"
    rescue Machiawase::GeocodingError => e
      logger.error e.message
      fail_with 502, '住所検索サービスに接続できませんでした。しばらくしてからお試しください'
    end

    # Like Machiawase::Place.geocode, but keeps what was matched so that the page can show it.
    def find_place(name)
      result = Machiawase::GeocodingError.wrap { Geocoder.search(name).first }
      raise Machiawase::PlaceNotFound.new(name) unless result
      FoundPlace.new(name, result.address, *result.coordinates)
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
