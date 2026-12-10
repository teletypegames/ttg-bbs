# frozen_string_literal: true

# One public post of the fediverse as the Fediverse door shows it: its id,
# the author's name and account (+acct+, user@host), when it was written,
# its content warning (+spoiler+, empty when none), its text (plain, with
# its line breaks), its address, its counts and how many pictures or
# videos it carries (+media+).
TootModel = Data.define(:id, :author, :acct, :at, :spoiler, :text, :url, :replies, :boosts, :likes, :media)
