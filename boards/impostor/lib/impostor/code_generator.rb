# frozen_string_literal: true

module Impostor
  module CodeGenerator
    SALT     = 27_471
    BASE36   = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    NAME_LEN = 3

    SALTS = [SALT % 36, (SALT / 36) % 36, (SALT / 1296) % 36].freeze

    def self.decrypt(encrypted_text)
      t = encrypted_text.to_s.upcase
      return '???' if t.length != NAME_LEN * 2

      result = +''
      NAME_LEN.times do |i|
        chunk = t[i * 2, 2] #: String
        pair = decode_pair(chunk)
        result << ((pair % 26) + 65).chr
      end
      result
    end

    def self.encrypt(text)
      result = +''
      NAME_LEN.times do |i|
        c = [(text.bytes[i] || 65) - 65, 0].max
        n = c + (SALTS[i] * 26)
        high = BASE36[(n / 36).floor] #: String
        low = BASE36[n % 36] #: String
        result << high << low
      end
      result
    end

    def self.decode_pair(s)
      first = s[0] #: String
      second = s[1] #: String
      d1 = BASE36.index(first.upcase)
      d2 = BASE36.index(second.upcase)
      return 0 if d1.nil? || d2.nil?

      (d1 * 36) + d2
    end
    private_class_method :decode_pair
  end
end
