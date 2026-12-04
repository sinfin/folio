# frozen_string_literal: true

class Folio::Devise::EmailLogin::CodeFailureLimit
  # Counts wrong codes per site and address across challenges in a rolling window,
  # including unknown addresses. Resending the email issues a new challenge with new
  # attempts, but does not reset this count. Keys expire with the window.
  SCRIPT = <<~LUA
    local key = KEYS[1]
    local now = tonumber(ARGV[1])
    local window = tonumber(ARGV[2])
    redis.call('ZREMRANGEBYSCORE', key, '-inf', now - window)
    if ARGV[3] == '1' then
      redis.call('ZADD', key, now, ARGV[4])
      redis.call('EXPIRE', key, window)
    end
    return redis.call('ZCARD', key)
  LUA

  def self.reached?(site:, email:)
    failures(site:, email:) >= Folio::Devise::EmailLogin::CODE_FAILURE_LIMIT
  end

  # Records a wrong code and returns whether the limit is now reached.
  def self.record!(site:, email:)
    failures(site:, email:, record: true) >= Folio::Devise::EmailLogin::CODE_FAILURE_LIMIT
  end

  def self.failures(site:, email:, record: false)
    redis.eval(SCRIPT, keys: [key(site:, email:)],
                       argv: [Time.current.to_f, Folio::Devise::EmailLogin::CODE_FAILURE_WINDOW.to_i,
                              record ? "1" : "0", SecureRandom.hex(16)])
  rescue Redis::BaseError
    raise Folio::Devise::EmailLogin::Unavailable, "Email login rate limiting is unavailable", cause: nil
  end

  def self.key(site:, email:)
    identity = [Rails.env, Folio::User.connection_db_config.database, site.id, email.to_s.strip.downcase].join("\0")
    "folio:email_login:code_failures:#{Digest::SHA256.hexdigest(identity)}"
  end

  def self.redis
    Folio::Devise::EmailLogin::DeliveryLimit.redis
  end
end
