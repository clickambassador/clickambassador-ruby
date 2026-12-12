# frozen_string_literal: true

# Acting as a business with an organization token:
#   CLICKAMBASSADOR_API_KEY=ca_org_... ruby -Ilib examples/business.rb
# Reads only, except the last step, which is a dry run and changes nothing.
require "clickambassador"

client = Clickambassador::Client.new

me = client.me.get
puts "Signed in as #{me.user.email} for #{me.organization&.name} with scopes #{me.scopes.join(', ')}"

puts "Campaigns:"
client.campaigns.list.auto_paging_each do |campaign|
  puts "  #{campaign.name}: #{campaign.status}, #{campaign.budget_cents} cents #{campaign.currency}, #{campaign.views} views"
end

draft = client.campaigns.list(status: "draft").first
if draft
  begin
    client.campaigns.publish(id: draft.id, dry_run: true)
    puts "#{draft.name} is ready to publish"
  rescue Clickambassador::APIError => e
    puts "#{draft.name} cannot be published yet: #{e.message} (#{e.code})"
  end
end
