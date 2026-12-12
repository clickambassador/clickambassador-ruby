# frozen_string_literal: true

# Acting as a creator with a personal token:
#   CLICKAMBASSADOR_API_KEY=ca_cre_... ruby -Ilib examples/creator.rb
# Reads only.
require "clickambassador"

client = Clickambassador::Client.new

me = client.me.get
puts "Signed in as #{me.user.email} (#{me.audience})"

balance = client.creator.balance.get
puts "Available: #{balance.available_cents} cents, pending: #{balance.pending_cents} cents"

puts "Campaigns you could join:"
client.marketplace.campaigns.search(available_only: true, sort: "newest", limit: 5).each do |campaign|
  puts "  #{campaign.name} (#{campaign.type}) by #{campaign.org_name}"
end

puts "Your campaigns:"
client.creator.campaigns.list.auto_paging_each do |entry|
  puts "  #{entry.campaign.name}: #{entry.participation.status}"
end
