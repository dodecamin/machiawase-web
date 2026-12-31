require 'bundler'
Bundler.require
require 'uri'

Slim::Engine.set_options :pretty => true

class App < Sinatra::Base
  # Each place costs a second, or up to three for a station, because of the geocoding rate limit.
  MAX_PLACES = 10

  # Nominatim returns at most 40 results, and not the nearest ones first, so start
  # with an area small enough to get every station in it. Each step costs a second.
  STATION_SEARCH_KM = [1, 3, 10]

  # The special phrase that makes Nominatim return only stations.
  STATION_PHRASE = '[railway=station]'
  STATION_TYPES = [%w[railway station], %w[railway halt], %w[building train_station]]

  FoundPlace = Struct.new(:name, :address, :lat, :lon)
  Station = Struct.new(:name, :lat, :lon, :km)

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
    @station = find_nearest_station(@m)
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
      result = find_station(name) || search(name).first
      raise Machiawase::PlaceNotFound.new(name) unless result
      FoundPlace.new(name, result.address, *result.coordinates)
    end

    # Searching for "仙台駅" as it is can match a restaurant with a similar name, because
    # stations are registered as just "仙台". So look for a station with exactly that name.
    def find_station(name)
      return unless name.end_with?('駅')
      query = name.delete_suffix('駅').strip
      station_name = query.split.last # "宮城県 仙台駅" is fine too.
      return unless station_name

      # The plain name finds most stations. The phrase finds the rest, such as 仙台, but
      # misses many others, so it takes both. Only Japan, as 岡山 is a station in Taiwan too.
      [query, "#{query} #{STATION_PHRASE}"].lazy.flat_map { |q| search(q, :countrycodes => 'jp', :limit => 40) }.find do |result|
        STATION_TYPES.include?(result.data.values_at('class', 'type')) &&
          result.data['name'].to_s.delete_suffix('駅') == station_name
      end
    end

    def search(query, params = {})
      Machiawase::GeocodingError.wrap { Geocoder.search(query, :params => params) }
    end

    # Returns nil if there is none nearby. The page is still useful without it,
    # so a failed lookup is not an error either.
    def find_nearest_station(place)
      STATION_SEARCH_KM.each do |km|
        # The area is a square, so its corners are farther away than km.
        nearest = stations_around(place, km).select { |station| station.km <= km }.min_by(&:km)
        return nearest if nearest
      end
      nil
    rescue Machiawase::GeocodingError => e
      logger.error e.message
      nil
    end

    def stations_around(place, km)
      center = [place.lat, place.lon]
      south, west, north, east = Geocoder::Calculations.bounding_box(center, km, :units => :km)
      params = { :viewbox => [west, south, east, north].join(','), :bounded => 1, :limit => 40 }
      search(STATION_PHRASE, params).reject { |result| result.data['name'].to_s.empty? }.map do |result|
        distance = Geocoder::Calculations.distance_between(center, result.coordinates, :units => :km)
        Station.new("#{result.data['name'].delete_suffix('駅')}駅", *result.coordinates, distance)
      end
    end

    def format_distance(km)
      km < 1 ? "#{(km * 1000).round(-1)}m" : "#{km.round(1)}km"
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
