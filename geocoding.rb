# Nominatim (OpenStreetMap) needs no API key, but its usage policy requires an
# identifying User-Agent, at most one request per second, and caching.
# https://operations.osmfoundation.org/policies/nominatim/
require 'geocoder/lookups/nominatim'

Geocoder.configure(
  :lookup       => :nominatim,
  :language     => :ja,
  :timeout      => 10,
  :use_https    => true,
  :http_headers => { 'User-Agent' => 'machiawase-web (https://github.com/zakuni/machiawase)' },
  :cache        => {},
  :always_raise => :all
)

module NominatimThrottle
  LOCK = Mutex.new
  INTERVAL = 1.0

  @@next_at = 0

  private

  # Only called on a cache miss.
  def make_api_request(query)
    LOCK.synchronize do
      now  = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      wait = @@next_at - now
      sleep wait if wait > 0
      @@next_at = Process.clock_gettime(Process::CLOCK_MONOTONIC) + INTERVAL
    end
    super
  end
end
Geocoder::Lookup::Nominatim.prepend NominatimThrottle
