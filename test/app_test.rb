ENV['RACK_ENV'] = 'test'
require 'bundler'
Bundler.require :default, :test
require 'minitest/autorun'
require './main'

class AppTest < Minitest::Test
  include Rack::Test::Methods

  def app = App

  def setup
    Geocoder.configure(:lookup => :test)
    stub = Geocoder::Lookup::Test
    stub.reset
    stub.add_stub('渋谷駅', [{ 'address' => '渋谷区', 'coordinates' => [35.6, 139.6] }])
    stub.add_stub('東京駅', [{ 'address' => '千代田区', 'coordinates' => [35.8, 139.8] }])
    stub.add_stub('どこか', [])
    stub.add_stub('[railway=station]', [])
    stub.set_default_stub([{ 'address' => '東京都', 'coordinates' => [35.7, 139.7] }])
  end

  def query(*names) = names.map { |n| URI.encode_uri_component(n) }.join(',')

  def stub_stations(*stations)
    results = stations.map { |name, lat, lon| { 'name' => name, 'coordinates' => [lat, lon] } }
    Geocoder::Lookup::Test.add_stub('[railway=station]', results)
  end

  def test_index
    get '/'
    assert last_response.ok?
    assert_includes last_response.body, '待ち合わせる'
  end

  def test_form_redirects_to_result
    post '/rendezvous', :text => '渋谷駅', :text2 => '東京駅'
    follow_redirect!
    assert last_response.ok?
    assert_includes last_response.body, '東京都'
    assert_match(/data-lat="35\.7\d*"/, last_response.body)
    assert_includes last_response.body, '渋谷区'
    assert_includes last_response.body, '千代田区'
    places = JSON.parse(CGI.unescapeHTML(last_response.body[/data-places="([^"]*)"/, 1]))
    assert_equal [['渋谷駅', 35.6, 139.6], ['東京駅', 35.8, 139.8]], places.map { |place| place.values_at('name', 'lat', 'lon') }
  end

  def test_place_names_are_escaped
    name = %q(<script>alert(1)</script>"')
    get "/rendezvous?#{query(name)}"
    assert last_response.ok?
    refute_includes last_response.body, '<script>alert'
  end

  def test_shows_nearest_station
    stub_stations(['遠い', 35.708, 139.7], ['近い', 35.703, 139.7], [nil, 35.7, 139.7])
    get "/rendezvous?#{query('渋谷駅', '東京駅')}"
    assert last_response.ok?
    assert_match(/最寄り駅: 近い駅（直線で約3\d0m）/, last_response.body)
    refute_includes last_response.body, '遠い'
  end

  def test_widens_the_search_for_a_station
    stub_stations(['少し遠い', 35.75, 139.7])
    get "/rendezvous?#{query('渋谷駅', '東京駅')}"
    assert_match(/最寄り駅: 少し遠い駅（直線で約5\.\dkm）/, last_response.body)
  end

  def test_no_station_nearby
    stub_stations(['遠すぎる', 36.0, 139.7])
    get "/rendezvous?#{query('渋谷駅', '東京駅')}"
    assert last_response.ok?
    refute_includes last_response.body, '最寄り駅'
  end

  def test_result_is_shown_when_the_station_lookup_fails
    # Reading a result fails the way a lookup does when there is no connection.
    results = Object.new
    def results.map(*) = raise(Timeout::Error)
    Geocoder::Lookup::Test.add_stub('[railway=station]', results)
    get "/rendezvous?#{query('渋谷駅', '東京駅')}"
    assert last_response.ok?
    assert_includes last_response.body, '東京都'
    refute_includes last_response.body, '最寄り駅'
  end

  def test_link_to_location_iq
    get '/'
    refute_includes last_response.body, 'LocationIQ'
    Geocoder.configure(:lookup => :location_iq)
    get '/'
    assert_includes last_response.body, '<a href="https://locationiq.com">Search by LocationIQ.com</a>'
  end

  def test_json_and_msgpack
    get "/rendezvous.json?#{query('渋谷駅', '東京駅')}"
    json = JSON.parse(last_response.body)
    assert_in_delta 35.7, json['latitude']
    assert_in_delta 139.7, json['longitude']
    get "/rendezvous.msgpack?#{query('渋谷駅', '東京駅')}"
    assert_equal json, MessagePack.unpack(last_response.body)
  end

  def test_unknown_place
    get "/rendezvous?#{query('渋谷駅', 'どこか')}"
    assert_equal 404, last_response.status
    assert_includes last_response.body, 'どこか'
  end

  def test_empty
    get '/rendezvous'
    assert_equal 400, last_response.status
  end

  def test_too_many_places
    get "/rendezvous.json?#{query(*['渋谷駅'] * 11)}"
    assert_equal 400, last_response.status
  end

  def test_geocoder_down
    original = Geocoder.method(:search)
    Geocoder.define_singleton_method(:search) { |*| raise SocketError }
    get "/rendezvous.json?#{query('渋谷駅')}"
    assert_equal 502, last_response.status
  ensure
    Geocoder.define_singleton_method(:search, original)
  end
end
